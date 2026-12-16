-- Staff (Personál) V1, part 1: tables, central configuration, pure formulas, weekly offers, hire / swap / dismiss, client state.
-- NOT RUN anywhere except the isolated test database. Production is not touched. The feature flag staff_settings.enabled is FALSE.
--
-- RULES (owner brief 2026-12-01, approved):
--   * five professions, at most ONE active employee per profession and club; the only limits are the current league and that one-per-profession rule
--   * no contracts, no hiring fee, no negotiation, no severance. A dismissed / replaced / forced-out employee ends his career FOR GOOD
--   * experience and salary are NOT stored: they are computed from the exact hire time and the current game week (owner decision A), so a long inactivity of the
--     manager needs no catch-up and nothing can be processed twice or in a wrong order. What IS stored: hired_at, ended_at, end_reason, start_experience
--   * experience: +2 points per COMPLETED game week (Monday 00:00 UTC grid, the existing calendar), at most 100. A hire in the middle of a week starts counting
--     at the next Monday boundary, so his first full week is the following one. A hire exactly on a boundary counts that week
--   * salary = round(baseSalary * 2^(experience/25) * 1.15^periods). periods = completed 10-week blocks AFTER the week in which 100 % was reached
--     (that week is not part of the first block). Somebody hired with 100 % starts counting at his start. All numbers are TESTING values (staff_config)
--   * salaries are only DISPLAYED (preliminary). Nothing is ever debited from the club account
--   * bonuses: every one is neutral (1.00) and the server function staff_bonus() is not reachable by the client. Nothing in training, the academy or the race engine uses it
--   * offers: three per unlocked profession and manager, valid from one Sunday 00:00 Europe/Bratislava (sponsor_week_key) to the next. Generated once on the server with a
--     strong random source and then IMMUTABLE until expiry or use. A used slot is refilled only at the next Sunday renewal. Reaching the next club season never regenerates them
--   * the staff flag is INDEPENDENT of the academy flag. Staff works in Rookie and with the academy off
--
-- LOCK ORDER (the whole project): league_division_alloc -> academy_train -> academy_cap -> staff_manager. Staff functions never take any other lock after staff_manager.
-- The hire / dismiss functions call process_manager_events_before_change() (academy_train) BEFORE they take staff_manager.
--
-- DEPENDENCY: the name tables of migration 20261130_02 (academy_countries / academy_first_names / academy_surnames) are reused as the existing name generator.
-- ROLLBACK: supabase/diagnostics/staff/ROLLBACK_staff_league_hook.sql then ROLLBACK_staff_foundation.sql (08 first, then 07).

begin;

-- 1. flag ---------------------------------------------------------------------------------------------------------------------------
create table if not exists public.staff_settings (
  id boolean primary key default true check (id),
  enabled boolean not null default false
);
insert into public.staff_settings (id, enabled) values (true, false) on conflict (id) do nothing;
alter table public.staff_settings enable row level security;
revoke all on public.staff_settings from public, anon, authenticated;

create or replace function public.staff_enabled() returns boolean
language sql stable security definer set search_path = public as $$ select coalesce((select enabled from public.staff_settings where id), false) $$;

-- 2. central configuration (TESTING values, never shown to the client) -----------------------------------------------------------------
create table if not exists public.staff_config (key text primary key, value jsonb not null);
alter table public.staff_config enable row level security;
revoke all on public.staff_config from public, anon, authenticated;

insert into public.staff_config (key, value) values
 ('professions', '{
    "coach":            {"minLeague": "rookie",      "baseSalary": 100},
    "mechanic":         {"minLeague": "amateur",     "baseSalary": 100},
    "physiotherapist":  {"minLeague": "continental", "baseSalary": 100},
    "sports_director":  {"minLeague": "continental", "baseSalary": 100},
    "doctor":           {"minLeague": "pro",         "baseSalary": 100}
  }'::jsonb),
 ('experience', '{"weeklyGain": 2, "max": 100}'::jsonb),
 ('salary', '{"exponentDivisor": 25, "periodGrowth": 1.15, "periodWeeks": 10, "maxPeriods": 2000, "cap": 9007199254740991}'::jsonb),
 -- offers: three per profession; the maximum experience of a NEW offer by club season 1..5 (5 = and every later one); a club season = 10 completed game weeks of the club
 ('offers', '{"perProfession": 3, "clubSeasonWeeks": 10, "maxByClubSeason": [20, 40, 60, 80, 100]}'::jsonb),
 -- experience distribution of a new offer: weighted bands (uniform inside a band). A band that is cut by the club-season maximum keeps its DENSITY (its weight shrinks
 -- in proportion), i.e. the same distribution truncated and renormalised. Weak and cheap staff stay common, 90-100 % is rare (1 % of the full distribution)
 ('distribution', '{"bands": [
    {"min": 1,  "max": 20,  "weight": 45},
    {"min": 21, "max": 40,  "weight": 27},
    {"min": 41, "max": 60,  "weight": 16},
    {"min": 61, "max": 80,  "weight": 8.5},
    {"min": 81, "max": 89,  "weight": 2.5},
    {"min": 90, "max": 100, "weight": 1}
  ]}'::jsonb),
 -- bonus curves per profession: NEUTRAL until the owner sets them (the multiplier is 1 for every experience)
 ('bonuses', '{
    "coach":           {"neutral": 1.0},
    "mechanic":        {"neutral": 1.0},
    "physiotherapist": {"neutral": 1.0},
    "sports_director": {"neutral": 1.0},
    "doctor":          {"neutral": 1.0}
  }'::jsonb)
on conflict (key) do nothing;

create or replace function public.staff_cfg(p_key text) returns jsonb
language sql stable security definer set search_path = public as $$ select value from public.staff_config where key = p_key $$;

-- 3. data -------------------------------------------------------------------------------------------------------------------------------
create table if not exists public.staff_offers (
  id            uuid primary key default gen_random_uuid(),
  manager_id    uuid not null references auth.users (id) on delete cascade,
  profession    text not null check (profession in ('coach', 'mechanic', 'physiotherapist', 'sports_director', 'doctor')),
  period        date not null,                         -- sponsor_week_key: the Bratislava date of the Sunday the offer period starts
  slot          int  not null check (slot between 1 and 3),
  first_name    text not null, surname text not null, country_iso2 text not null, country_name text not null,
  experience    int  not null check (experience between 1 and 100),
  club_season   int  not null check (club_season between 1 and 5),     -- audit: the club season the maximum was taken from
  status        text not null default 'open' check (status in ('open', 'taken', 'void')),
  created_at    timestamptz not null default now(),
  taken_at      timestamptz,
  unique (manager_id, profession, period, slot)        -- idempotency: one row per slot and period, ever (a used slot is NOT refilled before the next period)
);
create index if not exists staff_offers_manager_idx on public.staff_offers (manager_id, period);

create table if not exists public.staff_members (
  id               uuid primary key default gen_random_uuid(),
  manager_id       uuid not null references auth.users (id) on delete cascade,
  profession       text not null check (profession in ('coach', 'mechanic', 'physiotherapist', 'sports_director', 'doctor')),
  first_name       text not null, surname text not null, country_iso2 text not null, country_name text not null,
  start_experience int  not null check (start_experience between 1 and 100),
  hired_at         timestamptz not null,
  ended_at         timestamptz,
  end_reason       text check (end_reason in ('dismissed', 'replaced', 'relegated')),
  offer_id         uuid not null unique references public.staff_offers (id),   -- an offer can be used ONCE
  created_at       timestamptz not null default now(),
  check ((ended_at is null) = (end_reason is null)),
  check (ended_at is null or ended_at >= hired_at)
);
create unique index if not exists staff_members_one_active on public.staff_members (manager_id, profession) where ended_at is null;
create index if not exists staff_members_manager_idx on public.staff_members (manager_id, hired_at);

create table if not exists public.staff_events (
  id          uuid primary key default gen_random_uuid(),
  manager_id  uuid not null references auth.users (id) on delete cascade,
  kind        text not null check (kind in ('forced_departure')),
  member_id   uuid not null references public.staff_members (id),
  profession  text not null, first_name text not null, surname text not null,
  league      text not null,                           -- the league the club dropped to
  occurred_at timestamptz not null,                    -- the GAME moment of the departure
  created_at  timestamptz not null default now(),
  seen_at     timestamptz
);
create index if not exists staff_events_manager_idx on public.staff_events (manager_id, seen_at);

alter table public.staff_offers  enable row level security;
alter table public.staff_members enable row level security;
alter table public.staff_events  enable row level security;
-- no policy and no grant: the client reads ONLY through staff_my_state() and writes only through staff_hire / staff_dismiss / staff_ack_events
revoke all on public.staff_offers, public.staff_members, public.staff_events from public, anon, authenticated;

-- a career that ended never changes again; the identity of a member never changes
create or replace function public.staff_members_guard() returns trigger language plpgsql as $$
begin
  if old.ended_at is not null then raise exception 'staff_career_ended'; end if;
  if (new.id, new.manager_id, new.profession, new.first_name, new.surname, new.country_iso2, new.country_name, new.start_experience, new.hired_at, new.offer_id)
     is distinct from (old.id, old.manager_id, old.profession, old.first_name, old.surname, old.country_iso2, old.country_name, old.start_experience, old.hired_at, old.offer_id) then
    raise exception 'staff_immutable';
  end if;
  return new;
end $$;
drop trigger if exists staff_members_guard on public.staff_members;
create trigger staff_members_guard before update on public.staff_members for each row execute function public.staff_members_guard();

-- an offer never changes except its status (open -> taken | void, void -> open again for the same period)
create or replace function public.staff_offers_guard() returns trigger language plpgsql as $$
begin
  if (new.id, new.manager_id, new.profession, new.period, new.slot, new.first_name, new.surname, new.country_iso2, new.country_name, new.experience, new.club_season, new.created_at)
     is distinct from (old.id, old.manager_id, old.profession, old.period, old.slot, old.first_name, old.surname, old.country_iso2, old.country_name, old.experience, old.club_season, old.created_at) then
    raise exception 'staff_offer_immutable';
  end if;
  if old.status = 'taken' and new.status <> 'taken' then raise exception 'staff_offer_used'; end if;
  return new;
end $$;
drop trigger if exists staff_offers_guard on public.staff_offers;
create trigger staff_offers_guard before update on public.staff_offers for each row execute function public.staff_offers_guard();

-- 4. leagues and professions -------------------------------------------------------------------------------------------------------------
create or replace function public.staff_profession_ids() returns text[] language sql immutable as $$
  select array['coach', 'mechanic', 'physiotherapist', 'sports_director', 'doctor'] $$;

create or replace function public.staff_league_rank(p_league text) returns int language sql immutable as $$
  select case p_league when 'rookie' then 1 when 'amateur' then 2 when 'continental' then 3 when 'pro' then 4 when 'elite' then 5 end $$;

-- availability by the CURRENT league (Elite = all). NULL league -> false
create or replace function public.staff_profession_unlocked(p_profession text, p_league text) returns boolean
language sql stable as $$
  select coalesce(public.staff_league_rank(p_league) >= public.staff_league_rank(public.staff_cfg('professions') -> p_profession ->> 'minLeague'), false) $$;

-- 5. pure formulas (time grid = the existing game calendar: Monday 00:00 UTC) -------------------------------------------------------------
create or replace function public.staff_week_start(p_index int) returns timestamptz
language sql stable as $$ select ((public.game_season_one_start() + p_index * 7)::timestamp at time zone 'utc') $$;

-- the first game-week boundary at or after the hire: a hire exactly ON a boundary counts that week, a hire inside a week starts counting at the next Monday
create or replace function public.staff_first_boundary(p_hired timestamptz) returns timestamptz
language sql stable as $$
  select case
    when p_hired <= public.staff_week_start(0) then public.staff_week_start(0)
    when p_hired = public.staff_week_start(public.game_week_index(p_hired)) then p_hired
    else public.staff_week_start(public.game_week_index(p_hired) + 1) end $$;

-- COMPLETED game weeks worked up to min(p_at, p_ended)
create or replace function public.staff_full_weeks(p_hired timestamptz, p_ended timestamptz, p_at timestamptz) returns int
language sql stable as $$
  select greatest(0, public.game_week_index(least(p_at, coalesce(p_ended, p_at))) - public.game_week_index(public.staff_first_boundary(p_hired))) $$;

create or replace function public.staff_experience(p_start int, p_weeks int) returns int
language sql stable as $$
  select least((public.staff_cfg('experience') ->> 'max')::bigint,
               p_start::bigint + (public.staff_cfg('experience') ->> 'weeklyGain')::bigint * greatest(p_weeks, 0)::bigint)::int $$;

-- completed 10-week blocks after the week in which the maximum was reached
create or replace function public.staff_salary_periods(p_start int, p_weeks int) returns int
language sql stable as $$
  select (greatest(0, p_weeks - ceil(((public.staff_cfg('experience') ->> 'max')::numeric - p_start) / (public.staff_cfg('experience') ->> 'weeklyGain')::numeric)::int)
          / (public.staff_cfg('salary') ->> 'periodWeeks')::int)::int $$;

-- weeklySalary = round(base * 2^(experience/25) * 1.15^periods). numeric arithmetic, the period count is bounded and the result is capped (no overflow, no upper game limit below the cap)
create or replace function public.staff_salary(p_profession text, p_experience int, p_periods int) returns bigint
language plpgsql stable as $$
declare c jsonb := public.staff_cfg('salary'); v_base numeric := (public.staff_cfg('professions') -> p_profession ->> 'baseSalary')::numeric; v numeric;
begin
  if v_base is null then raise exception 'staff_bad_profession'; end if;
  v := v_base * power(2::numeric, p_experience::numeric / (c ->> 'exponentDivisor')::numeric)
              * power((c ->> 'periodGrowth')::numeric, least(greatest(p_periods, 0), (c ->> 'maxPeriods')::int)::numeric);
  return least(round(v), (c ->> 'cap')::numeric)::bigint;
end $$;

-- the whole derived state of one employee at one moment
create or replace function public.staff_member_stats(p_profession text, p_start int, p_hired timestamptz, p_ended timestamptz, p_at timestamptz) returns jsonb
language plpgsql stable as $$
declare w int := public.staff_full_weeks(p_hired, p_ended, p_at); e int := public.staff_experience(p_start, w); n int := public.staff_salary_periods(p_start, w);
begin
  return jsonb_build_object('weeks', w, 'experience', e, 'periods', n, 'salary', public.staff_salary(p_profession, e, n));
end $$;

-- the bonus a profession gives. NEUTRAL (1.00) for everybody. SERVER ONLY (no grant), not used by training, the academy or the engine yet.
-- The interval of employment is the argument on purpose: a future use must evaluate it for the game week it applies to, never retroactively.
create or replace function public.staff_bonus(p_manager uuid, p_profession text, p_at timestamptz) returns float8
language sql stable security definer set search_path = public as $$
  select coalesce((public.staff_cfg('bonuses') -> p_profession ->> 'neutral')::float8, 1.0) $$;

-- 6. randomness and the offer generator ---------------------------------------------------------------------------------------------------
-- ONE strong server-side source. Tests replace only this function inside the test database. No client-settable seed.
create or replace function public.staff_rand() returns float8
language sql volatile as $$
  select (('x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))::bit(48)::bigint)::float8 / 281474976710656.0 $$;

-- the existing name generator (country by weight, first name and surname of that country)
create or replace function public.staff_draw_identity() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_tot numeric; v_r float8; v_iso text; v_cname text; v_w numeric; v_first text; v_sur text; v_n int; v_ord int;
begin
  select sum(weight) into v_tot from public.academy_countries;
  if v_tot is null then raise exception 'staff_names_missing'; end if;
  v_r := public.staff_rand() * v_tot::float8;
  for v_iso, v_cname, v_w in select iso2, name, weight from public.academy_countries order by iso2 loop
    v_r := v_r - v_w::float8; exit when v_r <= 0;
  end loop;
  if not exists (select 1 from public.academy_first_names where iso2 = v_iso) then
    v_iso := 'SK'; select name into v_cname from public.academy_countries where iso2 = 'SK';
  end if;
  select count(*) into v_n from public.academy_first_names where iso2 = v_iso;
  v_ord := floor(public.staff_rand() * v_n)::int;
  select name into v_first from public.academy_first_names where iso2 = v_iso and ord = v_ord;
  select count(*) into v_n from public.academy_surnames where iso2 = v_iso;
  v_ord := floor(public.staff_rand() * v_n)::int;
  select name into v_sur from public.academy_surnames where iso2 = v_iso and ord = v_ord;
  return jsonb_build_object('first_name', v_first, 'surname', v_sur, 'country_iso2', v_iso, 'country_name', v_cname);
end $$;

-- experience of one new offer: the banded distribution, cut at the club-season maximum (density kept)
create or replace function public.staff_draw_experience(p_max int) returns int
language plpgsql volatile as $$
declare b jsonb; v_tot float8 := 0; v_u float8; v_lo int; v_hi int; v_w float8;
begin
  for b in select value from jsonb_array_elements(public.staff_cfg('distribution') -> 'bands') loop
    v_lo := (b ->> 'min')::int; v_hi := (b ->> 'max')::int;
    continue when v_lo > p_max;
    v_tot := v_tot + (b ->> 'weight')::float8 * (least(v_hi, p_max) - v_lo + 1)::float8 / (v_hi - v_lo + 1)::float8;
  end loop;
  v_u := public.staff_rand() * v_tot;
  for b in select value from jsonb_array_elements(public.staff_cfg('distribution') -> 'bands') loop
    v_lo := (b ->> 'min')::int; v_hi := (b ->> 'max')::int;
    continue when v_lo > p_max;
    v_w := (b ->> 'weight')::float8 * (least(v_hi, p_max) - v_lo + 1)::float8 / (v_hi - v_lo + 1)::float8;
    if v_u < v_w then return v_lo + floor(public.staff_rand() * (least(v_hi, p_max) - v_lo + 1))::int; end if;
    v_u := v_u - v_w;
  end loop;
  return least(p_max, 1);
end $$;

-- COMPLETED weeks of a CLUB on the Monday 00:00 UTC grid, counted from the REAL registration. Unlike staff_full_weeks it is NOT clamped to the global calendar start
-- (a club registered before 2026-08-17 keeps its true age; a club registered later can never look older than it is). The first boundary is the first Monday 00:00 UTC
-- at or after the registration (a registration exactly on a boundary counts that week). Before the first boundary: 0.
create or replace function public.staff_club_full_weeks(p_created timestamptz, p_at timestamptz) returns int
language sql stable as $$
  with c as (select (p_created at time zone 'utc')::date as d, ((p_created at time zone 'utc')::time = time '00:00') as on_midnight),
       f as (select d + case when on_midnight and ((public.game_season_one_start() - d) % 7 + 7) % 7 = 0 then 0
                             else (((public.game_season_one_start() - d) % 7 + 7) % 7) + case when ((public.game_season_one_start() - d) % 7 + 7) % 7 = 0 then 7 else 0 end end as first_monday from c)
  select greatest(0, floor(((p_at at time zone 'utc')::date - f.first_monday) / 7.0))::int from f $$;

-- the club season (1..5) from the day the club was founded (the account's profile row; the trigger sets it at registration and the client cannot change it)
create or replace function public.staff_club_season(p_manager uuid, p_at timestamptz) returns int
language plpgsql stable security definer set search_path = public as $$
declare v_created timestamptz;
begin
  select created_at into v_created from public.profiles where id = p_manager;
  if not found then raise exception 'profile_not_found'; end if;
  return least(5, public.staff_club_full_weeks(v_created, p_at) / (public.staff_cfg('offers') ->> 'clubSeasonWeeks')::int + 1);
end $$;

-- fills every MISSING slot of the CURRENT period for every unlocked profession. Idempotent (unique key), serialised per manager, never rewrites an existing row.
create or replace function public.staff_ensure_offers(p_manager uuid, p_at timestamptz) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_league text; v_period date := public.sponsor_week_key(p_at); v_season int; v_max int; p text; s int; v_id jsonb; v_n int := (public.staff_cfg('offers') ->> 'perProfession')::int;
begin
  perform pg_advisory_xact_lock(hashtextextended('staff_manager:' || p_manager::text, 0));
  select league into v_league from public.profiles where id = p_manager;
  if not found then raise exception 'profile_not_found'; end if;
  v_season := public.staff_club_season(p_manager, p_at);
  v_max := (public.staff_cfg('offers') -> 'maxByClubSeason' ->> (v_season - 1))::int;
  foreach p in array public.staff_profession_ids() loop
    continue when not public.staff_profession_unlocked(p, v_league);
    for s in 1 .. v_n loop
      if exists (select 1 from public.staff_offers where manager_id = p_manager and profession = p and period = v_period and slot = s) then continue; end if;
      v_id := public.staff_draw_identity();
      insert into public.staff_offers (manager_id, profession, period, slot, first_name, surname, country_iso2, country_name, experience, club_season)
        values (p_manager, p, v_period, s, v_id ->> 'first_name', v_id ->> 'surname', v_id ->> 'country_iso2', v_id ->> 'country_name', public.staff_draw_experience(v_max), v_season);
    end loop;
  end loop;
end $$;

-- 7. ending careers because of the league (used by the league hook of migration 08 and as a fail-safe by the state read) --------------------------------
-- The career ends at p_effective: the GAME moment of the relegation, never the moment of the next login. Returns the number of ended careers.
create or replace function public.staff_end_locked(p_manager uuid, p_league text, p_effective timestamptz) returns int
language plpgsql volatile security definer set search_path = public as $$
declare m record; v_n int := 0;
begin
  perform pg_advisory_xact_lock(hashtextextended('staff_manager:' || p_manager::text, 0));
  for m in select * from public.staff_members where manager_id = p_manager and ended_at is null and not public.staff_profession_unlocked(profession, p_league) order by hired_at, id loop
    update public.staff_members set ended_at = greatest(p_effective, m.hired_at), end_reason = 'relegated' where id = m.id;
    insert into public.staff_events (manager_id, kind, member_id, profession, first_name, surname, league, occurred_at)
      values (p_manager, 'forced_departure', m.id, m.profession, m.first_name, m.surname, p_league, greatest(p_effective, m.hired_at));
    v_n := v_n + 1;
  end loop;
  update public.staff_offers set status = 'void' where manager_id = p_manager and status = 'open' and not public.staff_profession_unlocked(profession, p_league);
  return v_n;
end $$;

-- 8. actions -----------------------------------------------------------------------------------------------------------------------------
-- HIRE (and the direct swap when p_replace). Atomic: one function = one transaction, a failure after the old employee was ended rolls that back.
create or replace function public.staff_hire_at(p_manager uuid, p_offer uuid, p_replace boolean, p_at timestamptz) returns uuid
language plpgsql volatile security definer set search_path = public as $$
declare o public.staff_offers; cur public.staff_members; v_league text; v_new uuid;
begin
  perform public.process_manager_events_before_change(p_manager);                 -- due game events first (takes academy_train) ...
  perform pg_advisory_xact_lock(hashtextextended('staff_manager:' || p_manager::text, 0));   -- ... THEN staff_manager
  if not public.staff_enabled() then raise exception 'staff_disabled'; end if;
  select * into o from public.staff_offers where id = p_offer and manager_id = p_manager for update;
  if not found then raise exception 'offer_not_found'; end if;
  if o.status = 'taken' then raise exception 'offer_used'; end if;
  if o.period <> public.sponsor_week_key(p_at) then raise exception 'offer_expired'; end if;
  select league into v_league from public.profiles where id = p_manager;
  if o.status = 'void' or not public.staff_profession_unlocked(o.profession, v_league) then raise exception 'profession_locked'; end if;
  select * into cur from public.staff_members where manager_id = p_manager and profession = o.profession and ended_at is null for update;
  if found then
    if not p_replace then raise exception 'slot_occupied'; end if;
    update public.staff_members set ended_at = greatest(p_at, cur.hired_at), end_reason = 'replaced' where id = cur.id;
  end if;
  insert into public.staff_members (manager_id, profession, first_name, surname, country_iso2, country_name, start_experience, hired_at, offer_id)
    values (p_manager, o.profession, o.first_name, o.surname, o.country_iso2, o.country_name, o.experience, p_at, o.id) returning id into v_new;
  update public.staff_offers set status = 'taken', taken_at = p_at where id = o.id;
  return v_new;
end $$;

create or replace function public.staff_dismiss_at(p_manager uuid, p_member uuid, p_at timestamptz) returns void
language plpgsql volatile security definer set search_path = public as $$
declare cur public.staff_members;
begin
  perform public.process_manager_events_before_change(p_manager);
  perform pg_advisory_xact_lock(hashtextextended('staff_manager:' || p_manager::text, 0));
  if not public.staff_enabled() then raise exception 'staff_disabled'; end if;
  select * into cur from public.staff_members where id = p_member and manager_id = p_manager and ended_at is null for update;
  if not found then raise exception 'member_not_found'; end if;
  update public.staff_members set ended_at = greatest(p_at, cur.hired_at), end_reason = 'dismissed' where id = cur.id;
end $$;

-- 9. client state: ONE read, only derived public values (name, nationality, profession, experience, salary). No bonuses, no config. --------------------------------
create or replace function public.staff_state_at(p_manager uuid, p_at timestamptz) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_league text; v_period date := public.sponsor_week_key(p_at); v_profs jsonb := '[]'::jsonb; v_market jsonb := '[]'::jsonb; p text; m public.staff_members;
  v_st jsonb; v_cost bigint := 0; v_count int := 0; v_unl int := 0; v_member jsonb; v_offers jsonb; v_ev jsonb; v_open boolean;
begin
  perform pg_advisory_xact_lock(hashtextextended('staff_manager:' || p_manager::text, 0));
  select league into v_league from public.profiles where id = p_manager;
  if not found then raise exception 'profile_not_found'; end if;
  perform public.staff_end_locked(p_manager, v_league, p_at);       -- fail-safe only: normally the league hook has ended these careers at the real moment already
  perform public.staff_ensure_offers(p_manager, p_at);
  foreach p in array public.staff_profession_ids() loop
    v_open := public.staff_profession_unlocked(p, v_league);
    if v_open then v_unl := v_unl + 1; end if;
    v_member := null;
    select * into m from public.staff_members where manager_id = p_manager and profession = p and ended_at is null;
    if found then
      v_st := public.staff_member_stats(p, m.start_experience, m.hired_at, null, p_at);
      v_member := jsonb_build_object('id', m.id, 'firstName', m.first_name, 'surname', m.surname, 'countryIso2', m.country_iso2, 'countryName', m.country_name,
                                     'experience', v_st -> 'experience', 'weeklySalary', v_st -> 'salary', 'workedWeeks', v_st -> 'weeks', 'hiredAt', m.hired_at);
      v_count := v_count + 1; v_cost := v_cost + (v_st ->> 'salary')::bigint;
    end if;
    v_profs := v_profs || jsonb_build_array(jsonb_build_object('profession', p, 'unlocked', v_open, 'unlockLeague', public.staff_cfg('professions') -> p ->> 'minLeague', 'member', v_member));
    if v_open then
      select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'slot', o.slot, 'firstName', o.first_name, 'surname', o.surname, 'countryIso2', o.country_iso2, 'countryName', o.country_name,
                                                   'experience', o.experience, 'weeklySalary', public.staff_salary(p, o.experience, 0)) order by o.slot), '[]'::jsonb)
        into v_offers from public.staff_offers o where o.manager_id = p_manager and o.profession = p and o.period = v_period and o.status = 'open';
      v_market := v_market || jsonb_build_array(jsonb_build_object('profession', p, 'offers', v_offers));
    end if;
  end loop;
  select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'profession', e.profession, 'firstName', e.first_name, 'surname', e.surname, 'league', e.league, 'occurredAt', e.occurred_at) order by e.occurred_at, e.id), '[]'::jsonb)
    into v_ev from public.staff_events e where e.manager_id = p_manager and e.seen_at is null;
  return jsonb_build_object('enabled', true, 'league', v_league, 'period', v_period,
    'nextRefreshAt', ((v_period + 7)::timestamp at time zone 'Europe/Bratislava'),
    'summary', jsonb_build_object('employees', v_count, 'availableProfessions', v_unl, 'weeklyCost', v_cost),
    'professions', v_profs, 'market', v_market, 'events', v_ev);
end $$;

-- 10. client entry points (the manager is ALWAYS auth.uid(); nothing about experience, salary, time or the manager is taken from the client) -------------------------
create or replace function public.staff_my_state() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.staff_enabled() then return jsonb_build_object('enabled', false); end if;
  return public.staff_state_at(v_uid, clock_timestamp());
end $$;

create or replace function public.staff_hire(p_offer uuid, p_replace boolean default false) returns uuid
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  return public.staff_hire_at(v_uid, p_offer, coalesce(p_replace, false), clock_timestamp());
end $$;

create or replace function public.staff_dismiss(p_member uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  perform public.staff_dismiss_at(v_uid, p_member, clock_timestamp());
end $$;

create or replace function public.staff_ack_events() returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  update public.staff_events set seen_at = now() where manager_id = v_uid and seen_at is null;
end $$;

-- 11. privileges: EVERY staff function is server-only, then exactly four are opened to signed-in users -----------------------------------------------------------
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'staff\_%' loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.staff_my_state(), public.staff_hire(uuid, boolean), public.staff_dismiss(uuid), public.staff_ack_events() to authenticated;

commit;

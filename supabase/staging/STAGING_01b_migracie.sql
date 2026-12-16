

-- ======== 20261116_03_bike_frame_wheels ========
-- ============================================================================
-- Bike condition: frame + wheels (Domov "Môj bicykel", docs/DECISIONS.md C-062).
--
-- NOT YET RUN on the live database - review first, then run by hand in the
-- Supabase SQL editor. Whole file, idempotent, additive.
--
-- Convention is UNCHANGED: like tires / brakes / drivetrain these two columns
-- store CONDITION (100 = new = 0 % wear; 0 = fully worn). The app shows
-- state = condition and wear = 100 - condition.
--
-- What it does
--   * adds bike_condition.frame and bike_condition.wheels (int 0-100, NOT NULL,
--     DEFAULT 100): every NEW bike starts with a new frame and new wheels
--     (0 % wear).
--   * rows that already exist get 100 for these two NEW columns only (frame and
--     wheels were never tracked before, so there is no real value to lose).
--
-- What it does NOT do
--   * it does not touch tires / brakes / drivetrain of any existing bike
--     (no UPDATE statement at all), nor any other table;
--   * it does not change wear processing, service prices or any RLS policy
--     (the existing row-level policies already cover the new columns);
--   * nothing in the code requires this migration to be run first: until it is,
--     the app shows a dash for frame and wheels instead of an invented value.
-- ============================================================================

alter table public.bike_condition
  add column if not exists frame  int not null default 100 check (frame  between 0 and 100),
  add column if not exists wheels int not null default 100 check (wheels between 0 and 100);

comment on column public.bike_condition.frame  is 'Frame condition 0-100 (100 = new, wear = 100 - condition).';
comment on column public.bike_condition.wheels is 'Wheels condition 0-100 (100 = new, wear = 100 - condition).';


-- ======== 20261116_04_league_standings ========
-- ============================================================================
-- Rebríčky / league standings (2026-11-16) — PREPARED FOR REVIEW, NOT DEPLOYED.
--
-- Adds, for the manager-bound league table:
--   1. profiles.country_code  — the MANAGER's country (ISO-3166 alpha-2), set
--      by the manager in settings. Never derived from language, IP or rider.
--   2. league_points          — points bound to manager + season + sub-league
--      (never to a rider; a rider swap, promotion or new season changes nothing
--      already stored). kind = 'stage' fills the E columns; other kinds
--      ('tour_rank', 'jersey', 'achievement', ...) are reserved: they only add
--      to the total. No scoring values are defined here. Rows are written by
--      trusted server code only (no client INSERT/UPDATE/DELETE).
--   3. league_ms_status       — World Championships status per manager+season
--      (qualifying / invited / confirmed / declined / reserve). Structure only.
--   4. Two SECURITY DEFINER read functions that expose ONLY public game data
--      (display name, country, points, MS status) of a chosen sub-league.
--      profiles stays own-row-only; no e-mail or private column is exposed.
-- Idempotent. Run after 20261114_02 and 20261114_03.
-- ============================================================================

alter table public.profiles add column if not exists country_code text;
alter table public.profiles drop constraint if exists profiles_country_code_format;
alter table public.profiles add constraint profiles_country_code_format
  check (country_code is null or country_code ~ '^[A-Z]{2}$');
-- Managers may set their own country (same pattern as display_name).
grant update (country_code) on public.profiles to authenticated;

create table if not exists public.league_points (
  id          uuid primary key default gen_random_uuid(),
  player_id   uuid not null references auth.users (id) on delete cascade,
  season_id   text not null check (season_id ~ '^season-[0-9]+$'),
  division_id uuid not null references public.league_divisions (id),
  kind        text not null default 'stage',
  tour_no     int  not null check (tour_no >= 1),
  stage_no    int  check (stage_no >= 1),
  points      int  not null default 0,
  created_at  timestamptz not null default now(),
  -- One row per manager / season / kind / tour / stage: cannot be counted twice.
  constraint league_points_stage_needs_no check (kind <> 'stage' or stage_no is not null)
);
create unique index if not exists league_points_unique
  on public.league_points (player_id, season_id, kind, tour_no, coalesce(stage_no, 0));
create index if not exists league_points_division_idx on public.league_points (division_id, season_id);

create table if not exists public.league_ms_status (
  player_id uuid not null references auth.users (id) on delete cascade,
  season_id text not null check (season_id ~ '^season-[0-9]+$'),
  status    text not null check (status in ('qualifying', 'invited', 'confirmed', 'declined', 'reserve')),
  updated_at timestamptz not null default now(),
  primary key (player_id, season_id)
);

alter table public.league_points enable row level security;
alter table public.league_ms_status enable row level security;
revoke all on public.league_points from anon, authenticated;
revoke all on public.league_ms_status from anon, authenticated;
-- No client policies: reads go through the functions below, writes through service code.

-- Managers of one sub-league: public game data only.
create or replace function public.league_standing_managers(p_division uuid)
returns table (player_id uuid, display_name text, country_code text, ms_status text, is_me boolean)
language sql
stable
security definer
set search_path = public
as $$
  select m.player_id, p.display_name, p.country_code, s.status, (m.player_id = auth.uid())
  from public.league_memberships m
  join public.profiles p on p.id = m.player_id
  left join public.league_ms_status s on s.player_id = m.player_id and s.season_id = public.current_season_id()
  where m.division_id = p_division and auth.uid() is not null
$$;

create or replace function public.league_standing_points(p_division uuid, p_season text)
returns table (player_id uuid, kind text, tour_no int, stage_no int, points int)
language sql
stable
security definer
set search_path = public
as $$
  select lp.player_id, lp.kind, lp.tour_no, lp.stage_no, lp.points
  from public.league_points lp
  where lp.division_id = p_division and lp.season_id = p_season and auth.uid() is not null
$$;

revoke all on function public.league_standing_managers(uuid) from public, anon;
revoke all on function public.league_standing_points(uuid, text) from public, anon;
grant execute on function public.league_standing_managers(uuid) to authenticated;
grant execute on function public.league_standing_points(uuid, text) to authenticated;

-- Seasons that have stored points for a sub-league (history selector).
create or replace function public.league_standing_seasons(p_division uuid)
returns table (season_id text)
language sql
stable
security definer
set search_path = public
as $$
  select distinct lp.season_id from public.league_points lp
  where lp.division_id = p_division and auth.uid() is not null
$$;
revoke all on function public.league_standing_seasons(uuid) from public, anon;
grant execute on function public.league_standing_seasons(uuid) to authenticated;


-- ======== 20261117_01_development_model_v2 ========
-- ============================================================================
-- Migration 20261117_01 — Development model V2 ("training 1.0" + rider development), PREPARED, NOT ACTIVE.
--
-- Run only after the owner approves. Nothing in this file turns the model on: the switch
-- public.development_model_settings.enabled defaults to FALSE, and while it is FALSE
--   * save_my_development_plan() refuses ('model_disabled'),
--   * process_season_aging() behaves exactly as before (the new hook is skipped),
--   * the old Unified Weekly Training V1 path (save_my_training_plan / apply_training_plan_internal) is untouched
--     (plans with plan_id IS NULL are still processed by it).
--
-- WHY A DATABASE CHANGE IS NECESSARY (the TypeScript is not authoritative — see lib/training/engine.ts):
--   * Growth of attributes is computed ONLY inside the security-definer SQL function; a TypeScript-only change would not
--     alter the live game, and moving the maths to the client would reopen the hole closed by migration 04.
--   * The model needs a fifth hidden trait (Vitality) and the plan (0..6) + mode (basic/full) of a week: neither exists.
--   * Ageing has to run at the season change, which is in process_season_aging().
--
-- Mirrors apps/web/src/lib/training/development/{config,core}.ts BY HAND (all constants are the `c_*` constants below).
-- supabase/tests/development_v2.test.sh compares the SQL results with the TypeScript results (same maths, same numbers).
-- Idempotent. Deletes nothing. Does not touch existing plans, attributes, progress or hidden values.
-- ============================================================================

-- ---- 1. switch (default OFF) -------------------------------------------------
create table if not exists public.development_model_settings (
  id         boolean primary key default true check (id),
  enabled    boolean not null default false,
  changed_at timestamptz not null default now()
);
insert into public.development_model_settings (id, enabled) values (true, false) on conflict (id) do nothing;
alter table public.development_model_settings enable row level security;
revoke all on public.development_model_settings from public, anon, authenticated;

create or replace function public.development_model_enabled()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select enabled from public.development_model_settings where id), false);
$$;
revoke all on function public.development_model_enabled() from public, anon;
grant execute on function public.development_model_enabled() to authenticated;

-- ---- 2. data: Vitality, ageing state, plan + mode of a week -----------------------
-- Vitality is hidden like the other four traits (riders/market_riders column grants list public columns explicitly,
-- a new column has no client access). Existing riders get the neutral 50 until the generator writes real values.
alter table public.riders        add column if not exists vitality int not null default 50 check (vitality between 1 and 100);
alter table public.market_riders add column if not exists vitality int not null default 50 check (vitality between 1 and 100);
alter table public.riders        add column if not exists decline_progress jsonb not null default '{}'::jsonb;
-- Individual aptitude profile (13 values -1..1, hidden, fixed at creation; '{}' = legacy rider without profile = neutral, no technique ceiling).
alter table public.riders        add column if not exists aptitude_profile jsonb not null default '{}'::jsonb;
alter table public.market_riders add column if not exists aptitude_profile jsonb not null default '{}'::jsonb;
alter table public.training_plans add column if not exists plan_id smallint check (plan_id between 0 and 6);
alter table public.training_plans add column if not exists mode text check (mode in ('basic', 'full'));

-- ---- 3. plan catalogue (mirror of PLANS / SHAPE_OF_PLAN in development/config.ts) ------
create or replace function public.dev_plan_phys(p_plan int) returns text[] language sql immutable as $$
  select case p_plan
    when 0 then array['climbing','endurance','hills']
    when 1 then array['sprint','acceleration','flat']
    when 2 then array['timeTrial','flat','endurance']
    when 3 then array['hills','acceleration','climbing']
    when 4 then array['flat','endurance','hills']
    when 5 then array['endurance','flat','acceleration']
    when 6 then array['endurance','hills','flat'] end;
$$;
create or replace function public.dev_plan_tech(p_plan int) returns text[] language sql immutable as $$
  select case p_plan
    when 0 then array['descending','cornering']
    when 1 then array['packRiding','bikeHandling']
    when 2 then array['cornering','bikeHandling']
    when 3 then array['cornering','descending']
    when 4 then array['roughSurface','wetHandling']
    when 5 then array['descending','bikeHandling']
    when 6 then array['packRiding','bikeHandling'] end;
$$;
create or replace function public.dev_shape_plan(p_shape text) returns int language sql immutable as $$
  select case p_shape when 'climber' then 0 when 'sprinter' then 1 when 'timeTrial' then 2 when 'puncheur' then 3
    when 'classics' then 4 when 'rouleur' then 5 when 'allrounder' then 6 else 6 end;
$$;
-- performance attributes in the production SHAPES (lib/rider/config.ts) — strong / weak
create or replace function public.dev_shape_strong(p_shape text) returns text[] language sql immutable as $$
  select case p_shape
    when 'climber' then array['climbing','hills','acceleration'] when 'sprinter' then array['sprint','flat','acceleration']
    when 'timeTrial' then array['flat','endurance','timeTrial'] when 'puncheur' then array['hills','acceleration']
    when 'classics' then array[]::text[] when 'rouleur' then array['flat','endurance'] else array['endurance'] end;
$$;
create or replace function public.dev_shape_weak(p_shape text) returns text[] language sql immutable as $$
  select case p_shape
    when 'climber' then array['flat','sprint'] when 'sprinter' then array['climbing','hills'] when 'timeTrial' then array['climbing','sprint']
    when 'puncheur' then array['flat','endurance'] when 'classics' then array['climbing','sprint'] when 'rouleur' then array['climbing','hills']
    else array[]::text[] end;
$$;
-- soft-cap gap of one performance attribute for a rider of natural shape p_shape
create or replace function public.dev_attribute_gap(p_shape text, p_attr text) returns int language sql immutable as $$
  select case
    when p_shape = 'allrounder' then 10
    when p_attr = any (public.dev_plan_phys(public.dev_shape_plan(p_shape))) or p_attr = any (public.dev_shape_strong(p_shape)) then 0
    when p_attr = any (public.dev_shape_weak(p_shape)) then 45
    else 20 end;
$$;
create or replace function public.dev_efficiency(p_readiness numeric, p_strict boolean default true) returns numeric language sql immutable as $$
  select case when p_readiness >= 80 then 1.0
    when p_readiness >= 60 then (case when p_strict then 0.90 else 0.95 end)
    when p_readiness >= 40 then (case when p_strict then 0.70 else 0.85 end)
    when p_readiness >= 20 then (case when p_strict then 0.45 else 0.70 end)
    else (case when p_strict then 0.25 else 0.50 end) end;
$$;
revoke all on function public.dev_plan_phys(int), public.dev_plan_tech(int), public.dev_shape_plan(text), public.dev_shape_strong(text),
  public.dev_shape_weak(text), public.dev_attribute_gap(text, text), public.dev_efficiency(numeric, boolean) from public, anon, authenticated;

-- ---- 4. saving a plan: plan 0..6 + mode, same calendar / Tour rules as save_my_training_plan ----------------
create or replace function public.save_my_development_plan(p_plan_id int, p_mode text)
returns public.training_plans
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rider uuid;
  v_now timestamptz := clock_timestamp();
  v_season text;
  v_week int;
  v_row public.training_plans;
  v_lead text[] := array['climbing','sprint','timeTrial','hills','flat','endurance','endurance'];
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.development_model_enabled() then raise exception 'model_disabled'; end if;
  select id into v_rider from public.riders where player_id = v_uid;
  if v_rider is null then raise exception 'no_rider'; end if;
  if p_plan_id is null or p_plan_id not between 0 and 6 or p_mode is null or p_mode not in ('basic', 'full') then
    raise exception 'invalid_focus';
  end if;

  v_season := public.season_id_at(v_now);
  v_week := public.training_plannable_week(v_now);
  if v_week is null then raise exception 'no_plannable_week'; end if;

  perform pg_advisory_xact_lock(hashtextextended('training-tour:' || v_rider::text, 0));
  if exists (
    select 1 from public.tour_registrations r join public.tour_schedule s on s.tour_id = r.tour_id
    where r.rider_id = v_rider and r.season_id = v_season and s.week_number = v_week
  ) then raise exception 'tour_conflict'; end if;

  -- week_type/focus/intensity keep their V1 constraints (placeholders describing the plan); plan_id + mode are the real input.
  insert into public.training_plans (rider_id, season_id, week_number, week_type, focus, intensity, plan_id, mode)
  values (v_rider, v_season, v_week, 'performance', v_lead[p_plan_id + 1], case p_mode when 'full' then 'hard' else 'normal' end, p_plan_id, p_mode)
  on conflict (rider_id, season_id, week_number) do nothing
  returning * into v_row;
  if v_row.id is null then raise exception 'already_planned'; end if;
  return v_row;
end;
$$;
revoke all on function public.save_my_development_plan(int, text) from public, anon, authenticated;
grant execute on function public.save_my_development_plan(int, text) to authenticated;

-- ---- 5. processing one V2 week -----------------------------------------------------------------------
create or replace function public.apply_development_plan_v2(p_plan_id uuid)
returns table(primary_gain int, secondary_gain int, already_processed boolean)
language plpgsql
security definer set search_path = public
as $$
declare
  -- ---- constants: mirror DEV_CONFIG (development/config.ts) ----
  c_threshold constant float8 := 12;      c_max constant float8 := 200;
  c_cphys constant float8 := 1.8;         c_ctech constant float8 := 6.5;      c_share constant float8 := 0.8;
  c_coef constant float8[] := array[1.15, 0.95, 0.75]; c_other constant float8 := 0.35; c_coef_tech constant float8[] := array[0.85, 0.45];
  c_tech_weekly_max constant int := 4;
  c_w_tr constant float8 := 0.30;         c_w_pr constant float8 := 0.15;      c_gmin constant float8 := 0.6; c_gmax constant float8 := 1.5;
  c_cap_base constant float8 := 80;       c_cap_slope constant float8 := 1.25; c_cap_exp constant float8 := 2;
  c_soft_off constant float8 := 10;       c_soft_w constant float8 := 7;
  c_room_tech_span constant float8 := 60; c_room_tech_min constant float8 := 0.1;
  c_rec_day_e constant float8 := 5;       c_rec_day_f constant float8 := 4;    c_rec_base constant float8 := 0.75; c_rec_slope constant float8 := 0.5;

  v_applied timestamptz; v_rider uuid; v_season text; v_week int; v_plan int; v_mode text;
  v_owner uuid; v_age int; v_attrs jsonb; v_cond jsonb; v_shape text; v_apt jsonb; v_aptv float8; v_techcap float8;
  c_apt_phys constant float8 := 30; c_tech_cap_base constant float8 := 160; c_tech_cap_spread constant float8 := 40;
  v_po float8; v_tr float8; v_pr float8; v_rec float8;
  v_league text; v_is_admin boolean; v_league_cap int; v_team_cap int; v_cap int; v_tl int; v_rl int; v_tcl int; v_etl int; v_erl int;
  v_fac_train float8; v_fac_rec float8;
  v_g float8; v_al float8; v_alt float8; v_cap0 float8; v_a float8; v_e float8; v_f float8; v_read float8; v_eff float8;
  v_phys text[]; v_tech text[]; v_attr text; v_i int; v_coef float8; v_gap int; v_cur float8; v_room float8; v_raw float8;
  v_prog float8; v_total float8; v_gain int; v_new float8; v_first_gain int := 0; v_tech_gain int := 0;
  v_cost float8; v_fat float8; v_days float8; v_rm float8; v_ne numeric; v_nf numeric;
begin
  select applied_at, rider_id, season_id, week_number, plan_id, mode
    into v_applied, v_rider, v_season, v_week, v_plan, v_mode
  from public.training_plans where id = p_plan_id for update;
  if v_rider is null then raise exception 'plan_not_found'; end if;
  if v_plan is null or v_mode is null then raise exception 'not_a_v2_plan'; end if;

  select player_id, age, attributes, condition, inferred_archetype, potential, trainability, professionalism, recovery, aptitude_profile
    into v_owner, v_age, v_attrs, v_cond, v_shape, v_po, v_tr, v_pr, v_rec, v_apt
  from public.riders where id = v_rider for update;
  if v_owner is null then raise exception 'no_owner'; end if;
  if v_applied is not null then return query select 0, 0, true; return; end if;
  if not public.training_plan_is_due(v_season, v_week, now()) then raise exception 'not_due'; end if;

  -- Training Center / Recovery Center multipliers of the existing facility system (same maths as V1)
  select coalesce(training_level, 1), coalesce(recovery_level, 1), coalesce(team_center_level, 1) into v_tl, v_rl, v_tcl
    from public.player_facilities where player_id = v_owner;
  v_tl := coalesce(v_tl, 1); v_rl := coalesce(v_rl, 1); v_tcl := coalesce(v_tcl, 1);
  select exists(select 1 from public.admin_users a where a.user_id = v_owner) into v_is_admin;
  select league into v_league from public.profiles where id = v_owner;
  v_league_cap := case coalesce(v_league, 'rookie') when 'rookie' then 1 when 'amateur' then 2 when 'continental' then 3 when 'pro' then 4 when 'elite' then 5 else 1 end;
  if v_is_admin then v_league_cap := 5; end if;
  v_team_cap := least(5, v_tcl + 1); v_cap := least(v_league_cap, v_team_cap);
  v_etl := least(v_tl, v_cap); v_erl := least(v_rl, v_cap);
  v_fac_train := 1 + case
    when v_age <= 23 then case when v_etl >= 2 then 0.15 else 0 end
    when v_age <= 27 then case when v_etl >= 3 then 0.10 else 0 end
    when v_age <= 31 then case when v_etl >= 4 then 0.05 else 0 end
    else case when v_etl >= 5 then 0.03 else 0 end end;
  v_fac_rec := case v_erl when 1 then 1.00 when 2 then 1.05 when 3 then 1.10 when 4 then 1.15 when 5 then 1.20 else 1.00 end;

  v_e := (v_cond ->> 'energy')::float8; v_f := (v_cond ->> 'fatigue')::float8;
  v_read := (v_e + (100 - v_f)) / 2;
  v_eff := public.dev_efficiency(v_read::numeric, true)::float8;
  v_a := case v_mode when 'full' then 1.0 else 0.75 end;
  v_g := greatest(c_gmin, least(c_gmax, 1 + c_w_tr * (v_tr - 50) / 50 + c_w_pr * (v_pr - 50) / 50));
  v_al := case when v_age <= 19 then 1.30 when v_age <= 22 then 1.20 when v_age <= 25 then 1.10 when v_age <= 28 then 1.00 when v_age <= 31 then 0.80 when v_age <= 34 then 0.55 else 0.30 end;
  v_alt := (1 + v_al) / 2;
  v_cap0 := c_cap_base + c_cap_slope * 100 * power(v_po / 100, c_cap_exp);
  v_phys := public.dev_plan_phys(v_plan); v_tech := public.dev_plan_tech(v_plan);

  -- 7 performance attributes
  foreach v_attr in array array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'] loop
    v_i := array_position(v_phys, v_attr);
    v_coef := case when v_i is null then c_other else c_coef[v_i] end;
    v_gap := public.dev_attribute_gap(v_shape, v_attr);
    v_cur := (v_attrs ->> v_attr)::float8;
    v_aptv := coalesce((v_apt ->> v_attr)::float8, 0);
    v_room := case when v_cur >= c_max then 0 else 1 / (1 + exp((v_cur - (v_cap0 - v_gap + c_apt_phys * v_aptv - c_soft_off)) / c_soft_w)) end;
    v_raw := c_threshold * v_coef * c_cphys * v_a * c_share * v_eff * v_g * v_al * v_room * v_fac_train;
    insert into public.rider_training_progress (rider_id, attribute, progress) values (v_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.rider_training_progress where rider_id = v_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int);
    v_new := v_cur + v_gain;
    update public.rider_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end, updated_at = now()
      where rider_id = v_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
    v_first_gain := v_first_gain + v_gain;
  end loop;

  -- 2 technique attributes of the plan (weekly cap +4 each)
  for v_i in 1..2 loop
    v_attr := v_tech[v_i];
    v_cur := (v_attrs ->> v_attr)::float8;
    v_room := greatest(c_room_tech_min, least(1, (c_max - v_cur) / c_room_tech_span));
    if v_apt ? v_attr then
      v_techcap := c_tech_cap_base + c_tech_cap_spread * (v_apt ->> v_attr)::float8;
      v_room := case when v_cur >= c_max then 0 else v_room / (1 + exp((v_cur - (v_techcap - c_soft_off)) / c_soft_w)) end;
    end if;
    v_raw := c_threshold * c_coef_tech[v_i] * c_ctech * v_a * (1 - c_share) * v_eff * v_g * v_alt * v_room;
    insert into public.rider_training_progress (rider_id, attribute, progress) values (v_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.rider_training_progress where rider_id = v_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int, c_tech_weekly_max);
    v_new := v_cur + v_gain;
    update public.rider_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end, updated_at = now()
      where rider_id = v_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
    v_tech_gain := v_tech_gain + v_gain;
  end loop;

  -- condition: full = -15 E / +18 F / 4 recovery days, basic = -10 / +10 / 5 days; recovery day +5 E / -4 F x recovery multiplier
  v_cost := case v_mode when 'full' then 15 else 10 end; v_fat := case v_mode when 'full' then 18 else 10 end; v_days := case v_mode when 'full' then 4 else 5 end;
  v_rm := (c_rec_base + c_rec_slope * v_rec / 100) * v_fac_rec;
  v_ne := least(100, greatest(0, round((v_e - v_cost + v_days * c_rec_day_e * v_rm)::numeric)));
  v_nf := least(100, greatest(0, round((v_f + v_fat - v_days * c_rec_day_f * v_rm)::numeric)));
  update public.riders set attributes = v_attrs,
    condition = jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(v_ne)), '{fatigue}', to_jsonb(v_nf)), condition_previous = v_cond
   where id = v_rider;
  update public.training_plans set applied_at = now(), primary_attr = v_phys[1], primary_gain = v_first_gain, secondary_attr = v_tech[1], secondary_gain = v_tech_gain
   where id = p_plan_id;
  return query select v_first_gain, v_tech_gain, false;
end;
$$;
revoke all on function public.apply_development_plan_v2(uuid) from public, anon, authenticated;

-- ---- 6. dispatch: V2 plans (plan_id set) go to the V2 function, everything else to the V1 function ----------
create or replace function public.process_my_due_training()
returns int
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_v2 boolean;
  v_already boolean;
  v_done int := 0;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  for v_id, v_v2 in
    select tp.id, tp.plan_id is not null
    from public.training_plans tp join public.riders r on r.id = tp.rider_id
    where r.player_id = v_uid and tp.applied_at is null and public.training_plan_is_due(tp.season_id, tp.week_number, now())
    order by public.season_number_of(tp.season_id), tp.week_number
  loop
    if v_v2 then
      select a.already_processed into v_already from public.apply_development_plan_v2(v_id) a;
    else
      select a.already_processed into v_already from public.apply_training_plan_internal(v_id) a;
    end if;
    if not v_already then v_done := v_done + 1; end if;
  end loop;
  return v_done;
end;
$$;
revoke all on function public.process_my_due_training() from public, anon, authenticated;
grant execute on function public.process_my_due_training() to authenticated;

-- ---- 7. season start: offseason recovery + Vitality decline of the physical attributes ---------------------
create or replace function public.apply_development_season_start(p_rider uuid)
returns void
language plpgsql
security definer set search_path = public
as $$
declare
  c_floor constant int := 20;
  v_age int; v_attrs jsonb; v_cond jsonb; v_dec jsonb; v_vit int; v_onset int; v_loss float8; v_attr text; v_f float8; v_d float8; v_g int;
begin
  select age, attributes, condition, decline_progress, vitality into v_age, v_attrs, v_cond, v_dec, v_vit from public.riders where id = p_rider for update;
  if v_age is null then return; end if;
  v_cond := jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(least(100, (v_cond ->> 'energy')::numeric + 50))),
                      '{fatigue}', to_jsonb(greatest(0, (v_cond ->> 'fatigue')::numeric - 50)));
  v_onset := 29 + floor((v_vit - 1) / 25.0)::int;
  if v_age >= v_onset then
    v_loss := 0.8 + 0.4 * (v_age - v_onset);
    foreach v_attr in array array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'] loop
      v_f := case v_attr when 'sprint' then 1.4 when 'acceleration' then 1.4 when 'endurance' then 0.7 else 1 end;
      v_d := coalesce((v_dec ->> v_attr)::float8, 0) + v_loss * v_f;
      v_g := floor(v_d)::int;
      if v_g > 0 then
        v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(greatest(c_floor, (v_attrs ->> v_attr)::int - v_g)));
        v_d := v_d - v_g;
      end if;
      v_dec := jsonb_set(v_dec, array[v_attr], to_jsonb(v_d));
    end loop;
  end if;
  update public.riders set attributes = v_attrs, condition = v_cond, decline_progress = v_dec where id = p_rider;
end;
$$;
revoke all on function public.apply_development_season_start(uuid) from public, anon, authenticated;

-- ---- 8. season change: the existing aging function + ONE hook (skipped while the switch is OFF) -------------------
create or replace function public.process_season_aging()
returns void
language plpgsql
security definer set search_path = public
as $$
declare
  v_anchor            date := date '2026-08-17'; -- SEASON_ONE_START
  v_season_length_days int  := 70;                -- SEASON_LENGTH_DAYS
  v_days_since_start  int;
  v_current_season    int;
  v_last_processed    int;
  v_season_number     int;
  v_season_id         text;
  v_season_start      date;
  v_next_season_start date;
  v_claimed_id        text;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;

  v_days_since_start := greatest(0, current_date - v_anchor);
  v_current_season := floor(v_days_since_start::numeric / v_season_length_days) + 1;

  select coalesce(max(season_number), 0) into v_last_processed from public.season_transition_processing;

  for v_season_number in (v_last_processed + 1)..(v_current_season - 1) loop
    v_season_id := 'season-' || v_season_number;
    v_season_start := v_anchor + (v_season_number - 1) * v_season_length_days;
    v_next_season_start := v_season_start + v_season_length_days;

    insert into public.season_transition_processing (season_id, season_number)
    values (v_season_id, v_season_number)
    on conflict (season_id) do nothing
    returning season_id into v_claimed_id;

    if v_claimed_id is not null then
      update public.riders set age = age + 1 where created_at < v_next_season_start;

      -- Development model V2 (only while the switch is ON): offseason recovery + Vitality decline for the riders just aged.
      if public.development_model_enabled() then
        perform public.apply_development_season_start(r.id) from public.riders r where r.created_at < v_next_season_start;
      end if;

      update public.market_riders set age = age + 1
      where generated_at < v_next_season_start and status = 'available' and acquired_rider_id is null;

      -- Returned riders: copy the aged identity, keep them in the current season's pool.
      update public.market_riders m
         set age = r.age, season_id = 'season-' || v_current_season
        from public.riders r
       where m.acquired_rider_id = r.id and m.status = 'available' and r.on_market;
    end if;
  end loop;
end;
$$;
revoke all on function public.process_season_aging() from public;
grant execute on function public.process_season_aging() to authenticated;


-- ======== 20261117_02_ovr_f4 ========
-- ============================================================================
-- ONE official OVR (decision C-083, model F4) - SQL twin of lib/rider/score.ts overallRating().
--   V   = 0.60 x mean(3 best of the 7 Performance attributes) + 0.40 x mean(all 7)
--   OVR = round(0.60 V + 0.15 best Tactics + 0.10 best Technique + 0.15 Experience), clamped 1..200
-- Why this migration is needed: rider_overall_rating() decides the league eligibility limits (acquire/keep) in
-- rider_league_eligible(). If the profile/market show the F4 OVR while this function kept the old 50/25/20/5 mean-based formula,
-- the same rider would have two different OVRs. Only the body of ONE function changes (same name/signature/grants); no table,
-- no data, no limit value and no other function is touched. The limits table has no numbers yet, so no existing eligibility changes.
-- Exact integer form: 700 x OVR = 84 x top3Sum + 24 x sum7 + 105 x bestTactic + 70 x bestTechnique + 105 x Experience
-- (identical rounding to the TypeScript side; round half up). NOT applied by anyone - the owner runs it.
-- ============================================================================
create or replace function public.rider_overall_rating(p_attrs jsonb)
returns int
language sql
immutable
as $$
  with perf as (
    select (p_attrs ->> k)::numeric as v
      from unnest(array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration']) as k
  ), top3 as (
    select coalesce(sum(v), 0) as s from (select v from perf order by v desc limit 3) t
  )
  select greatest(1, least(200, floor((
      84 * (select s from top3)
      + 24 * (select sum(v) from perf)
      + 105 * greatest((p_attrs ->> 'positioning')::numeric, (p_attrs ->> 'attackTiming')::numeric, (p_attrs ->> 'reaction')::numeric,
                       (p_attrs ->> 'energyManagement')::numeric, (p_attrs ->> 'breakawaySkill')::numeric)
      + 70 * greatest((p_attrs ->> 'descending')::numeric, (p_attrs ->> 'bikeHandling')::numeric, (p_attrs ->> 'cornering')::numeric,
                      (p_attrs ->> 'packRiding')::numeric, (p_attrs ->> 'wetHandling')::numeric, (p_attrs ->> 'roughSurface')::numeric)
      + 105 * (p_attrs ->> 'experience')::numeric
      + 350) / 700)))::int;
$$;
grant execute on function public.rider_overall_rating(jsonb) to authenticated;


-- ======== 20261117_03_rider_state_model ========
-- ============================================================================
-- Rider State model 1.0 (Energy / Fatigue / Form / Fitness / Morale) - stages A-C: storage, daily regeneration, Fitness and Form.
-- NOT RUN ON ANY DATABASE. Requires 20261117_01 (vitality, plan_id/mode) first. Behaviour is gated by rider_state_settings.enabled (default FALSE):
-- while it is FALSE nothing changes except new nullable/defaulted columns, the deterministic backfill below and the tables that stay empty.
--
-- Why each part is needed (owner brief 2026-11-17):
--  * three hidden individual coefficients (energy economy, fatigue resistance, recovery) - stored, derived once from the rider id, copied on transfer;
--  * condition corrected ONCE for riders still holding the old defaults (Form 50 / Fitness 60 / Morale 70): Form 75, Fitness 65-85, Morale 60-90;
--    real Energy / Fatigue and every value that is not the untouched default stay as they are;
--  * state_at = the exact instant up to which the state has been processed: regeneration is credited continuously for the real elapsed time
--    (daily rate x seconds / 86400), only when a rider is touched, so catching up is idempotent (never twice for the same time) and no job has to
--    update all riders every minute;
--  * rider_weekly_state = the history behind the 3-week preparedness and Fitness; rider_load_events = the interface through which the future Race
--    Engine reports stage load (nothing writes there yet);
--  * rider_state_catch_up_internal() = the single chronological loop (load -> regeneration -> weekly evaluation, day by day). It is called before
--    training, before a transfer, and (by the future engine) before a race; refresh_my_rider_state() lets the owner's profile read current values.
-- Chronology: the loop takes the NEXT item in time - the end of a game week (Monday 00:00 UTC) or a load event with its exact time - regenerates for exactly
-- the elapsed time up to it, applies it, and continues; the week end goes first when times are equal. A training plan's load is applied at the instant its
-- week ends, followed by the weekly Fitness / Form evaluation. The old plan functions
-- still compute their weekly Energy/Fatigue delta (with recovery days); the loop restores Energy/Fatigue right after calling them and applies the new
-- load instead - so the old weekly recovery days are never counted. Attribute training (and its readiness input) is untouched.
-- ============================================================================

-- ---- 1. switch (OFF) ----
create table if not exists public.rider_state_settings (
  singleton boolean primary key default true check (singleton),
  enabled   boolean not null default false
);
insert into public.rider_state_settings (singleton, enabled) values (true, false) on conflict (singleton) do nothing;
alter table public.rider_state_settings enable row level security;
revoke all on public.rider_state_settings from public, anon, authenticated;

create or replace function public.rider_state_enabled()
returns boolean language sql stable security definer set search_path = public
as $$ select coalesce((select enabled from public.rider_state_settings where singleton), false); $$;
grant execute on function public.rider_state_enabled() to authenticated;

-- ---- 2. columns (hidden: no client grant is added) ----
alter table public.riders        add column if not exists vitality int not null default 50 check (vitality between 1 and 100);
alter table public.market_riders add column if not exists vitality int not null default 50 check (vitality between 1 and 100);
alter table public.riders        add column if not exists aptitude_profile jsonb not null default '{}'::jsonb;
alter table public.market_riders add column if not exists aptitude_profile jsonb not null default '{}'::jsonb;
alter table public.riders        add column if not exists energy_efficiency  float8 check (energy_efficiency  between 0.70 and 1.30);
alter table public.riders        add column if not exists fatigue_resistance float8 check (fatigue_resistance between 0.70 and 1.30);
alter table public.riders        add column if not exists recovery_coef      float8 check (recovery_coef      between 0.90 and 1.10);
alter table public.riders        add column if not exists fitness_peak       float8 check (fitness_peak between 0 and 100);
alter table public.riders        add column if not exists state_at           timestamptz;
alter table public.riders        add column if not exists state_model_version int not null default 0;
alter table public.market_riders add column if not exists energy_efficiency  float8 check (energy_efficiency  between 0.70 and 1.30);
alter table public.market_riders add column if not exists fatigue_resistance float8 check (fatigue_resistance between 0.70 and 1.30);
alter table public.market_riders add column if not exists recovery_coef      float8 check (recovery_coef      between 0.90 and 1.10);
alter table public.market_riders add column if not exists fitness_peak       float8 check (fitness_peak between 0 and 100);

-- ---- 3. deterministic helpers (pure functions of the rider id; TypeScript twin: coefficientsFromUniforms()) ----
create or replace function public.rst_unit(p_id uuid, p_salt text)
returns float8 language sql immutable
as $$ select (('x' || substr(md5(p_id::text || ':' || p_salt), 1, 8))::bit(32)::bigint)::float8 / 4294967296.0; $$;

create or replace function public.rst_energy_eff(p_id uuid)  returns float8 language sql immutable
as $$ select 0.70 + 0.60 * (public.rst_unit(p_id, 'ee1') + public.rst_unit(p_id, 'ee2')) / 2; $$;
create or replace function public.rst_fatigue_res(p_id uuid) returns float8 language sql immutable
as $$ select 0.70 + 0.60 * (public.rst_unit(p_id, 'fr1') + public.rst_unit(p_id, 'fr2')) / 2; $$;
create or replace function public.rst_recovery_coef(p_id uuid) returns float8 language sql immutable
as $$ select 0.90 + 0.20 * (public.rst_unit(p_id, 'rc1') + public.rst_unit(p_id, 'rc2')) / 2; $$;

-- the old untouched defaults (nothing ever changed Form / Fitness / Morale, so a rider with exactly 50/60/70 never had them set by the game)
create or replace function public.rst_condition_is_legacy(p_cond jsonb)
returns boolean language sql immutable
as $$ select (p_cond ->> 'form')::numeric = 50 and (p_cond ->> 'fitness')::numeric = 60 and (p_cond ->> 'morale')::numeric = 70; $$;

create or replace function public.rst_fresh_condition(p_id uuid, p_cond jsonb)
returns jsonb language sql immutable
as $$ select jsonb_set(jsonb_set(jsonb_set(p_cond, '{form}', to_jsonb(75)),
                                 '{fitness}', to_jsonb(65 + floor(public.rst_unit(p_id, 'fit') * 21)::int)),
                       '{morale}', to_jsonb(60 + floor(public.rst_unit(p_id, 'mor') * 31)::int)); $$;

-- ---- 4. new rows (any insert path: starter rider, admin, AI, market) get the model's start values; explicit values are respected ----
create or replace function public.riders_state_init()
returns trigger language plpgsql
as $$
begin
  new.energy_efficiency  := coalesce(new.energy_efficiency,  public.rst_energy_eff(new.id));
  new.fatigue_resistance := coalesce(new.fatigue_resistance, public.rst_fatigue_res(new.id));
  new.recovery_coef      := coalesce(new.recovery_coef,      public.rst_recovery_coef(new.id));
  if new.state_model_version = 0 then
    if public.rst_condition_is_legacy(new.condition) then
      new.condition := public.rst_fresh_condition(new.id, new.condition);
      new.condition_previous := new.condition;
    end if;
    new.state_model_version := 1;
  end if;
  new.fitness_peak := coalesce(new.fitness_peak, (new.condition ->> 'fitness')::float8);
  new.state_at     := coalesce(new.state_at, now());
  return new;
end;
$$;
drop trigger if exists riders_state_init on public.riders;
create trigger riders_state_init before insert on public.riders for each row execute function public.riders_state_init();

create or replace function public.market_riders_state_init()
returns trigger language plpgsql
as $$
begin
  new.energy_efficiency  := coalesce(new.energy_efficiency,  public.rst_energy_eff(new.id));
  new.fatigue_resistance := coalesce(new.fatigue_resistance, public.rst_fatigue_res(new.id));
  new.recovery_coef      := coalesce(new.recovery_coef,      public.rst_recovery_coef(new.id));
  if public.rst_condition_is_legacy(new.condition) then new.condition := public.rst_fresh_condition(new.id, new.condition); end if;
  new.fitness_peak := coalesce(new.fitness_peak, (new.condition ->> 'fitness')::float8);
  return new;
end;
$$;
drop trigger if exists market_riders_state_init on public.market_riders;
create trigger market_riders_state_init before insert on public.market_riders for each row execute function public.market_riders_state_init();

-- ---- 5. one-time backfill of existing rows (idempotent: only fills what is NULL / still version 0) ----
update public.riders set
  energy_efficiency  = coalesce(energy_efficiency,  public.rst_energy_eff(id)),
  fatigue_resistance = coalesce(fatigue_resistance, public.rst_fatigue_res(id)),
  recovery_coef      = coalesce(recovery_coef,      public.rst_recovery_coef(id))
where energy_efficiency is null or fatigue_resistance is null or recovery_coef is null;

update public.riders set
  condition = case when public.rst_condition_is_legacy(condition) then public.rst_fresh_condition(id, condition) else condition end,
  state_model_version = 1
where state_model_version = 0;
update public.riders set fitness_peak = (condition ->> 'fitness')::float8 where fitness_peak is null;
-- existing riders: processed up to the moment of the migration (nothing is credited retroactively)
update public.riders set state_at = now() where state_at is null;

update public.market_riders set
  energy_efficiency  = coalesce(energy_efficiency,  public.rst_energy_eff(id)),
  fatigue_resistance = coalesce(fatigue_resistance, public.rst_fatigue_res(id)),
  recovery_coef      = coalesce(recovery_coef,      public.rst_recovery_coef(id)),
  condition = case when public.rst_condition_is_legacy(condition) then public.rst_fresh_condition(id, condition) else condition end
where energy_efficiency is null or fatigue_resistance is null or recovery_coef is null or public.rst_condition_is_legacy(condition);
update public.market_riders set fitness_peak = (condition ->> 'fitness')::float8 where fitness_peak is null;

alter table public.riders        alter column energy_efficiency set not null, alter column fatigue_resistance set not null,
                                 alter column recovery_coef set not null, alter column fitness_peak set not null, alter column state_at set not null;
alter table public.market_riders alter column energy_efficiency set not null, alter column fatigue_resistance set not null,
                                 alter column recovery_coef set not null, alter column fitness_peak set not null;

-- ---- 6. history + Race Engine load interface ----
create table if not exists public.rider_weekly_state (
  rider_id       uuid not null references public.riders (id) on delete cascade,
  week_start     date not null,
  training_units float8 not null,
  race_units     float8 not null,
  stimulus       float8 not null,
  energy_end     float8 not null,
  fatigue_end    float8 not null,
  fitness_end    float8 not null,
  form_end       float8 not null,
  primary key (rider_id, week_start)
);
alter table public.rider_weekly_state enable row level security;
revoke all on public.rider_weekly_state from public, anon, authenticated;

create table if not exists public.rider_load_events (
  id           bigserial primary key,
  rider_id     uuid not null references public.riders (id) on delete cascade,
  at           timestamptz not null,           -- the exact time of the load (e.g. the end of the stage)
  energy_base  float8 not null check (energy_base >= 0),
  fatigue_base float8 not null check (fatigue_base >= 0),
  race_units   float8 not null default 0 check (race_units >= 0),
  source_key   text not null,
  applied_at   timestamptz,
  unique (rider_id, source_key)
);
create index if not exists rider_load_events_open_idx on public.rider_load_events (rider_id, at) where applied_at is null;
alter table public.rider_load_events enable row level security;
revoke all on public.rider_load_events from public, anon, authenticated;

-- Trusted callers only (the future Race Engine / admin tooling): the BASE load of a stage; the rider's own coefficients scale it when it is applied.
-- Idempotent per source_key (the same stage reported twice is stored once).
create or replace function public.record_rider_stage_load(p_rider uuid, p_at timestamptz, p_energy float8, p_fatigue float8, p_race_units float8, p_source_key text)
returns void language sql security definer set search_path = public
as $$
  insert into public.rider_load_events (rider_id, at, energy_base, fatigue_base, race_units, source_key)
  values (p_rider, p_at, p_energy, p_fatigue, p_race_units, p_source_key)
  on conflict (rider_id, source_key) do nothing;
$$;
revoke all on function public.record_rider_stage_load(uuid, timestamptz, float8, float8, float8, text) from public, anon, authenticated;

-- ---- 7. the chronological catch-up (SQL twin of lib/training/state/core.ts catchUp(); parity test: supabase/tests/rider_state.test.sh) ----
create or replace function public.rider_state_catch_up_internal(p_rider uuid, p_now timestamptz)
returns void
language plpgsql
security definer set search_path = public
as $$
declare
  c_anchor constant timestamptz := timestamptz '2026-08-17 00:00:00+00';  -- SEASON_ONE_START, a Monday 00:00 UTC
  -- ---- configuration (mirrors lib/training/state/config.ts STATE_CONFIG; tunable working values) ----
  c_regen_e_base constant float8 := 9;     c_regen_e_slope constant float8 := 0.04;
  c_regen_f_base constant float8 := 6;     c_regen_f_slope constant float8 := 0.04;
  c_train_e constant float8 := 30;         c_train_f constant float8 := 22;
  c_sat constant float8 := 1.0;            c_ov_f_from constant float8 := 60;  c_ov_f_span constant float8 := 40;  c_ov_e_below constant float8 := 25;  c_ov_cut constant float8 := 0.6;
  c_g_base constant float8 := 0.30;        c_g_max constant float8 := 4;
  c_age_mid constant float8 := 24;         c_age_w constant float8 := 2.5;     c_age_floor constant float8 := 0.35;  c_age_span constant float8 := 1.15;
  c_vit_base constant float8 := 0.85;      c_vit_slope constant float8 := 0.30;
  c_tr_w constant float8 := 0.30;          c_pr_w constant float8 := 0.15;     c_g_min constant float8 := 0.6;       c_g_hi constant float8 := 1.5;
  c_rebuild constant float8 := 0.12;       c_rebuild_age constant float8 := 0.15;  c_rebuild_ret_min constant float8 := 0.3;
  c_inact_below constant float8 := 0.30;   c_inact_loss constant float8 := 0.6;
  c_age_loss constant float8 := 0.05;      c_age_relief constant float8 := 0.5;  c_over_loss constant float8 := 0.5;
  c_onset_base constant int := 29;         c_onset_step constant float8 := 25;
  c_w_fit constant float8 := 0.35;         c_w_en constant float8 := 0.20;     c_w_fat constant float8 := 0.20;      c_w_prep constant float8 := 0.25;
  c_prep_neutral constant float8 := 0.45;  c_gamma constant float8 := 1.2;     c_smooth constant float8 := 0.5;
  c_max_items constant int := 4000;
  r public.riders;
  pl public.training_plans;
  v_cond jsonb;
  v_cursor timestamptz; v_t timestamptz; v_boundary timestamptz; v_ev_at timestamptz; v_ev_time timestamptz; v_ev_id bigint; v_ev_e float8; v_ev_f float8;
  v_week bigint; v_take_boundary boolean; v_secs float8; v_i int;
  e float8; f float8; k float8; peak float8; form float8;
  v_units float8; v_race float8; v_s float8; v_raw float8; v_o float8; v_l float8; v_prep float8; v_target float8;
  v_onset int; v_growth float8; v_ret float8; v_regain float8; v_inact float8; v_ageloss float8; v_over float8; v_ws date;
  s1 float8; s2 float8; v_season text; v_wk int;
begin
  if not public.rider_state_enabled() then return; end if;
  select * into r from public.riders where id = p_rider for update;
  if r.id is null then return; end if;
  if p_now <= r.state_at then return; end if;                 -- nothing new has elapsed: reading the profile again credits nothing
  v_cursor := r.state_at;

  v_cond := r.condition;
  e := (v_cond ->> 'energy')::float8; f := (v_cond ->> 'fatigue')::float8; k := (v_cond ->> 'fitness')::float8; form := (v_cond ->> 'form')::float8;
  peak := r.fitness_peak;

  -- plans of weeks that ended on or before state_at and were never applied: attributes only (that time is already behind us);
  -- Energy / Fatigue are restored after the call, no load is added (nothing is credited or charged retroactively).
  for pl in
    select tp.* from public.training_plans tp
     where tp.rider_id = p_rider and tp.applied_at is null
       and public.training_plan_is_due(tp.season_id, tp.week_number, p_now)
       and c_anchor + (((public.season_number_of(tp.season_id) - 1) * 10 + tp.week_number) * 7) * interval '1 day' <= r.state_at
     order by public.season_number_of(tp.season_id), tp.week_number
  loop
    update public.riders set condition = jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(e)), '{fatigue}', to_jsonb(f)) where id = p_rider;
    if pl.plan_id is not null then perform public.apply_development_plan_v2(pl.id); else perform public.apply_training_plan_internal(pl.id); end if;
    select condition into v_cond from public.riders where id = p_rider;
  end loop;

  for v_i in 1..c_max_items loop
    v_week := floor(extract(epoch from (v_cursor - c_anchor)) / 604800)::bigint;       -- the game week the cursor is in
    v_boundary := c_anchor + (v_week + 1) * interval '7 days';                          -- its end
    select ev.id, ev.at, ev.energy_base, ev.fatigue_base into v_ev_id, v_ev_at, v_ev_e, v_ev_f
      from public.rider_load_events ev where ev.rider_id = p_rider and ev.applied_at is null and ev.at <= p_now order by ev.at, ev.id limit 1;
    v_ev_time := case when v_ev_id is null then null else greatest(v_ev_at, v_cursor) end;   -- a load reported late is applied at the cursor
    v_take_boundary := v_boundary <= p_now and (v_ev_time is null or v_boundary <= v_ev_time);
    exit when not v_take_boundary and v_ev_id is null;
    v_t := case when v_take_boundary then v_boundary else v_ev_time end;

    -- regeneration for exactly the elapsed time up to the next item
    v_secs := extract(epoch from (v_t - v_cursor))::float8;
    e := least(100, e + (c_regen_e_base + c_regen_e_slope * r.recovery) * r.recovery_coef * (v_secs / 86400.0));
    f := greatest(0, f - (c_regen_f_base + c_regen_f_slope * r.recovery) * r.recovery_coef * (v_secs / 86400.0));
    v_cursor := v_t;

    if v_take_boundary then
      -- the game week ends: the plan's load, then Fitness and Form
      v_units := 0;
      v_season := 'season-' || (v_week / 10 + 1);
      v_wk := (mod(v_week, 10) + 1)::int;
      select * into pl from public.training_plans tp where tp.rider_id = p_rider and tp.season_id = v_season and tp.week_number = v_wk;
      if pl.id is not null then
        v_units := case when pl.plan_id is not null then (case pl.mode when 'full' then 1.0 else 0.6 end)
                        when pl.week_type = 'technical' then 0.4
                        else (case pl.intensity when 'hard' then 1.0 when 'normal' then 0.7 else 0.4 end) end;
        if pl.applied_at is null then
          -- attribute training with the state as it is right now; the old weekly Energy/Fatigue delta of that function is thrown away
          update public.riders set condition = jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(e)), '{fatigue}', to_jsonb(f)) where id = p_rider;
          if pl.plan_id is not null then perform public.apply_development_plan_v2(pl.id); else perform public.apply_training_plan_internal(pl.id); end if;
          select condition into v_cond from public.riders where id = p_rider;
        end if;
        e := greatest(0, e - v_units * c_train_e * r.energy_efficiency);
        f := least(100, f + v_units * c_train_f * r.fatigue_resistance);
      end if;

      v_ws := ((v_boundary - interval '7 days') at time zone 'utc')::date;
      select coalesce(sum(ev.race_units), 0) into v_race from public.rider_load_events ev
       where ev.rider_id = p_rider and ev.at >= v_boundary - interval '7 days' and ev.at < v_boundary;
      v_l := v_units + v_race;
      v_raw := 1 - exp(-v_l / c_sat);
      v_o := greatest(least(greatest((f - c_ov_f_from) / c_ov_f_span, 0), 1), least(greatest((c_ov_e_below - e) / c_ov_e_below, 0), 1));
      v_s := v_raw * (1 - c_ov_cut * v_o);

      v_onset := c_onset_base + floor((r.vitality - 1) / c_onset_step)::int;
      v_growth := c_g_base * v_s * least(power((100 - k) / 20, 2), c_g_max)
                  * (c_age_floor + c_age_span / (1 + exp((r.age - c_age_mid) / c_age_w)))
                  * least(greatest(1 + c_tr_w * (r.trainability - 50) / 50 + c_pr_w * (r.professionalism - 50) / 50, c_g_min), c_g_hi)
                  * (c_vit_base + c_vit_slope * r.vitality / 100);
      v_ret := greatest(c_rebuild_ret_min, 1 / (1 + c_rebuild_age * greatest(0, r.age - v_onset)));
      v_regain := least(greatest(0, peak - k), c_rebuild * greatest(0, peak - k) * v_s * v_ret);
      v_inact := c_inact_loss * greatest(0, 1 - v_s / c_inact_below);
      v_ageloss := case when r.age >= v_onset then c_age_loss * (r.age - v_onset + 1) * (1 - c_age_relief * least(1, v_s)) else 0 end;
      v_over := c_over_loss * greatest(least(greatest((f - c_ov_f_from) / c_ov_f_span, 0), 1), least(greatest((c_ov_e_below - e) / c_ov_e_below, 0), 1));
      k := least(greatest(k + v_growth + v_regain - v_inact - v_ageloss - v_over, 0), 100);
      peak := greatest(peak, k);

      select stimulus into s1 from public.rider_weekly_state where rider_id = p_rider and week_start = v_ws - 7;
      select stimulus into s2 from public.rider_weekly_state where rider_id = p_rider and week_start = v_ws - 14;
      v_prep := 100 * (0.5 * v_s + 0.3 * coalesce(s1, c_prep_neutral) + 0.2 * coalesce(s2, c_prep_neutral));
      v_raw := c_w_fit * k + c_w_en * e + c_w_fat * (100 - f) + c_w_prep * v_prep;
      v_target := 100 * power(least(greatest(v_raw, 0), 100) / 100, c_gamma);
      form := least(greatest(form + c_smooth * (v_target - form), 0), 100);

      insert into public.rider_weekly_state (rider_id, week_start, training_units, race_units, stimulus, energy_end, fatigue_end, fitness_end, form_end)
      values (p_rider, v_ws, v_units, v_race, v_s, e, f, k, form)
      on conflict (rider_id, week_start) do update set training_units = excluded.training_units, race_units = excluded.race_units, stimulus = excluded.stimulus,
        energy_end = excluded.energy_end, fatigue_end = excluded.fatigue_end, fitness_end = excluded.fitness_end, form_end = excluded.form_end;
    else
      -- a stage / other load at its exact time, applied exactly once
      e := greatest(0, e - v_ev_e * r.energy_efficiency);
      f := least(100, f + v_ev_f * r.fatigue_resistance);
      update public.rider_load_events set applied_at = p_now where id = v_ev_id;
    end if;
  end loop;

  -- the rest of the time up to now
  v_secs := extract(epoch from (p_now - v_cursor))::float8;
  e := least(100, e + (c_regen_e_base + c_regen_e_slope * r.recovery) * r.recovery_coef * (v_secs / 86400.0));
  f := greatest(0, f - (c_regen_f_base + c_regen_f_slope * r.recovery) * r.recovery_coef * (v_secs / 86400.0));

  update public.riders
     set condition = jsonb_set(jsonb_set(jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(e)), '{fatigue}', to_jsonb(f)), '{fitness}', to_jsonb(k)), '{form}', to_jsonb(form)),
         fitness_peak = peak, state_at = p_now
   where id = p_rider;
end;
$$;
revoke all on function public.rider_state_catch_up_internal(uuid, timestamptz) from public, anon, authenticated;

-- many riders (race start list, admin): one call, only riders that are actually behind are written
create or replace function public.rider_state_catch_up_many(p_riders uuid[], p_now timestamptz)
returns int language plpgsql security definer set search_path = public
as $$
declare v_id uuid; v_n int := 0;
begin
  for v_id in select id from public.riders where id = any (p_riders) and state_at < p_now loop
    perform public.rider_state_catch_up_internal(v_id, p_now); v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;
revoke all on function public.rider_state_catch_up_many(uuid[], timestamptz) from public, anon, authenticated;

-- the owner's profile / any screen that needs the current state of the player's own rider
create or replace function public.refresh_my_rider_state()
returns void language plpgsql security definer set search_path = public
as $$
declare v_id uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  select id into v_id from public.riders where player_id = auth.uid();
  if v_id is not null then perform public.rider_state_catch_up_internal(v_id, now()); end if;
end;
$$;
revoke all on function public.refresh_my_rider_state() from public, anon, authenticated;
grant execute on function public.refresh_my_rider_state() to authenticated;

-- ---- 8. weekly training: ONE path. Switch ON -> the catch-up applies the plans in chronological order together with loads and regeneration;
--         switch OFF -> exactly the previous behaviour (copy of the 20261117_01 version). ----
create or replace function public.process_my_due_training()
returns int
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_v2 boolean;
  v_already boolean;
  v_done int := 0;
  v_rider uuid;
  v_before int;
  v_after int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if public.rider_state_enabled() then
    select id into v_rider from public.riders where player_id = v_uid;
    if v_rider is null then return 0; end if;
    select count(*) into v_before from public.training_plans tp where tp.rider_id = v_rider and tp.applied_at is null and public.training_plan_is_due(tp.season_id, tp.week_number, now());
    perform public.rider_state_catch_up_internal(v_rider, now());
    select count(*) into v_after from public.training_plans tp where tp.rider_id = v_rider and tp.applied_at is null and public.training_plan_is_due(tp.season_id, tp.week_number, now());
    return v_before - v_after;
  end if;
  for v_id, v_v2 in
    select tp.id, tp.plan_id is not null
    from public.training_plans tp join public.riders r on r.id = tp.rider_id
    where r.player_id = v_uid and tp.applied_at is null and public.training_plan_is_due(tp.season_id, tp.week_number, now())
    order by public.season_number_of(tp.season_id), tp.week_number
  loop
    if v_v2 then
      select a.already_processed into v_already from public.apply_development_plan_v2(v_id) a;
    else
      select a.already_processed into v_already from public.apply_training_plan_internal(v_id) a;
    end if;
    if not v_already then v_done := v_done + 1; end if;
  end loop;
  return v_done;
end;
$$;
revoke all on function public.process_my_due_training() from public, anon, authenticated;
grant execute on function public.process_my_due_training() to authenticated;

-- ---- 9. season start: the +50 Energy / -50 Fatigue offseason shortcut is skipped while the daily regeneration is ON ----
create or replace function public.apply_development_season_start(p_rider uuid)
returns void
language plpgsql
security definer set search_path = public
as $$
declare
  c_floor constant int := 20;
  v_age int; v_attrs jsonb; v_cond jsonb; v_dec jsonb; v_vit int; v_onset int; v_loss float8; v_attr text; v_f float8; v_d float8; v_g int;
begin
  select age, attributes, condition, decline_progress, vitality into v_age, v_attrs, v_cond, v_dec, v_vit from public.riders where id = p_rider for update;
  if v_age is null then return; end if;
  -- the +50 Energy / -50 Fatigue offseason shortcut only exists while the daily regeneration is off (otherwise it would count recovery twice)
  if not public.rider_state_enabled() then
    v_cond := jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(least(100, (v_cond ->> 'energy')::numeric + 50))),
                        '{fatigue}', to_jsonb(greatest(0, (v_cond ->> 'fatigue')::numeric - 50)));
  end if;
  v_onset := 29 + floor((v_vit - 1) / 25.0)::int;
  if v_age >= v_onset then
    v_loss := 0.8 + 0.4 * (v_age - v_onset);
    foreach v_attr in array array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'] loop
      v_f := case v_attr when 'sprint' then 1.4 when 'acceleration' then 1.4 when 'endurance' then 0.7 else 1 end;
      v_d := coalesce((v_dec ->> v_attr)::float8, 0) + v_loss * v_f;
      v_g := floor(v_d)::int;
      if v_g > 0 then
        v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(greatest(c_floor, (v_attrs ->> v_attr)::int - v_g)));
        v_d := v_d - v_g;
      end if;
      v_dec := jsonb_set(v_dec, array[v_attr], to_jsonb(v_d));
    end loop;
  end if;
  update public.riders set attributes = v_attrs, condition = v_cond, decline_progress = v_dec where id = p_rider;
end;
$$;
revoke all on function public.apply_development_season_start(uuid) from public, anon, authenticated;

-- ---- 10. transfer: the rider's state is brought up to date BEFORE it is copied; the coefficients, Vitality, aptitude profile and Fitness peak travel with him (nothing is reset) ----
create or replace function public.complete_rider_swap_internal(p_swap_id uuid, p_now timestamptz)
returns text
language plpgsql
security definer set search_path = public
as $$
declare
  v_swap public.rider_swaps;
  v_old public.riders;
  v_mk public.market_riders;
  v_plan uuid;
  v_new uuid;
  v_contract public.rider_contracts;
  v_old_contract public.rider_contracts;
  v_acq uuid;
begin
  select * into v_swap from public.rider_swaps where id = p_swap_id for update;
  if v_swap.id is null then
    raise exception 'swap_not_found';
  end if;
  if v_swap.status <> 'pending' then
    return 'already_' || v_swap.status;
  end if;
  if not public.rider_swap_enabled() then
    return 'disabled';
  end if;
  if v_swap.takeover_at > p_now then
    return 'not_due';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('rider-swap:' || v_swap.manager_id::text, 0));

  select * into v_old from public.riders where id = v_swap.old_rider_id for update;
  select * into v_mk from public.market_riders where id = v_swap.market_rider_id for update;

  if v_old.id is null or v_old.player_id is distinct from v_swap.manager_id then
    -- the manager no longer has that rider: nothing to swap; release the reservation
    update public.market_riders set status = 'available' where id = v_mk.id and status = 'reserved';
    update public.rider_swaps set status = 'cancelled', cancel_reason = 'old_rider_changed', closed_at = p_now where id = v_swap.id;
    return 'cancelled';
  end if;
  if v_mk.status <> 'reserved' then
    raise exception 'inconsistent_reservation';
  end if;

  -- (4) close the OLD rider first -------------------------------------------------
  -- Trainings of every finished week are applied now (idempotent per plan).
  if public.rider_state_enabled() then
    perform public.rider_state_catch_up_internal(v_old.id, p_now);   -- state is current before it is copied: nothing is reset, nothing stale travels
  else
  for v_plan in
      select tp.id from public.training_plans tp
       where tp.rider_id = v_old.id and tp.applied_at is null
         and public.training_plan_is_due(tp.season_id, tp.week_number, p_now)
       order by public.season_number_of(tp.season_id), tp.week_number
    loop
      perform public.apply_training_plan_internal(v_plan);
    end loop;
  end if;

  -- Races: a finished Tour the rider was registered for must have its result stored.
  -- (There is no race processing yet: such a swap WAITS instead of losing the result.)
  if exists (
    select 1 from public.tour_registrations r
      join public.tour_schedule s on s.tour_id = r.tour_id
     where r.rider_id = v_old.id
       and public.training_plan_is_due(r.season_id, s.week_number, p_now)
       and not exists (select 1 from public.race_results rr
                        where rr.rider_id = v_old.id and rr.season_id = r.season_id and rr.tour_id = r.tour_id)
  ) then
    update public.rider_swaps set blocked_reason = 'races_not_closed' where id = v_swap.id;
    return 'deferred';
  end if;

  -- Eligibility is decided for the league the manager has NOW (after any season change).
  select * into v_old from public.riders where id = v_swap.old_rider_id;   -- after training
  if not public.rider_league_eligible(public.manager_league_now(v_swap.manager_id), v_mk.attributes, 'acquire') then
    update public.market_riders set status = 'available' where id = v_mk.id;
    update public.rider_swaps set status = 'cancelled', cancel_reason = 'not_eligible', closed_at = p_now, blocked_reason = null where id = v_swap.id;
    return 'cancelled';
  end if;

  -- (5) the old rider leaves ----------------------------------------------------
  -- Plans / registrations for weeks that have not happened can no longer be honoured by
  -- him and must not apply to a later manager: plans are closed WITHOUT effect
  -- (applied_at set, gains stay NULL — nothing is deleted), future registrations are removed.
  update public.training_plans set applied_at = p_now where rider_id = v_old.id and applied_at is null;
  delete from public.tour_registrations r
   using public.tour_schedule s
   where r.rider_id = v_old.id and s.tour_id = r.tour_id
     and not public.training_plan_is_due(r.season_id, s.week_number, p_now);

  select * into v_old_contract from public.rider_contracts where rider_id = v_old.id and status = 'active';
  if v_old_contract.id is not null then
    update public.rider_contracts set status = 'ended' where id = v_old_contract.id;
    insert into public.rider_career_events (rider_id, manager_id, acquisition_id, contract_id, event_type, season_id, season_week, league, division_number, occurred_at)
    select v_old.id, v_old.player_id, v_old_contract.acquisition_id, v_old_contract.id, 'contract_ended',
           v_swap.takeover_season_id, v_swap.takeover_week, a.league, a.division_number, v_swap.takeover_at
      from public.rider_acquisitions a where a.id = v_old_contract.acquisition_id
    on conflict do nothing;
  end if;

  update public.riders set player_id = null, on_market = true where id = v_old.id;
  select * into v_old from public.riders where id = v_old.id;

  update public.market_riders
     set status = 'available', acquired_by_player_id = null, acquired_at = null,
         season_id = public.season_id_at(p_now), age = v_old.age, attributes = v_old.attributes, condition = v_old.condition,
         inferred_archetype = v_old.inferred_archetype, potential = v_old.potential, trainability = v_old.trainability,
         professionalism = v_old.professionalism, recovery = v_old.recovery,
         vitality = v_old.vitality, aptitude_profile = v_old.aptitude_profile,
         energy_efficiency = v_old.energy_efficiency, fatigue_resistance = v_old.fatigue_resistance, recovery_coef = v_old.recovery_coef, fitness_peak = v_old.fitness_peak
   where acquired_rider_id = v_old.id;
  if not found then
    insert into public.market_riders (season_id, tier, status, first_name, surname, country_name, country_iso2, age, attributes, condition,
                                      inferred_archetype, potential, trainability, professionalism, recovery, generator_version, source,
                                      generated_at, acquired_rider_id,
                                      vitality, aptitude_profile, energy_efficiency, fatigue_resistance, recovery_coef, fitness_peak)
    values (public.season_id_at(p_now), 'free', 'available', v_old.first_name, v_old.surname, v_old.country_name, v_old.country_iso2,
            v_old.age, v_old.attributes, v_old.condition, v_old.inferred_archetype, v_old.potential, v_old.trainability,
            v_old.professionalism, v_old.recovery, v_old.generator_version, 'released', p_now, v_old.id,
            v_old.vitality, v_old.aptitude_profile, v_old.energy_efficiency, v_old.fatigue_resistance, v_old.recovery_coef, v_old.fitness_peak);
  end if;

  -- (8) the new rider becomes active --------------------------------------------
  if v_mk.acquired_rider_id is null then
    insert into public.riders (player_id, is_ai, on_market, first_name, surname, country_name, country_iso2, age, attributes, condition,
                               condition_previous, inferred_archetype, potential, trainability, professionalism, recovery, generator_version,
                               vitality, aptitude_profile, energy_efficiency, fatigue_resistance, recovery_coef, fitness_peak)
    values (v_swap.manager_id, false, false, v_mk.first_name, v_mk.surname, v_mk.country_name, v_mk.country_iso2, v_mk.age, v_mk.attributes,
            v_mk.condition, v_mk.condition, v_mk.inferred_archetype, v_mk.potential, v_mk.trainability, v_mk.professionalism, v_mk.recovery,
            v_mk.generator_version,
            v_mk.vitality, v_mk.aptitude_profile, v_mk.energy_efficiency, v_mk.fatigue_resistance, v_mk.recovery_coef, v_mk.fitness_peak)
    returning id into v_new;
  else
    v_new := v_mk.acquired_rider_id;
    update public.riders set player_id = v_swap.manager_id, on_market = false
     where id = v_new and on_market and player_id is null;
    if not found then
      raise exception 'rider_not_on_market';
    end if;
  end if;
  -- (the riders trigger has just written the 'acquired' snapshot with the manager's league)

  update public.market_riders
     set status = 'acquired', acquired_by_player_id = v_swap.manager_id, acquired_at = p_now, acquired_rider_id = v_new
   where id = v_mk.id;

  -- (9) the contract counts from the takeover week (the closure instant), not the reservation
  select * into v_contract from public.start_rider_contract_internal(v_new, v_swap.manager_id, v_swap.takeover_at);

  update public.rider_swaps
     set status = 'completed', new_rider_id = v_new, new_contract_id = v_contract.id, closed_at = p_now, blocked_reason = null
   where id = v_swap.id;
  return 'completed';
end;
$$;

-- ---- 9. closure entry point (lazy, like season aging) -----------------------


-- ======== 20261117_04_training_plans_calendar ========
-- ============================================================================
-- Migration 20261117_04 — Training plans (seven plans, shared progress budget, sessions) + ONE game calendar. PREPARED, NOT RUN.
--
-- Run only after the owner approves, AFTER 20261117_01, _02 and _03 (it replaces functions of _01 and _03 by CREATE OR REPLACE; those files are not edited).
-- Idempotent. Deletes nothing: no plan, registration, rider or result is removed or rewritten.
-- New training behaviour stays behind the EXISTING switches (development_model_settings, rider_state_settings: both default OFF). The calendar change
-- (Tour weeks 2/4/6/8/10) is NOT done by running this migration: it is ONE deliberate step, public.activate_game_calendar_v2(), after the web version
-- that knows both calendars is deployed. The web reads the active version from the database (public.game_calendar_info()), so the web and the
-- database can never show different Tour dates.
--
--  1. The season start becomes ONE setting (public.game_calendar_settings), read by every calendar function (no date inside the calculations any more).
--  2. ONE calendar for every season: odd weeks = training weeks, even weeks = race weeks; Tours in weeks 2/4/6/8/10; stages per league 3/4/4/4/5.
--     Existing test data (seasons 1-2) is NOT modified; a read-only report lists what the new calendar touches (see calendar_v2_conflicts()).
--  3. Plan window: a plan for training week W is chosen / changed from Monday 18:00 UTC of week W-1 until Monday 18:00 UTC of week W.
--  4. Progress of a training week: ONE shared budget spread 58 / 18 / 14 / 10 % (main / supplementary / other performance / other technique).
--  5. Sessions: Full = Tue, Thu, Sat; Basic = Tue, Fri; 12:00 UTC; equal parts of the weekly load (Full 30 E / 22 F, Basic 18 E / 13.2 F), individual
--     coefficients at every session, applied by the existing chronological Rider State loop (regeneration continuous, every item applied once).
--  6. A very long offline period never skips items: one pass is limited, the state is saved at the cursor and the next call continues.
-- Mirrors apps/web/src/lib/{calendar,training/development,training/state}/*.ts; supabase/tests/training_plans_calendar.test.sh compares both.
-- ============================================================================

-- ---- 1. the season start: ONE setting ----------------------------------------------------------------------
create table if not exists public.game_calendar_settings (
  id               boolean primary key default true check (id),
  season_one_start date not null check (extract(isodow from season_one_start) = 1),   -- a Monday
  changed_at       timestamptz not null default now()
);
insert into public.game_calendar_settings (id, season_one_start) values (true, date '2026-08-17') on conflict (id) do nothing;
alter table public.game_calendar_settings enable row level security;
revoke all on public.game_calendar_settings from public, anon, authenticated;

-- To move the start: update public.game_calendar_settings set season_one_start = date 'YYYY-MM-DD', changed_at = now();   (and SEASON_ONE_START in
-- apps/web/src/lib/calendar/season.ts; a test compares the two). Nothing else has to change.
create or replace function public.game_season_one_start()
returns date language sql stable security definer set search_path = public as $$
  select coalesce((select season_one_start from public.game_calendar_settings where id), date '2026-08-17');
$$;
revoke all on function public.game_season_one_start() from public, anon;
grant execute on function public.game_season_one_start() to authenticated;

-- the calendar functions of the earlier migrations, now reading the setting (they were IMMUTABLE with the date inside)
create or replace function public.season_id_at(p_at timestamptz)
returns text language sql stable as $$
  select 'season-' || (greatest(0, floor(((p_at at time zone 'utc')::date - public.game_season_one_start())::numeric / 70)) + 1)::int;
$$;
create or replace function public.season_week_at(p_at timestamptz)
returns int language sql stable as $$
  select (mod(greatest(0, (p_at at time zone 'utc')::date - public.game_season_one_start()), 70) / 7) + 1;
$$;
create or replace function public.game_week_index(p_at timestamptz)
returns int language sql stable as $$
  select (greatest(0, (p_at at time zone 'utc')::date - public.game_season_one_start()) / 7)::int;
$$;
create or replace function public.contract_expiry_at(p_start timestamptz, p_weeks int default 10)
returns timestamptz language sql stable as $$
  select ((public.game_season_one_start() + (public.game_week_index(p_start) + p_weeks) * 7)::timestamp at time zone 'utc');
$$;
create or replace function public.training_plannable_week(p_at timestamptz)
returns int language sql stable as $$
  select case when public.season_week_at(p_at) >= 10 then null else public.season_week_at(p_at) + 1 end;
$$;
create or replace function public.training_plan_is_due(p_season_id text, p_week int, p_at timestamptz)
returns boolean language sql stable as $$
  select coalesce(public.season_number_of(p_season_id), 0) >= 1
     and p_week between 1 and 10
     and (
       public.season_number_of(p_season_id) < public.season_number_of(public.season_id_at(p_at))
       or (public.season_number_of(p_season_id) = public.season_number_of(public.season_id_at(p_at))
           and p_week < public.season_week_at(p_at))
     );
$$;

-- season change (the 20261117_01 version, with the season start taken from the setting)
create or replace function public.process_season_aging()
returns void
language plpgsql
security definer set search_path = public
as $$
declare
  v_anchor            date := public.game_season_one_start(); -- the ONE configurable season start
  v_season_length_days int  := 70;                -- SEASON_LENGTH_DAYS
  v_days_since_start  int;
  v_current_season    int;
  v_last_processed    int;
  v_season_number     int;
  v_season_id         text;
  v_season_start      date;
  v_next_season_start date;
  v_claimed_id        text;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;

  v_days_since_start := greatest(0, current_date - v_anchor);
  v_current_season := floor(v_days_since_start::numeric / v_season_length_days) + 1;

  select coalesce(max(season_number), 0) into v_last_processed from public.season_transition_processing;

  for v_season_number in (v_last_processed + 1)..(v_current_season - 1) loop
    v_season_id := 'season-' || v_season_number;
    v_season_start := v_anchor + (v_season_number - 1) * v_season_length_days;
    v_next_season_start := v_season_start + v_season_length_days;

    insert into public.season_transition_processing (season_id, season_number)
    values (v_season_id, v_season_number)
    on conflict (season_id) do nothing
    returning season_id into v_claimed_id;

    if v_claimed_id is not null then
      update public.riders set age = age + 1 where created_at < v_next_season_start;

      -- Development model V2 (only while the switch is ON): offseason recovery + Vitality decline for the riders just aged.
      if public.development_model_enabled() then
        perform public.apply_development_season_start(r.id) from public.riders r where r.created_at < v_next_season_start;
      end if;

      update public.market_riders set age = age + 1
      where generated_at < v_next_season_start and status = 'available' and acquired_rider_id is null;

      -- Returned riders: copy the aged identity, keep them in the current season's pool.
      update public.market_riders m
         set age = r.age, season_id = 'season-' || v_current_season
        from public.riders r
       where m.acquired_rider_id = r.id and m.status = 'available' and r.on_market;
    end if;
  end loop;
end;
$$;

revoke all on function public.process_season_aging() from public;
grant execute on function public.process_season_aging() to authenticated;

-- ---- 2. ONE calendar: week kinds, Tours, stages per league -------------------------------------------------
create or replace function public.game_week_kind(p_week int)
returns text language sql immutable as $$ select case when p_week % 2 = 1 then 'training' else 'race' end; $$;
grant execute on function public.game_week_kind(int) to authenticated;

-- Tour weeks: 2 Highlands, 4 Danube, 6 Coastal, 8 Northern Crown, 10 Silver Horizon (mirror of TOUR_SCHEDULE_V2 in data/tourSchedule.ts; same for every
-- season). Running this migration does NOT move any Tour: public.tour_schedule keeps its present rows until public.activate_game_calendar_v2() is run.
alter table public.game_calendar_settings add column if not exists calendar_v2_active boolean not null default false;

create or replace function public.game_calendar_v2_active()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select calendar_v2_active from public.game_calendar_settings where id), false);
$$;
revoke all on function public.game_calendar_v2_active() from public;
grant execute on function public.game_calendar_v2_active() to anon, authenticated;

-- What the web needs to show exactly what the database does: the active calendar version, the season start and the Tour weeks (read-only, no secrets).
create or replace function public.game_calendar_info()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'v2_active', public.game_calendar_v2_active(),
    'season_one_start', public.game_season_one_start(),
    'tours', coalesce((select jsonb_object_agg(tour_id, week_number) from public.tour_schedule), '{}'::jsonb));
$$;
revoke all on function public.game_calendar_info() from public;
grant execute on function public.game_calendar_info() to anon, authenticated;

-- THE ONE ACTIVATION STEP (database owner only, not granted to clients). Moves the Tours to weeks 2/4/6/8/10 and sets the flag in one transaction.
-- Refuses while calendar_v2_conflicts() lists anything, unless the owner explicitly acknowledges it (p_acknowledge_conflicts = true).
-- No registration, plan or result is changed or deleted; only the Tour weeks (and therefore the week a registration refers to) move. Idempotent.
create or replace function public.activate_game_calendar_v2(p_acknowledge_conflicts boolean default false)
returns text language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if public.game_calendar_v2_active() then return 'already_active'; end if;
  select count(*) into n from public.calendar_v2_conflicts();
  if n > 0 and not p_acknowledge_conflicts then
    raise exception 'calendar_v2_conflicts: % rows - review: select * from public.calendar_v2_conflicts(); then call activate_game_calendar_v2(true)', n;
  end if;
  insert into public.tour_schedule (tour_id, week_number) values
    ('highlands-tour', 2), ('danube-tour', 4), ('coastal-tour', 6), ('northern-crown-tour', 8), ('silver-horizon-tour', 10)
  on conflict (tour_id) do update set week_number = excluded.week_number;
  update public.game_calendar_settings set calendar_v2_active = true, changed_at = now() where id;
  return 'activated';
end;
$$;
revoke all on function public.activate_game_calendar_v2(boolean) from public, anon, authenticated;

-- A contract's expiry used the season start as a literal date (IMMUTABLE); now it reads the ONE setting like every other calendar function.
create or replace function public.contract_expiry_at(p_start timestamptz, p_weeks int default 10)
returns timestamptz language sql stable security definer set search_path = public as $$
  select ((public.game_season_one_start() + (public.game_week_index(p_start) + p_weeks) * 7)::timestamp at time zone 'utc');
$$;

-- stage days of a race week per league (0 = Monday .. 6 = Sunday); their number is the number of stages (mirror of LEAGUE_RACE_DAYS in lib/leagues.ts)
create or replace function public.league_race_days(p_league text)
returns int[] language sql immutable as $$
  select case p_league when 'rookie' then array[0,2,4] when 'amateur' then array[0,1,3,4] when 'continental' then array[0,1,3,4]
                       when 'pro' then array[0,1,3,4] when 'elite' then array[0,1,2,3,4] end;
$$;
grant execute on function public.league_race_days(text) to authenticated;

-- READ-ONLY report of what the new calendar touches in existing (test) data. Works before and after this migration. Not granted to clients:
-- run it as the database owner (select * from public.calendar_v2_conflicts();). Nothing is changed by it, and nothing is deleted automatically.
create or replace function public.calendar_v2_conflicts()
returns table (kind text, rider_id uuid, season_id text, week_number int, detail text)
language sql stable security definer set search_path = public as $$
  with old_t(tour_id, w) as (values ('highlands-tour', 2), ('danube-tour', 5), ('coastal-tour', 5), ('northern-crown-tour', 7), ('silver-horizon-tour', 9)),
       new_t(tour_id, w) as (values ('highlands-tour', 2), ('danube-tour', 4), ('coastal-tour', 6), ('northern-crown-tour', 8), ('silver-horizon-tour', 10))
  select 'registration_moves_to_another_week', r.rider_id, r.season_id, n.w, r.tour_id || ': week ' || o.w || ' -> week ' || n.w
    from public.tour_registrations r join old_t o on o.tour_id = r.tour_id join new_t n on n.tour_id = r.tour_id where o.w <> n.w
  union all
  select 'unprocessed_plan_in_a_race_week', tp.rider_id, tp.season_id, tp.week_number, 'week ' || tp.week_number || ' is a race week; the plan is kept but a V2 plan cannot be created there'
    from public.training_plans tp where tp.applied_at is null and tp.week_number % 2 = 0
  union all
  select 'plan_collides_with_new_tour_week', tp.rider_id, tp.season_id, tp.week_number, r.tour_id || ' now runs in the week of this plan'
    from public.training_plans tp join public.tour_registrations r on r.rider_id = tp.rider_id and r.season_id = tp.season_id
    join new_t n on n.tour_id = r.tour_id and n.w = tp.week_number;
$$;
revoke all on function public.calendar_v2_conflicts() from public, anon, authenticated;

do $$ declare n int; begin
  select count(*) into n from public.calendar_v2_conflicts();
  if n > 0 then raise notice 'calendar_v2_conflicts(): % rows - nothing was changed or deleted; review them with: select * from public.calendar_v2_conflicts();', n; end if;
end $$;

-- ---- 3. plan window: Monday 18:00 UTC ------------------------------------------------------------------------
-- The training week a plan saved at p_at is for: the week that contains (p_at - 18 h + 7 days). No row = that week is a race week (nothing to plan).
create or replace function public.training_target_week(p_at timestamptz)
returns table (season_id text, week_number int) language sql stable as $$
  select public.season_id_at(x.t), public.season_week_at(x.t)
    from (select p_at - interval '18 hours' + interval '168 hours' as t) x
   where public.game_week_kind(public.season_week_at(x.t)) = 'training';
$$;
grant execute on function public.training_target_week(timestamptz) to authenticated;

-- sessions of a V2 plan (0 = Monday): Full Tue/Thu/Sat, Basic Tue/Fri, at 12:00 UTC (mirror of STATE_CONFIG.training.sessionDays)
create or replace function public.rst_session_days(p_mode text)
returns int[] language sql immutable as $$ select case p_mode when 'full' then array[1,3,5] else array[1,4] end; $$;

-- average readiness measured just before the sessions of the week (efficiency of the week's progress) and the number of sessions done
alter table public.training_plans add column if not exists readiness_sum float8 not null default 0;
alter table public.training_plans add column if not exists readiness_n   int    not null default 0;

-- saving a plan: the open window only; the plan can be changed until the deadline, never after it, never once processed
create or replace function public.save_my_development_plan(p_plan_id int, p_mode text)
returns public.training_plans
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rider uuid;
  v_now timestamptz := clock_timestamp();
  v_season text;
  v_week int;
  v_row public.training_plans;
  v_lead text[] := array['climbing','sprint','timeTrial','hills','flat','endurance','endurance'];
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.development_model_enabled() then raise exception 'model_disabled'; end if;
  if not public.game_calendar_v2_active() then raise exception 'calendar_not_active'; end if;
  select id into v_rider from public.riders where player_id = v_uid;
  if v_rider is null then raise exception 'no_rider'; end if;
  if p_plan_id is null or p_plan_id not between 0 and 6 or p_mode is null or p_mode not in ('basic', 'full') then
    raise exception 'invalid_focus';
  end if;

  select t.season_id, t.week_number into v_season, v_week from public.training_target_week(v_now) t;
  if v_week is null then raise exception 'no_plannable_week'; end if;

  perform pg_advisory_xact_lock(hashtextextended('training-tour:' || v_rider::text, 0));
  if exists (
    select 1 from public.tour_registrations r join public.tour_schedule s on s.tour_id = r.tour_id
    where r.rider_id = v_rider and r.season_id = v_season and s.week_number = v_week
  ) then raise exception 'tour_conflict'; end if;

  -- week_type/focus/intensity keep their V1 constraints (placeholders describing the plan); plan_id + mode are the real input.
  insert into public.training_plans (rider_id, season_id, week_number, week_type, focus, intensity, plan_id, mode)
  values (v_rider, v_season, v_week, 'performance', v_lead[p_plan_id + 1], case p_mode when 'full' then 'hard' else 'normal' end, p_plan_id, p_mode)
  on conflict (rider_id, season_id, week_number) do update
    set week_type = 'performance', focus = excluded.focus, intensity = excluded.intensity, plan_id = excluded.plan_id, mode = excluded.mode, updated_at = now()
    where public.training_plans.applied_at is null
  returning * into v_row;
  if v_row.id is null then raise exception 'already_processed'; end if;
  return v_row;
end;
$$;
revoke all on function public.save_my_development_plan(int, text) from public, anon, authenticated;
grant execute on function public.save_my_development_plan(int, text) to authenticated;

-- ---- 4. weekly progress: ONE shared budget (58 / 18 / 14 / 10 %) -----------------------------------------------
create or replace function public.apply_development_plan_v2(p_plan_id uuid)
returns table(primary_gain int, secondary_gain int, already_processed boolean)
language plpgsql
security definer set search_path = public
as $$
declare
  -- ---- constants: mirror DEV_CONFIG (development/config.ts); the weekly progress is ONE shared budget (58/18/14/10 %) ----
  c_threshold constant float8 := 12;      c_max constant float8 := 200;
  c_budget constant float8 := 93.72;
  c_sh_main constant float8 := 0.58;      c_sh_supp constant float8 := 0.18;   c_sh_op constant float8 := 0.14;   c_sh_ot constant float8 := 0.10;
  c_ratio_main constant float8[] := array[1.15, 0.95, 0.75]; c_ratio_supp constant float8[] := array[0.85, 0.45];
  c_tech_all constant text[] := array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface'];
  c_tech_weekly_max constant int := 4;
  c_w_tr constant float8 := 0.30;         c_w_pr constant float8 := 0.15;      c_gmin constant float8 := 0.6; c_gmax constant float8 := 1.5;
  c_cap_base constant float8 := 80;       c_cap_slope constant float8 := 1.25; c_cap_exp constant float8 := 2;
  c_soft_off constant float8 := 10;       c_soft_w constant float8 := 7;
  c_room_tech_span constant float8 := 60; c_room_tech_min constant float8 := 0.1;
  c_rec_day_e constant float8 := 5;       c_rec_day_f constant float8 := 4;    c_rec_base constant float8 := 0.75; c_rec_slope constant float8 := 0.5;

  v_applied timestamptz; v_rider uuid; v_season text; v_week int; v_plan int; v_mode text;
  v_owner uuid; v_age int; v_attrs jsonb; v_cond jsonb; v_shape text; v_apt jsonb; v_aptv float8; v_techcap float8;
  c_apt_phys constant float8 := 30; c_tech_cap_base constant float8 := 160; c_tech_cap_spread constant float8 := 40;
  v_po float8; v_tr float8; v_pr float8; v_rec float8;
  v_league text; v_is_admin boolean; v_league_cap int; v_team_cap int; v_cap int; v_tl int; v_rl int; v_tcl int; v_etl int; v_erl int;
  v_fac_train float8; v_fac_rec float8;
  v_g float8; v_al float8; v_alt float8; v_cap0 float8; v_a float8; v_e float8; v_f float8; v_read float8; v_eff float8;
  v_phys text[]; v_tech text[]; v_attr text; v_i int; v_coef float8; v_gap int; v_cur float8; v_room float8; v_raw float8;
  v_prog float8; v_total float8; v_gain int; v_new float8; v_first_gain int := 0; v_tech_gain int := 0;
  v_cost float8; v_fat float8; v_days float8; v_rm float8; v_ne numeric; v_nf numeric;
  v_share float8; v_rsum float8; v_rn int; v_rs float8;
begin
  select applied_at, rider_id, season_id, week_number, plan_id, mode
    into v_applied, v_rider, v_season, v_week, v_plan, v_mode
  from public.training_plans where id = p_plan_id for update;
  if v_rider is null then raise exception 'plan_not_found'; end if;
  if v_plan is null or v_mode is null then raise exception 'not_a_v2_plan'; end if;

  select player_id, age, attributes, condition, inferred_archetype, potential, trainability, professionalism, recovery, aptitude_profile
    into v_owner, v_age, v_attrs, v_cond, v_shape, v_po, v_tr, v_pr, v_rec, v_apt
  from public.riders where id = v_rider for update;
  if v_owner is null then raise exception 'no_owner'; end if;
  if v_applied is not null then return query select 0, 0, true; return; end if;
  if not public.training_plan_is_due(v_season, v_week, now()) then raise exception 'not_due'; end if;

  -- Training Center / Recovery Center multipliers of the existing facility system (same maths as V1)
  select coalesce(training_level, 1), coalesce(recovery_level, 1), coalesce(team_center_level, 1) into v_tl, v_rl, v_tcl
    from public.player_facilities where player_id = v_owner;
  v_tl := coalesce(v_tl, 1); v_rl := coalesce(v_rl, 1); v_tcl := coalesce(v_tcl, 1);
  select exists(select 1 from public.admin_users a where a.user_id = v_owner) into v_is_admin;
  select league into v_league from public.profiles where id = v_owner;
  v_league_cap := case coalesce(v_league, 'rookie') when 'rookie' then 1 when 'amateur' then 2 when 'continental' then 3 when 'pro' then 4 when 'elite' then 5 else 1 end;
  if v_is_admin then v_league_cap := 5; end if;
  v_team_cap := least(5, v_tcl + 1); v_cap := least(v_league_cap, v_team_cap);
  v_etl := least(v_tl, v_cap); v_erl := least(v_rl, v_cap);
  v_fac_train := 1 + case
    when v_age <= 23 then case when v_etl >= 2 then 0.15 else 0 end
    when v_age <= 27 then case when v_etl >= 3 then 0.10 else 0 end
    when v_age <= 31 then case when v_etl >= 4 then 0.05 else 0 end
    else case when v_etl >= 5 then 0.03 else 0 end end;
  v_fac_rec := case v_erl when 1 then 1.00 when 2 then 1.05 when 3 then 1.10 when 4 then 1.15 when 5 then 1.20 else 1.00 end;

  v_e := (v_cond ->> 'energy')::float8; v_f := (v_cond ->> 'fatigue')::float8;
  -- readiness: the average measured just before the week's training sessions (Rider State loop); without sessions the current Energy / Fatigue
  select readiness_sum, readiness_n into v_rs, v_rn from public.training_plans where id = p_plan_id;
  v_read := case when v_rn > 0 then v_rs / v_rn else (v_e + (100 - v_f)) / 2 end;
  v_eff := public.dev_efficiency(v_read::numeric, true)::float8;
  v_a := case v_mode when 'full' then 1.0 else 0.75 end;
  v_g := greatest(c_gmin, least(c_gmax, 1 + c_w_tr * (v_tr - 50) / 50 + c_w_pr * (v_pr - 50) / 50));
  v_al := case when v_age <= 19 then 1.30 when v_age <= 22 then 1.20 when v_age <= 25 then 1.10 when v_age <= 28 then 1.00 when v_age <= 31 then 0.80 when v_age <= 34 then 0.55 else 0.30 end;
  v_alt := (1 + v_al) / 2;
  v_cap0 := c_cap_base + c_cap_slope * 100 * power(v_po / 100, c_cap_exp);
  v_phys := public.dev_plan_phys(v_plan); v_tech := public.dev_plan_tech(v_plan);

  -- 7 performance attributes
  foreach v_attr in array array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'] loop
    v_i := array_position(v_phys, v_attr);
    select sum(x) into v_rsum from unnest(c_ratio_main) x;
    v_share := case when v_i is null then c_sh_op / 4 else c_sh_main * c_ratio_main[v_i] / v_rsum end;
    v_gap := public.dev_attribute_gap(v_shape, v_attr);
    v_cur := (v_attrs ->> v_attr)::float8;
    v_aptv := coalesce((v_apt ->> v_attr)::float8, 0);
    v_room := case when v_cur >= c_max then 0 else 1 / (1 + exp((v_cur - (v_cap0 - v_gap + c_apt_phys * v_aptv - c_soft_off)) / c_soft_w)) end;
    v_raw := c_budget * v_a * v_share * v_eff * v_g * v_al * v_room * v_fac_train;
    insert into public.rider_training_progress (rider_id, attribute, progress) values (v_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.rider_training_progress where rider_id = v_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int);
    v_new := v_cur + v_gain;
    update public.rider_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end, updated_at = now()
      where rider_id = v_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
    v_first_gain := v_first_gain + v_gain;
  end loop;

  -- the 6 technique attributes: the plan's 2 supplementary ones get 18 %, the other 4 share 10 % (weekly cap +4 each)
  foreach v_attr in array c_tech_all loop
    v_i := array_position(v_tech, v_attr);
    select sum(x) into v_rsum from unnest(c_ratio_supp) x;
    v_share := case when v_i is null then c_sh_ot / 4 else c_sh_supp * c_ratio_supp[v_i] / v_rsum end;
    v_cur := (v_attrs ->> v_attr)::float8;
    v_room := greatest(c_room_tech_min, least(1, (c_max - v_cur) / c_room_tech_span));
    if v_apt ? v_attr then
      v_techcap := c_tech_cap_base + c_tech_cap_spread * (v_apt ->> v_attr)::float8;
      v_room := case when v_cur >= c_max then 0 else v_room / (1 + exp((v_cur - (v_techcap - c_soft_off)) / c_soft_w)) end;
    end if;
    v_raw := c_budget * v_a * v_share * v_eff * v_g * v_alt * v_room;
    insert into public.rider_training_progress (rider_id, attribute, progress) values (v_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.rider_training_progress where rider_id = v_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int, c_tech_weekly_max);
    v_new := v_cur + v_gain;
    update public.rider_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end, updated_at = now()
      where rider_id = v_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
    v_tech_gain := v_tech_gain + v_gain;
  end loop;

  -- condition: full = -15 E / +18 F / 4 recovery days, basic = -10 / +10 / 5 days; recovery day +5 E / -4 F x recovery multiplier
  v_cost := case v_mode when 'full' then 15 else 10 end; v_fat := case v_mode when 'full' then 18 else 10 end; v_days := case v_mode when 'full' then 4 else 5 end;
  v_rm := (c_rec_base + c_rec_slope * v_rec / 100) * v_fac_rec;
  v_ne := least(100, greatest(0, round((v_e - v_cost + v_days * c_rec_day_e * v_rm)::numeric)));
  v_nf := least(100, greatest(0, round((v_f + v_fat - v_days * c_rec_day_f * v_rm)::numeric)));
  update public.riders set attributes = v_attrs,
    condition = jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(v_ne)), '{fatigue}', to_jsonb(v_nf)), condition_previous = v_cond
   where id = v_rider;
  update public.training_plans set applied_at = now(), primary_attr = v_phys[1], primary_gain = v_first_gain, secondary_attr = v_tech[1], secondary_gain = v_tech_gain
   where id = p_plan_id;
  return query select v_first_gain, v_tech_gain, false;
end;
$$;

revoke all on function public.apply_development_plan_v2(uuid) from public, anon, authenticated;

-- ---- 5. sessions + configurable calendar + no skipped items in the Rider State loop --------------------------------
-- A stage reported AFTER its own game week was already evaluated is DEFERRED (deferred_at is set): it is never applied to Energy/Fatigue, never counted in any
-- week and never moved into another week. Its proper processing is decided together with the Race Engine (see rider_deferred_stage_loads()).
alter table public.rider_load_events add column if not exists deferred_at timestamptz;

create or replace function public.rider_state_catch_up_internal(p_rider uuid, p_now timestamptz)
returns void
language plpgsql
security definer set search_path = public
as $$
declare
  -- ---- configuration (mirrors lib/training/state/config.ts STATE_CONFIG; tunable working values) ----
  c_regen_e_base constant float8 := 9;     c_regen_e_slope constant float8 := 0.04;
  c_regen_f_base constant float8 := 6;     c_regen_f_slope constant float8 := 0.04;
  c_train_e constant float8 := 30;         c_train_f constant float8 := 22;
  c_sat constant float8 := 1.0;            c_ov_f_from constant float8 := 60;  c_ov_f_span constant float8 := 40;  c_ov_e_below constant float8 := 25;  c_ov_cut constant float8 := 0.6;
  c_g_base constant float8 := 0.30;        c_g_max constant float8 := 4;
  c_age_mid constant float8 := 24;         c_age_w constant float8 := 2.5;     c_age_floor constant float8 := 0.35;  c_age_span constant float8 := 1.15;
  c_vit_base constant float8 := 0.85;      c_vit_slope constant float8 := 0.30;
  c_tr_w constant float8 := 0.30;          c_pr_w constant float8 := 0.15;     c_g_min constant float8 := 0.6;       c_g_hi constant float8 := 1.5;
  c_rebuild constant float8 := 0.12;       c_rebuild_age constant float8 := 0.15;  c_rebuild_ret_min constant float8 := 0.3;
  c_inact_below constant float8 := 0.30;   c_inact_loss constant float8 := 0.6;
  c_age_loss constant float8 := 0.05;      c_age_relief constant float8 := 0.5;  c_over_loss constant float8 := 0.5;
  c_onset_base constant int := 29;         c_onset_step constant float8 := 25;
  c_w_fit constant float8 := 0.35;         c_w_en constant float8 := 0.20;     c_w_fat constant float8 := 0.20;      c_w_prep constant float8 := 0.25;
  c_prep_neutral constant float8 := 0.45;  c_gamma constant float8 := 1.2;     c_smooth constant float8 := 0.5;
  c_max_items constant int := 4000;
  c_sess_hour constant int := 12;          -- training sessions at 12:00 UTC (STATE_CONFIG.training.sessionHourUtc); days: rst_session_days()
  r public.riders;
  pl public.training_plans;
  v_cond jsonb;
  v_cursor timestamptz; v_t timestamptz; v_boundary timestamptz; v_ev_at timestamptz; v_ev_time timestamptz; v_ev_id bigint; v_ev_e float8; v_ev_f float8;
  v_week bigint; v_take_boundary boolean; v_secs float8; v_i int;
  e float8; f float8; k float8; peak float8; form float8;
  v_units float8; v_race float8; v_s float8; v_raw float8; v_o float8; v_l float8; v_prep float8; v_target float8;
  v_onset int; v_growth float8; v_ret float8; v_regain float8; v_inact float8; v_ageloss float8; v_over float8; v_ws date;
  s1 float8; s2 float8; v_season text; v_wk int;
  v_anchor timestamptz; v_sess_floor timestamptz; v_sess_t timestamptz; v_sess_time timestamptz; v_complete boolean := false;
  v_take_event boolean; v_take_session boolean; v_days int[]; v_n_sess int := 0; v_unit float8;
begin
  if not public.rider_state_enabled() then return; end if;
  select * into r from public.riders where id = p_rider for update;
  if r.id is null then return; end if;
  if p_now <= r.state_at then return; end if;                 -- nothing new has elapsed: reading the profile again credits nothing
  v_cursor := r.state_at;
  v_sess_floor := r.state_at;                                     -- a session at or before the processed-up-to instant counts as done
  v_anchor := (public.game_season_one_start())::timestamp at time zone 'utc';   -- the ONE configurable season start (a Monday, 00:00 UTC)

  -- stages of a week that was already evaluated before this pass (their week is behind the open week): marked for later processing, nothing else happens to them
  update public.rider_load_events ev set deferred_at = p_now
   where ev.rider_id = p_rider and ev.applied_at is null and ev.deferred_at is null
     and ev.at < v_anchor + floor(extract(epoch from (v_cursor - v_anchor)) / 604800)::bigint * interval '168 hours';

  v_cond := r.condition;
  e := (v_cond ->> 'energy')::float8; f := (v_cond ->> 'fatigue')::float8; k := (v_cond ->> 'fitness')::float8; form := (v_cond ->> 'form')::float8;
  peak := r.fitness_peak;

  -- plans of weeks that ended on or before state_at and were never applied: attributes only (that time is already behind us);
  -- Energy / Fatigue are restored after the call, no load is added (nothing is credited or charged retroactively).
  for pl in
    select tp.* from public.training_plans tp
     where tp.rider_id = p_rider and tp.applied_at is null
       and public.training_plan_is_due(tp.season_id, tp.week_number, p_now)
       and v_anchor + (((public.season_number_of(tp.season_id) - 1) * 10 + tp.week_number) * 7) * interval '24 hours' <= r.state_at
     order by public.season_number_of(tp.season_id), tp.week_number
  loop
    update public.riders set condition = jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(e)), '{fatigue}', to_jsonb(f)) where id = p_rider;
    if pl.plan_id is not null then perform public.apply_development_plan_v2(pl.id); else perform public.apply_training_plan_internal(pl.id); end if;
    select condition into v_cond from public.riders where id = p_rider;
  end loop;

  for v_i in 1..c_max_items loop
    v_week := floor(extract(epoch from (v_cursor - v_anchor)) / 604800)::bigint;       -- the game week the cursor is in
    v_boundary := v_anchor + (v_week + 1) * interval '168 hours';                          -- its end
    v_season := 'season-' || (v_week / 10 + 1);
    v_wk := (mod(v_week, 10) + 1)::int;
    select * into pl from public.training_plans tp where tp.rider_id = p_rider and tp.season_id = v_season and tp.week_number = v_wk;
    select ev.id, ev.at, ev.energy_base, ev.fatigue_base into v_ev_id, v_ev_at, v_ev_e, v_ev_f
      from public.rider_load_events ev where ev.rider_id = p_rider and ev.applied_at is null and ev.deferred_at is null and ev.at <= p_now order by ev.at, ev.id limit 1;
    v_ev_time := case when v_ev_id is null then null else greatest(v_ev_at, v_cursor) end;   -- a load reported late is applied at the cursor
    -- the next training session of a V2 plan of this week (legacy V1 plans have none: their load is applied at the week end)
    v_sess_time := null; v_n_sess := 0;
    if pl.id is not null and pl.plan_id is not null then
      v_days := public.rst_session_days(pl.mode); v_n_sess := cardinality(v_days);
      select min(s.t) into v_sess_t from (
        select v_anchor + v_week * interval '168 hours' + d * interval '24 hours' + c_sess_hour * interval '1 hour' as t from unnest(v_days) d) s
       where s.t > v_sess_floor and s.t <= p_now;
      v_sess_time := case when v_sess_t is null then null else greatest(v_sess_t, v_cursor) end;
    end if;
    -- order at equal times: week end, then load event, then session
    v_take_boundary := v_boundary <= p_now and (v_ev_time is null or v_boundary <= v_ev_time) and (v_sess_time is null or v_boundary <= v_sess_time);
    v_take_event := not v_take_boundary and v_ev_id is not null and (v_sess_time is null or v_ev_time <= v_sess_time);
    v_take_session := not v_take_boundary and not v_take_event and v_sess_time is not null;
    if not (v_take_boundary or v_take_event or v_take_session) then v_complete := true; exit; end if;
    v_t := case when v_take_boundary then v_boundary when v_take_event then v_ev_time else v_sess_time end;

    -- regeneration for exactly the elapsed time up to the next item
    v_secs := extract(epoch from (v_t - v_cursor))::float8;
    e := least(100, e + (c_regen_e_base + c_regen_e_slope * r.recovery) * r.recovery_coef * (v_secs / 86400.0));
    f := greatest(0, f - (c_regen_f_base + c_regen_f_slope * r.recovery) * r.recovery_coef * (v_secs / 86400.0));
    v_cursor := v_t;

    if v_take_boundary then
      -- the game week ends: the plan's load, then Fitness and Form
      v_units := 0;
      if pl.id is not null then
        v_units := case when pl.plan_id is not null then (case pl.mode when 'full' then 1.0 else 0.6 end) * pl.readiness_n / v_n_sess   -- V2: only the sessions really processed count
                        when pl.week_type = 'technical' then 0.4
                        else (case pl.intensity when 'hard' then 1.0 when 'normal' then 0.7 else 0.4 end) end;
        if pl.applied_at is null then
          -- attribute training with the state as it is right now (the plan row carries the average readiness measured before its sessions);
          -- the old weekly Energy/Fatigue delta of that function is thrown away
          update public.riders set condition = jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(e)), '{fatigue}', to_jsonb(f)) where id = p_rider;
          if pl.plan_id is not null then perform public.apply_development_plan_v2(pl.id); else perform public.apply_training_plan_internal(pl.id); end if;
          select condition into v_cond from public.riders where id = p_rider;
        end if;
        if pl.plan_id is null then          -- legacy V1 plan: the whole load once at the week end (V2 load was applied at the sessions)
          e := greatest(0, e - v_units * c_train_e * r.energy_efficiency);
          f := least(100, f + v_units * c_train_f * r.fatigue_resistance);
        end if;
      end if;

      v_ws := ((v_boundary - interval '168 hours') at time zone 'utc')::date;
      -- race units of the stages of THIS week that were applied (each stage exactly once, in its own race week; deferred stages are never counted)
      select coalesce(sum(ev.race_units), 0) into v_race from public.rider_load_events ev
       where ev.rider_id = p_rider and ev.applied_at is not null
         and ev.at >= v_boundary - interval '168 hours' and ev.at < v_boundary;
      v_l := v_units + v_race;
      v_raw := 1 - exp(-v_l / c_sat);
      v_o := greatest(least(greatest((f - c_ov_f_from) / c_ov_f_span, 0), 1), least(greatest((c_ov_e_below - e) / c_ov_e_below, 0), 1));
      v_s := v_raw * (1 - c_ov_cut * v_o);

      v_onset := c_onset_base + floor((r.vitality - 1) / c_onset_step)::int;
      v_growth := c_g_base * v_s * least(power((100 - k) / 20, 2), c_g_max)
                  * (c_age_floor + c_age_span / (1 + exp((r.age - c_age_mid) / c_age_w)))
                  * least(greatest(1 + c_tr_w * (r.trainability - 50) / 50 + c_pr_w * (r.professionalism - 50) / 50, c_g_min), c_g_hi)
                  * (c_vit_base + c_vit_slope * r.vitality / 100);
      v_ret := greatest(c_rebuild_ret_min, 1 / (1 + c_rebuild_age * greatest(0, r.age - v_onset)));
      v_regain := least(greatest(0, peak - k), c_rebuild * greatest(0, peak - k) * v_s * v_ret);
      v_inact := c_inact_loss * greatest(0, 1 - v_s / c_inact_below);
      v_ageloss := case when r.age >= v_onset then c_age_loss * (r.age - v_onset + 1) * (1 - c_age_relief * least(1, v_s)) else 0 end;
      v_over := c_over_loss * greatest(least(greatest((f - c_ov_f_from) / c_ov_f_span, 0), 1), least(greatest((c_ov_e_below - e) / c_ov_e_below, 0), 1));
      k := least(greatest(k + v_growth + v_regain - v_inact - v_ageloss - v_over, 0), 100);
      peak := greatest(peak, k);

      select stimulus into s1 from public.rider_weekly_state where rider_id = p_rider and week_start = v_ws - 7;
      select stimulus into s2 from public.rider_weekly_state where rider_id = p_rider and week_start = v_ws - 14;
      v_prep := 100 * (0.5 * v_s + 0.3 * coalesce(s1, c_prep_neutral) + 0.2 * coalesce(s2, c_prep_neutral));
      v_raw := c_w_fit * k + c_w_en * e + c_w_fat * (100 - f) + c_w_prep * v_prep;
      v_target := 100 * power(least(greatest(v_raw, 0), 100) / 100, c_gamma);
      form := least(greatest(form + c_smooth * (v_target - form), 0), 100);

      insert into public.rider_weekly_state (rider_id, week_start, training_units, race_units, stimulus, energy_end, fatigue_end, fitness_end, form_end)
      values (p_rider, v_ws, v_units, v_race, v_s, e, f, k, form)
      on conflict (rider_id, week_start) do update set training_units = excluded.training_units, race_units = excluded.race_units, stimulus = excluded.stimulus,
        energy_end = excluded.energy_end, fatigue_end = excluded.fatigue_end, fitness_end = excluded.fitness_end, form_end = excluded.form_end;
    elsif v_take_event then
      -- a stage / other load at its exact time, applied exactly once
      e := greatest(0, e - v_ev_e * r.energy_efficiency);
      f := least(100, f + v_ev_f * r.fatigue_resistance);
      update public.rider_load_events set applied_at = p_now where id = v_ev_id;
    else
      -- a training session of a V2 plan: readiness BEFORE it is recorded (efficiency of the week's progress), then its equal part of the weekly load,
      -- scaled by this rider's individual coefficients
      update public.training_plans set readiness_sum = readiness_sum + (e + (100 - f)) / 2, readiness_n = readiness_n + 1 where id = pl.id;
      v_unit := (case pl.mode when 'full' then 1.0 else 0.6 end) / v_n_sess;
      e := greatest(0, e - v_unit * c_train_e * r.energy_efficiency);
      f := least(100, f + v_unit * c_train_f * r.fatigue_resistance);
      v_sess_floor := v_t;
    end if;
  end loop;

  -- the rest of the time up to now. A very long offline period can exceed one pass (4000 items): then the state is saved at the cursor, nothing is
  -- skipped, and the next call continues from there.
  if v_complete then
    v_secs := extract(epoch from (p_now - v_cursor))::float8;
    e := least(100, e + (c_regen_e_base + c_regen_e_slope * r.recovery) * r.recovery_coef * (v_secs / 86400.0));
    f := greatest(0, f - (c_regen_f_base + c_regen_f_slope * r.recovery) * r.recovery_coef * (v_secs / 86400.0));
    v_cursor := p_now;
  end if;

  update public.riders
     set condition = jsonb_set(jsonb_set(jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(e)), '{fatigue}', to_jsonb(f)), '{fitness}', to_jsonb(k)), '{form}', to_jsonb(form)),
         fitness_peak = peak, state_at = v_cursor
   where id = p_rider;
end;
$$;

revoke all on function public.rider_state_catch_up_internal(uuid, timestamptz) from public, anon, authenticated;

-- ---- 7. the catch-up that is really FINISHED (one pass handles 4000 items; this repeats it until the rider is at p_now) -----------------------------
-- Returns true when the rider is fully caught up to p_now, false when p_max_passes passes were not enough (the state is still saved at the cursor,
-- nothing is skipped, a later call continues).
create or replace function public.rider_state_catch_up_complete(p_rider uuid, p_now timestamptz, p_max_passes int default 50)
returns boolean language plpgsql security definer set search_path = public as $$
declare v_at timestamptz; v_i int;
begin
  for v_i in 1..greatest(1, p_max_passes) loop
    perform public.rider_state_catch_up_internal(p_rider, p_now);
    select state_at into v_at from public.riders where id = p_rider;
    if v_at is null or v_at >= p_now then return true; end if;
  end loop;
  return false;
end;
$$;
revoke all on function public.rider_state_catch_up_complete(uuid, timestamptz, int) from public, anon, authenticated;

-- Race Engine interface: the state of EVERY entrant at the stage start. Status per requested rider:
--   ready   = the state is exactly at p_now (caught up now if needed);
--   behind  = could not be finished within p_max_passes (progress is kept; call again);
--   ahead   = the rider's state was already moved PAST p_now (e.g. the owner opened the profile after the start): the state at p_now can not be rebuilt;
--   missing = the id is not a rider.
-- Only when every entrant is 'ready' may the stage start.
create or replace function public.rider_state_catch_up_report(p_riders uuid[], p_now timestamptz, p_max_passes int default 50)
returns table (rider_id uuid, status text) language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_at timestamptz;
begin
  for v_id in select distinct x from unnest(p_riders) x loop
    select r.state_at into v_at from public.riders r where r.id = v_id;
    rider_id := v_id;
    if not found then status := 'missing';
    elsif v_at > p_now then status := 'ahead';
    elsif v_at = p_now then status := 'ready';
    elsif public.rider_state_catch_up_complete(v_id, p_now, p_max_passes) then status := 'ready';
    else status := 'behind';
    end if;
    return next;
  end loop;
end;
$$;
revoke all on function public.rider_state_catch_up_report(uuid[], timestamptz, int) from public, anon, authenticated;

-- Returns the number of requested riders that are NOT ready (behind, ahead or missing). 0 = the stage may start. Never raises, so progress already made is kept.
drop function if exists public.rider_state_catch_up_many(uuid[], timestamptz);
create or replace function public.rider_state_catch_up_many(p_riders uuid[], p_now timestamptz, p_max_passes int default 50)
returns int language sql security definer set search_path = public as $$
  select count(*)::int from public.rider_state_catch_up_report(p_riders, p_now, p_max_passes) where status <> 'ready';
$$;
revoke all on function public.rider_state_catch_up_many(uuid[], timestamptz, int) from public, anon, authenticated;

create or replace function public.refresh_my_rider_state()
returns void language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  select id into v_id from public.riders where player_id = auth.uid();
  if v_id is not null then perform public.rider_state_catch_up_complete(v_id, now()); end if;
end;
$$;
revoke all on function public.refresh_my_rider_state() from public, anon, authenticated;
grant execute on function public.refresh_my_rider_state() to authenticated;

-- the weekly processing at page open (the 20261117_03 version, with the catch-up repeated until it is finished)
create or replace function public.process_my_due_training()
returns int
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_v2 boolean;
  v_already boolean;
  v_done int := 0;
  v_rider uuid;
  v_before int;
  v_after int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if public.rider_state_enabled() then
    select id into v_rider from public.riders where player_id = v_uid;
    if v_rider is null then return 0; end if;
    select count(*) into v_before from public.training_plans tp where tp.rider_id = v_rider and tp.applied_at is null and public.training_plan_is_due(tp.season_id, tp.week_number, now());
    perform public.rider_state_catch_up_complete(v_rider, now());   -- finished, not just one pass
    select count(*) into v_after from public.training_plans tp where tp.rider_id = v_rider and tp.applied_at is null and public.training_plan_is_due(tp.season_id, tp.week_number, now());
    return v_before - v_after;
  end if;
  for v_id, v_v2 in
    select tp.id, tp.plan_id is not null
    from public.training_plans tp join public.riders r on r.id = tp.rider_id
    where r.player_id = v_uid and tp.applied_at is null and public.training_plan_is_due(tp.season_id, tp.week_number, now())
    order by public.season_number_of(tp.season_id), tp.week_number
  loop
    if v_v2 then
      select a.already_processed into v_already from public.apply_development_plan_v2(v_id) a;
    else
      select a.already_processed into v_already from public.apply_training_plan_internal(v_id) a;
    end if;
    if not v_already then v_done := v_done + 1; end if;
  end loop;
  return v_done;
end;
$$;
revoke all on function public.process_my_due_training() from public, anon, authenticated;
grant execute on function public.process_my_due_training() to authenticated;

-- Stages waiting for their proper processing (reported after their week was evaluated). Read-only list for the database owner / the Race Engine.
create or replace function public.rider_deferred_stage_loads()
returns table (rider_id uuid, source_key text, stage_at timestamptz, race_units float8, deferred_at timestamptz)
language sql stable security definer set search_path = public as $$
  select ev.rider_id, ev.source_key, ev.at, ev.race_units, ev.deferred_at from public.rider_load_events ev
   where ev.deferred_at is not null and ev.applied_at is null order by ev.at, ev.id;
$$;
revoke all on function public.rider_deferred_stage_loads() from public, anon, authenticated;

-- ---- the OLD single-focus save: closed / limited once the ONE calendar is active (copy of the 20261115_02 version with the guard) ----
create or replace function public.save_my_training_plan(p_week_type text, p_focus text, p_intensity text)
returns public.training_plans
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rider uuid;
  v_intensity text;
  v_now timestamptz := clock_timestamp();
  v_season text;
  v_week int;
  v_row public.training_plans;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;

  select id into v_rider from public.riders where player_id = v_uid;
  if v_rider is null then
    raise exception 'no_rider';
  end if;

  if p_week_type = 'performance' then
    if p_intensity is null or p_intensity not in ('light', 'normal', 'hard')
       or p_focus is null or not public.is_performance_attribute(p_focus) then
      raise exception 'invalid_focus';
    end if;
    v_intensity := p_intensity;
  elsif p_week_type = 'technical' then
    if p_focus is null or not public.is_technical_attribute(p_focus) then
      raise exception 'invalid_focus';
    end if;
    v_intensity := 'light'; -- placeholder, no player-facing intensity
  else
    raise exception 'invalid_focus';
  end if;

  -- Season and the ONE plannable week come from the UTC server calendar only.
  v_season := public.season_id_at(v_now);
  v_week := public.training_plannable_week(v_now);
  if public.game_calendar_v2_active() then
    -- ONE calendar is active: the old single-focus plan is closed while the seven plans are enabled (only save_my_development_plan writes plans then);
    -- while they are not enabled it may only be saved in the open training window (odd weeks, Monday 18:00 UTC deadline), never for a race week.
    if public.development_model_enabled() then raise exception 'legacy_planning_closed'; end if;
    select t.season_id, t.week_number into v_season, v_week from public.training_target_week(v_now) t;
  end if;
  if v_week is null then
    raise exception 'no_plannable_week';
  end if;

  -- Serialise with Tour registration for this rider (see the trigger below).
  perform pg_advisory_xact_lock(hashtextextended('training-tour:' || v_rider::text, 0));

  if exists (
    select 1
    from public.tour_registrations r
    join public.tour_schedule s on s.tour_id = r.tour_id
    where r.rider_id = v_rider and r.season_id = v_season and s.week_number = v_week
  ) then
    raise exception 'tour_conflict';
  end if;

  -- First write wins; a confirmed plan is never touched again (no DO UPDATE).
  insert into public.training_plans (rider_id, season_id, week_number, week_type, focus, intensity)
  values (v_rider, v_season, v_week, p_week_type, p_focus, v_intensity)
  on conflict (rider_id, season_id, week_number) do nothing
  returning * into v_row;

  if v_row.id is null then
    raise exception 'already_planned';
  end if;
  return v_row;
end;
$$;

revoke all on function public.save_my_training_plan(text, text, text) from public, anon, authenticated;
grant execute on function public.save_my_training_plan(text, text, text) to authenticated;


-- ======== 20261119_01_market_hidden_columns_A ========
-- O-011, part A of 2 — SAFE TO RUN BEFORE THE NEW CODE IS DEPLOYED. Changes no data and revokes nothing:
-- the old code keeps working, the new code needs what this file adds.
-- Adds (1) potential_to_stars() + market_riders.potential_stars (stars by the approved Potential bands; my_rider_estimates() uses the same bands), and
--      (2) admin_market_riders(season), the checked function the admin panel reads full rows through.
-- Run order: A  ->  deploy the code (wait for a green Vercel build)  ->  B (20261119_02_market_hidden_columns_B.sql).
-- Idempotent.

-- 1. Potential stars follow the approved Potential bands (owner 2026-11-19, 1..100 scale): 1-39 =1, 40-59 =2, 60-74 =3, 75-87 =4, 88-100 =5.
--    One definition, mirrored by potentialStarsOf() in lib/rider/development.ts (kept equal by the parity test).
--    Pure function of one number, no secret: executable by players (a generated column is evaluated for whoever writes the row).
create or replace function public.potential_to_stars(p_potential int)
returns smallint
language sql
immutable
as $$
  select (case when p_potential >= 88 then 5 when p_potential >= 75 then 4 when p_potential >= 60 then 3 when p_potential >= 40 then 2 else 1 end)::smallint;
$$;
grant execute on function public.potential_to_stars(int) to authenticated;

alter table public.market_riders
  add column if not exists potential_stars smallint
  generated always as (public.potential_to_stars(potential)) stored;

-- the player's OWN rider shows the same stars (same bands) as the market does
create or replace function public.my_rider_estimates()
returns table (potential_stars int, trainability_level int, professionalism_level int, recovery_level int)
language sql
stable
security definer set search_path = public
as $$
  select public.potential_to_stars(r.potential)::int, public.rider_score_to_level(r.trainability),
         public.rider_score_to_level(r.professionalism), public.rider_score_to_level(r.recovery)
  from public.riders r
  where r.player_id = auth.uid();
$$;
revoke all on function public.my_rider_estimates() from public, anon, authenticated;
grant execute on function public.my_rider_estimates() to authenticated;

-- 2. admin: full rows (the WHOLE market when no season is given - the market is permanent across seasons;
--    season_id is history only) (incl. hidden values) only for users in admin_users. The Supabase dashboard / SQL editor are unaffected.
create or replace function public.admin_market_riders(p_season_id text default null)
returns setof public.market_riders
language plpgsql stable security definer set search_path = public
as $$
begin
  if auth.uid() is null or not exists (select 1 from public.admin_users a where a.user_id = auth.uid()) then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  return query select * from public.market_riders where (p_season_id is null or season_id = p_season_id) order by generated_at desc, id;
end;
$$;
revoke all on function public.admin_market_riders(text) from public, anon, authenticated;
grant execute on function public.admin_market_riders(text) to authenticated;


-- ======== 20261119_02_market_hidden_columns_B ========
-- O-011, part B of 2 — RUN ONLY AFTER part A has run AND the new code is deployed (green Vercel build).
-- Closes the API leak: a player's session may read ONLY the public columns of market_riders (+ the star bucket).
-- Hidden: potential, trainability, professionalism, recovery, vitality, aptitude_profile, energy_efficiency, fatigue_resistance,
--         recovery_coef, fitness_peak, condition, generator_version, source, generated_at, acquired_by_player_id, acquired_at.
-- Row-level security policies stay exactly as they are; INSERT / UPDATE / DELETE rights stay as they are (RLS: admin only).
-- Changes no data. Idempotent. If anything in the Trh breaks after this file: do NOT reopen the hidden columns. Run
-- supabase/diagnostics/market_launch/manual_rollbacks/SAFE_B_nudzove_zatvorenie_trhu.sql (closes the Trh for players completely), fix the code, then run this file again.
do $guard$
begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'market_riders' and column_name = 'potential_stars')
     or to_regprocedure('public.admin_market_riders(text)') is null then
    raise exception 'Part A (20261119_01_market_hidden_columns_A.sql) has not been run yet - nothing was changed.';
  end if;
end
$guard$;

revoke select on public.market_riders from public, anon, authenticated;
grant select (id, season_id, tier, status, first_name, surname, country_name, country_iso2, age, attributes, inferred_archetype, potential_stars, acquired_rider_id)
  on public.market_riders to authenticated;


-- ======== 20261119_04_dev_cap_s1_youth_floor_o5 ========
-- Working model S1 + O5 (owner decision 2026-11-19; a WORKING balance, not a final confirmation of the career mechanics).
--   S1: soft cap of the performance attributes = 80 + 150 x (Potential/100)^2   (was 80 + 125 x ...; TS: development/config.ts capSlope 1.5)
--   O5: youth floor of the PHYSICAL room factor: 0.30 up to age 21, falling linearly to 0 at age 26; a rider with naturally more room uses his normal
--       value; the hard maximum 200 of every attribute is unchanged (room 0 at 200). Technique rooms are untouched.
-- NOT RUN anywhere yet. The development model V2 is ENABLED in production, so running this file changes training results from the next processed week on:
-- run it only when the owner says so. It changes no stored data. Idempotent (create or replace).
-- Rollback: re-run the function definition apply_development_plan_v2 from 20261117_04_training_plans_calendar.sql (and drop nothing else needed).
-- Parity with TypeScript (core.ts roomPhys / youthRoomFloor) is tested by supabase/tests/dev_room_parity.test.sh.

-- 1. the physical room factor in ONE place (mirror of roomPhys() in core.ts): p_cap = soft cap - gap + aptitude spread (already combined)
create or replace function public.dev_phys_room(p_cur float8, p_cap float8, p_age int)
returns float8
language sql
immutable
as $$
  select case when p_cur >= 200 then 0::float8
    else greatest(
      1 / (1 + exp((p_cur - (p_cap - 10)) / 7)),
      case when p_age <= 21 then 0.30::float8 when p_age >= 26 then 0::float8 else 0.30 * (26 - p_age) / 5.0 end)
  end;
$$;
revoke all on function public.dev_phys_room(float8, float8, int) from public, anon, authenticated;

-- 2. the weekly development step: identical to 20261117_04 except c_cap_slope 1.5 and v_room via dev_phys_room()
create or replace function public.apply_development_plan_v2(p_plan_id uuid)
returns table(primary_gain int, secondary_gain int, already_processed boolean)
language plpgsql
security definer set search_path = public
as $$
declare
  -- ---- constants: mirror DEV_CONFIG (development/config.ts); the weekly progress is ONE shared budget (58/18/14/10 %) ----
  c_threshold constant float8 := 12;      c_max constant float8 := 200;
  c_budget constant float8 := 93.72;
  c_sh_main constant float8 := 0.58;      c_sh_supp constant float8 := 0.18;   c_sh_op constant float8 := 0.14;   c_sh_ot constant float8 := 0.10;
  c_ratio_main constant float8[] := array[1.15, 0.95, 0.75]; c_ratio_supp constant float8[] := array[0.85, 0.45];
  c_tech_all constant text[] := array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface'];
  c_tech_weekly_max constant int := 4;
  c_w_tr constant float8 := 0.30;         c_w_pr constant float8 := 0.15;      c_gmin constant float8 := 0.6; c_gmax constant float8 := 1.5;
  c_cap_base constant float8 := 80;       c_cap_slope constant float8 := 1.5; c_cap_exp constant float8 := 2;
  c_soft_off constant float8 := 10;       c_soft_w constant float8 := 7;
  c_room_tech_span constant float8 := 60; c_room_tech_min constant float8 := 0.1;
  c_rec_day_e constant float8 := 5;       c_rec_day_f constant float8 := 4;    c_rec_base constant float8 := 0.75; c_rec_slope constant float8 := 0.5;

  v_applied timestamptz; v_rider uuid; v_season text; v_week int; v_plan int; v_mode text;
  v_owner uuid; v_age int; v_attrs jsonb; v_cond jsonb; v_shape text; v_apt jsonb; v_aptv float8; v_techcap float8;
  c_apt_phys constant float8 := 30; c_tech_cap_base constant float8 := 160; c_tech_cap_spread constant float8 := 40;
  v_po float8; v_tr float8; v_pr float8; v_rec float8;
  v_league text; v_is_admin boolean; v_league_cap int; v_team_cap int; v_cap int; v_tl int; v_rl int; v_tcl int; v_etl int; v_erl int;
  v_fac_train float8; v_fac_rec float8;
  v_g float8; v_al float8; v_alt float8; v_cap0 float8; v_a float8; v_e float8; v_f float8; v_read float8; v_eff float8;
  v_phys text[]; v_tech text[]; v_attr text; v_i int; v_coef float8; v_gap int; v_cur float8; v_room float8; v_raw float8;
  v_prog float8; v_total float8; v_gain int; v_new float8; v_first_gain int := 0; v_tech_gain int := 0;
  v_cost float8; v_fat float8; v_days float8; v_rm float8; v_ne numeric; v_nf numeric;
  v_share float8; v_rsum float8; v_rn int; v_rs float8;
begin
  select applied_at, rider_id, season_id, week_number, plan_id, mode
    into v_applied, v_rider, v_season, v_week, v_plan, v_mode
  from public.training_plans where id = p_plan_id for update;
  if v_rider is null then raise exception 'plan_not_found'; end if;
  if v_plan is null or v_mode is null then raise exception 'not_a_v2_plan'; end if;

  select player_id, age, attributes, condition, inferred_archetype, potential, trainability, professionalism, recovery, aptitude_profile
    into v_owner, v_age, v_attrs, v_cond, v_shape, v_po, v_tr, v_pr, v_rec, v_apt
  from public.riders where id = v_rider for update;
  if v_owner is null then raise exception 'no_owner'; end if;
  if v_applied is not null then return query select 0, 0, true; return; end if;
  if not public.training_plan_is_due(v_season, v_week, now()) then raise exception 'not_due'; end if;

  -- Training Center / Recovery Center multipliers of the existing facility system (same maths as V1)
  select coalesce(training_level, 1), coalesce(recovery_level, 1), coalesce(team_center_level, 1) into v_tl, v_rl, v_tcl
    from public.player_facilities where player_id = v_owner;
  v_tl := coalesce(v_tl, 1); v_rl := coalesce(v_rl, 1); v_tcl := coalesce(v_tcl, 1);
  select exists(select 1 from public.admin_users a where a.user_id = v_owner) into v_is_admin;
  select league into v_league from public.profiles where id = v_owner;
  v_league_cap := case coalesce(v_league, 'rookie') when 'rookie' then 1 when 'amateur' then 2 when 'continental' then 3 when 'pro' then 4 when 'elite' then 5 else 1 end;
  if v_is_admin then v_league_cap := 5; end if;
  v_team_cap := least(5, v_tcl + 1); v_cap := least(v_league_cap, v_team_cap);
  v_etl := least(v_tl, v_cap); v_erl := least(v_rl, v_cap);
  v_fac_train := 1 + case
    when v_age <= 23 then case when v_etl >= 2 then 0.15 else 0 end
    when v_age <= 27 then case when v_etl >= 3 then 0.10 else 0 end
    when v_age <= 31 then case when v_etl >= 4 then 0.05 else 0 end
    else case when v_etl >= 5 then 0.03 else 0 end end;
  v_fac_rec := case v_erl when 1 then 1.00 when 2 then 1.05 when 3 then 1.10 when 4 then 1.15 when 5 then 1.20 else 1.00 end;

  v_e := (v_cond ->> 'energy')::float8; v_f := (v_cond ->> 'fatigue')::float8;
  -- readiness: the average measured just before the week's training sessions (Rider State loop); without sessions the current Energy / Fatigue
  select readiness_sum, readiness_n into v_rs, v_rn from public.training_plans where id = p_plan_id;
  v_read := case when v_rn > 0 then v_rs / v_rn else (v_e + (100 - v_f)) / 2 end;
  v_eff := public.dev_efficiency(v_read::numeric, true)::float8;
  v_a := case v_mode when 'full' then 1.0 else 0.75 end;
  v_g := greatest(c_gmin, least(c_gmax, 1 + c_w_tr * (v_tr - 50) / 50 + c_w_pr * (v_pr - 50) / 50));
  v_al := case when v_age <= 19 then 1.30 when v_age <= 22 then 1.20 when v_age <= 25 then 1.10 when v_age <= 28 then 1.00 when v_age <= 31 then 0.80 when v_age <= 34 then 0.55 else 0.30 end;
  v_alt := (1 + v_al) / 2;
  v_cap0 := c_cap_base + c_cap_slope * 100 * power(v_po / 100, c_cap_exp);
  v_phys := public.dev_plan_phys(v_plan); v_tech := public.dev_plan_tech(v_plan);

  -- 7 performance attributes
  foreach v_attr in array array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'] loop
    v_i := array_position(v_phys, v_attr);
    select sum(x) into v_rsum from unnest(c_ratio_main) x;
    v_share := case when v_i is null then c_sh_op / 4 else c_sh_main * c_ratio_main[v_i] / v_rsum end;
    v_gap := public.dev_attribute_gap(v_shape, v_attr);
    v_cur := (v_attrs ->> v_attr)::float8;
    v_aptv := coalesce((v_apt ->> v_attr)::float8, 0);
    v_room := public.dev_phys_room(v_cur, v_cap0 - v_gap + c_apt_phys * v_aptv, v_age);
    v_raw := c_budget * v_a * v_share * v_eff * v_g * v_al * v_room * v_fac_train;
    insert into public.rider_training_progress (rider_id, attribute, progress) values (v_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.rider_training_progress where rider_id = v_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int);
    v_new := v_cur + v_gain;
    update public.rider_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end, updated_at = now()
      where rider_id = v_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
    v_first_gain := v_first_gain + v_gain;
  end loop;

  -- the 6 technique attributes: the plan's 2 supplementary ones get 18 %, the other 4 share 10 % (weekly cap +4 each)
  foreach v_attr in array c_tech_all loop
    v_i := array_position(v_tech, v_attr);
    select sum(x) into v_rsum from unnest(c_ratio_supp) x;
    v_share := case when v_i is null then c_sh_ot / 4 else c_sh_supp * c_ratio_supp[v_i] / v_rsum end;
    v_cur := (v_attrs ->> v_attr)::float8;
    v_room := greatest(c_room_tech_min, least(1, (c_max - v_cur) / c_room_tech_span));
    if v_apt ? v_attr then
      v_techcap := c_tech_cap_base + c_tech_cap_spread * (v_apt ->> v_attr)::float8;
      v_room := case when v_cur >= c_max then 0 else v_room / (1 + exp((v_cur - (v_techcap - c_soft_off)) / c_soft_w)) end;
    end if;
    v_raw := c_budget * v_a * v_share * v_eff * v_g * v_alt * v_room;
    insert into public.rider_training_progress (rider_id, attribute, progress) values (v_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.rider_training_progress where rider_id = v_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int, c_tech_weekly_max);
    v_new := v_cur + v_gain;
    update public.rider_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end, updated_at = now()
      where rider_id = v_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
    v_tech_gain := v_tech_gain + v_gain;
  end loop;

  -- condition: full = -15 E / +18 F / 4 recovery days, basic = -10 / +10 / 5 days; recovery day +5 E / -4 F x recovery multiplier
  v_cost := case v_mode when 'full' then 15 else 10 end; v_fat := case v_mode when 'full' then 18 else 10 end; v_days := case v_mode when 'full' then 4 else 5 end;
  v_rm := (c_rec_base + c_rec_slope * v_rec / 100) * v_fac_rec;
  v_ne := least(100, greatest(0, round((v_e - v_cost + v_days * c_rec_day_e * v_rm)::numeric)));
  v_nf := least(100, greatest(0, round((v_f + v_fat - v_days * c_rec_day_f * v_rm)::numeric)));
  update public.riders set attributes = v_attrs,
    condition = jsonb_set(jsonb_set(v_cond, '{energy}', to_jsonb(v_ne)), '{fatigue}', to_jsonb(v_nf)), condition_previous = v_cond
   where id = v_rider;
  update public.training_plans set applied_at = now(), primary_attr = v_phys[1], primary_gain = v_first_gain, secondary_attr = v_tech[1], secondary_gain = v_tech_gain
   where id = p_plan_id;
  return query select v_first_gain, v_tech_gain, false;
end;
$$;

revoke all on function public.apply_development_plan_v2(uuid) from public, anon, authenticated;


-- ======== 20261119_06_market_rider_estimates ========
-- O-011 follow-up: coarse 1-5 estimates of a market rider's hidden development values. PREPARED, NOT RUN. Run it only after the owner approves.
-- Run AFTER 20261119_01 (potential_to_stars) and 20261119_02 (migration B). Additive: no change to market_riders, no data change, no grant on any
-- hidden column (they stay closed - migration B is NOT touched). The app works without it too (it then shows "estimate not available").
--
-- Why a function and not a column grant: trainability / professionalism / recovery / vitality are revoked from `authenticated` on purpose (O-011). The only
-- safe way to show a rough read-out is a SECURITY DEFINER function that reads the hidden number INSIDE the database and returns ONLY small 1-5 levels.
--
-- Rules (owner, 2026-11-19, option A):
--   * Potential      = the approved bands (potential_to_stars: 1-39, 40-59, 60-74, 75-87, 88-100), NO noise (the star bucket is already a public column).
--   * Trainability, Professionalism, Recovery, Vitality = a STABLE noise of +-10 points added to the true 1-100 value (clamped to 1..100), then equal
--     fifths (1-20 =1, 21-40 =2, 41-60 =3, 61-80 =4, 81-100 =5). So a shown 3/5 means roughly 31-70, a shown 5/5 roughly 71-100 - never an exact figure.
--   * The noise is a function of (secret salt, rider id, attribute name): the same on every page load, per rider and attribute, and cannot be averaged away.
--   * Nothing numeric leaves the database: five smallint levels, no interval, no raw value.
--
-- THE SECRET SALT is NOT in this file, in the code or on GitHub. It is generated INSIDE the database the first time this file runs (gen_random_uuid) and stored
-- in private.market_estimate_secret: schema `private` is not exposed by the API and is closed to anon/authenticated; only the SECURITY DEFINER function reads it.
-- Re-running this file NEVER replaces the salt (ON CONFLICT DO NOTHING) - replacing it would change every rider's estimate. It lives in the database, so it is
-- part of any pg_dump backup of the database (keep those backups private). If the table is ever deleted, the estimates simply re-roll (nothing is lost).
-- TypeScript twin: only the level bands (marketScoreToLevel); the noise exists in the database only.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.market_estimate_secret (
  id   boolean primary key default true check (id),
  salt text not null
);
revoke all on private.market_estimate_secret from public, anon, authenticated;
insert into private.market_estimate_secret (id, salt)
  values (true, replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''))
  on conflict (id) do nothing;

create or replace function public.market_score_to_level(p_value int)
returns int
language sql
immutable
as $$
  select greatest(1, least(5, ceil(p_value / 20.0)))::int;
$$;
revoke all on function public.market_score_to_level(int) from public, anon, authenticated;

-- Stable noisy level of one hidden value: noise = hash(salt, rider id, attribute) mapped to an integer in [-10, +10].
create or replace function public.market_noisy_level(p_value int, p_id uuid, p_attr text)
returns int
language sql
stable
security definer set search_path = public, private
as $$
  select public.market_score_to_level(greatest(1, least(100,
           p_value + (((('x' || substr(md5(s.salt || ':' || p_id::text || ':' || p_attr), 1, 8))::bit(32)::bigint) % 21)::int - 10))))
  from private.market_estimate_secret s where s.id;
$$;
revoke all on function public.market_noisy_level(int, uuid, text) from public, anon, authenticated;

-- Visibility = the SAME rule as the market_riders_select_available policy: the rider's own acquisition, or an 'available' rider of the free tier,
-- or of the premium tier only for a player holding a premium_entitlements row. Anything else returns NO row (never an error that confirms the id exists).
create or replace function public.market_rider_estimates(p_id uuid)
returns table (potential_stars int, trainability_level int, professionalism_level int, recovery_level int, vitality_level int)
language sql
stable
security definer set search_path = public
as $$
  select public.potential_to_stars(m.potential)::int,
         public.market_noisy_level(m.trainability,    m.id, 'trainability'),
         public.market_noisy_level(m.professionalism, m.id, 'professionalism'),
         public.market_noisy_level(m.recovery,        m.id, 'recovery'),
         public.market_noisy_level(m.vitality,        m.id, 'vitality')
  from public.market_riders m
  where m.id = p_id
    and auth.uid() is not null
    and (
      m.acquired_by_player_id = auth.uid()
      or (m.status = 'available'
          and (m.tier = 'free' or exists (select 1 from public.premium_entitlements pe where pe.user_id = auth.uid())))
    );
$$;
revoke all on function public.market_rider_estimates(uuid) from public, anon, authenticated;
grant execute on function public.market_rider_estimates(uuid) to authenticated;

-- make the API see the new function right away (otherwise it can take a while until the schema cache refreshes)
notify pgrst, 'reload schema';


-- ======== 20261122_01_sponsors_foundation ========
-- ============================================================================
-- Sponzori — SAFE FOUNDATION (owner rules 2026-11-22). Whole file, idempotent, additive: touches no existing table, no rider, no data.
-- Run AFTER 20261114_01..03 (needs public.profiles + auth.users). Does not need any other migration.
--
-- WHAT THIS IS: data model + hard database rules for sponsors. WHAT IT IS NOT: money. The weekly income, the goal bonuses
-- and the offer-generation formulas are NOT approved yet, so:
--   * every money column is NULLABLE ("not yet determined") and, when set, must be > 0 — no zero or invented amount can be stored;
--   * a CONTRACT row cannot exist without a positive weekly income and positive bonuses (NOT NULL + CHECK);
--   * there is NO function that signs a contract, ends one early, pays anything or generates offers. They are added after the owner
--     approves the economy. The trigger below already guards the contract table, so a future signing function cannot break the rules.
--   * switch public.sponsor_settings.economy_enabled stays FALSE.
--
-- Rules enforced here (mirror of apps/web/src/lib/sponsors/rules.ts):
--   limits per league (main/secondary): rookie 1/1, amateur 1/2, continental 1/2, pro 1/3, elite 2/2
--   duration: main rookie..pro 10 game weeks, main elite 10 or 20, secondary 5 (every league)
--   market: at most 3 open MAIN + 3 open SECONDARY offers per player; each offer lives 3 game weeks (expires_at)
--   exactly two different goals per offer, each reachable in the player's league (no promotion in Elite; Worlds goals by league)
--   the same sponsor cannot be signed twice in a row; promotion/relegation never touches a contract (no league column on contracts)
--   payouts carry a unique key (contract, week key, kind, goal slot, occurrence) so a repeated weekly update can never pay twice
--   weekly economic update = Sunday 00:00 Europe/Bratislava (public.sponsor_week_key)
-- Rollback: nothing else depends on these objects; to remove them drop the five tables and the sponsor_* functions (no data is invented).
-- ============================================================================

-- 1. pure helper functions (also exposed to players; they only compute) ------------------------------------------------
-- One transaction: either the whole file is applied or nothing (a failed run leaves no half-state).
begin;

-- ORDER GUARD: this file is OLDER than a migration that is already applied. Running it again would silently put an older version of shared
-- functions back, so it refuses (nothing is changed). Run the sponsor migrations once, in order; only the NEWEST one may be repeated.
do $order$ begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'sponsor_companies' and column_name = 'catalog_no') then
    raise exception '20261122_01 must not be run again: a newer sponsor migration (_02 or later) is already applied. Nothing was changed.';
  end if;
end $order$;

create or replace function public.sponsor_limit(p_league text, p_kind text)
returns int language sql immutable as $$
  select case p_kind
    when 'main' then case p_league when 'elite' then 2 when 'rookie' then 1 when 'amateur' then 1 when 'continental' then 1 when 'pro' then 1 end
    when 'secondary' then case p_league when 'rookie' then 1 when 'amateur' then 2 when 'continental' then 2 when 'pro' then 3 when 'elite' then 2 end
  end
$$;

create or replace function public.sponsor_duration_allowed(p_league text, p_kind text, p_weeks int)
returns boolean language sql immutable as $$
  select case p_kind
    when 'secondary' then p_weeks = 5
    when 'main' then case when p_league = 'elite' then p_weeks in (10, 20) else p_weeks = 10 end
    else false
  end
$$;

create or replace function public.sponsor_goal_allowed(p_goal text, p_league text)
returns boolean language sql immutable as $$
  select case p_goal
    when 'promotion' then p_league in ('rookie', 'amateur', 'continental', 'pro')
    when 'participateWorlds' then p_league in ('continental', 'pro', 'elite')
    when 'top3Worlds' then p_league in ('pro', 'elite')
    when 'winWorlds' then p_league = 'elite'
    when 'participateTour' then true when 'finishTour' then true when 'top50' then true when 'top10' then true
    when 'winStage' then true when 'anyJersey' then true when 'winTour' then true when 'winSeason' then true
    else false
  end
$$;

-- Sunday 00:00 Europe/Bratislava: the Bratislava calendar date of the most recent such Sunday (idempotency key of weekly payouts).
create or replace function public.sponsor_week_key(p_at timestamptz)
returns date language sql immutable as $$
  select ((p_at at time zone 'Europe/Bratislava')::date - extract(dow from (p_at at time zone 'Europe/Bratislava'))::int)
$$;

-- early termination fee: 30 % of the REMAINING guaranteed income, whole cents, half up (1000/week x 4 weeks = 1200)
create or replace function public.sponsor_severance_cents(p_weekly_cents bigint, p_weeks_left int)
returns bigint language sql immutable as $$
  select (p_weekly_cents * greatest(p_weeks_left, 0) * 30 + 50) / 100
$$;

-- 2. tables ---------------------------------------------------------------------------------------------------------------
create table if not exists public.sponsor_settings (
  id boolean primary key default true check (id),
  economy_enabled boolean not null default false     -- stays FALSE until the owner approves the sponsor economy
);
insert into public.sponsor_settings (id, economy_enabled) values (true, false) on conflict (id) do nothing;

-- the catalogue of FICTIONAL companies; one company may sponsor many players (no global exclusivity). Empty until names are approved.
create table if not exists public.sponsor_companies (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(name) between 2 and 60),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.sponsor_offers (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references auth.users (id) on delete cascade,      -- every player has a PERSONAL market
  company_id uuid not null references public.sponsor_companies (id),
  kind text not null check (kind in ('main', 'secondary')),
  duration_weeks int not null check (duration_weeks in (5, 10, 20)),
  weekly_income_cents bigint check (weekly_income_cents is null or weekly_income_cents > 0),     -- NULL = "Zatiaľ neurčené"
  goal1_type text not null, goal1_bonus_cents bigint check (goal1_bonus_cents is null or goal1_bonus_cents > 0),   -- easier goal
  goal2_type text not null, goal2_bonus_cents bigint check (goal2_bonus_cents is null or goal2_bonus_cents > 0),   -- harder goal
  status text not null default 'open' check (status in ('open', 'accepted', 'rejected', 'expired')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,                     -- created_at + 3 game weeks, set by the (future) generator
  resolved_at timestamptz,
  check (goal1_type <> goal2_type),
  check (goal1_type in ('participateTour','finishTour','top50','top10','winStage','anyJersey','winTour','winSeason','promotion','participateWorlds','top3Worlds','winWorlds')),
  check (goal2_type in ('participateTour','finishTour','top50','top10','winStage','anyJersey','winTour','winSeason','promotion','participateWorlds','top3Worlds','winWorlds')),
  check (expires_at > created_at)
);
create index if not exists sponsor_offers_player_idx on public.sponsor_offers (player_id, status);
-- one open offer per company per player
create unique index if not exists sponsor_offers_one_open_per_company on public.sponsor_offers (player_id, company_id) where status = 'open';

create table if not exists public.sponsor_contracts (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references auth.users (id) on delete cascade,
  offer_id uuid not null unique references public.sponsor_offers (id),
  company_id uuid not null references public.sponsor_companies (id),
  kind text not null check (kind in ('main', 'secondary')),
  duration_weeks int not null check (duration_weeks in (5, 10, 20)),
  weekly_income_cents bigint not null check (weekly_income_cents > 0),            -- a real contract always has real money
  goal1_type text not null, goal1_bonus_cents bigint not null check (goal1_bonus_cents > 0),
  goal2_type text not null, goal2_bonus_cents bigint not null check (goal2_bonus_cents > 0),
  signed_at timestamptz not null default now(),
  ends_at timestamptz not null,                        -- own end date; contracts cross season borders, promotion/relegation never touches them
  status text not null default 'active' check (status in ('active', 'ended', 'terminated')),
  ended_at timestamptz,
  severance_cents bigint check (severance_cents is null or severance_cents >= 0),
  check (goal1_type <> goal2_type),
  check (ends_at > signed_at)
);
create index if not exists sponsor_contracts_player_idx on public.sponsor_contracts (player_id, status);

-- payouts (guaranteed weekly income + goal bonuses). Prepared only: nothing writes here yet. The unique key makes a repeated
-- weekly update harmless. goal_slot 0 = guaranteed income, 1/2 = goal bonus; occurrence numbers repeated payments of a repeatable goal.
create table if not exists public.sponsor_payouts (
  id uuid primary key default gen_random_uuid(),
  contract_id uuid not null references public.sponsor_contracts (id),
  week_key date not null,
  kind text not null check (kind in ('guaranteed', 'bonus')),
  goal_slot smallint not null default 0 check (goal_slot in (0, 1, 2)),
  occurrence int not null default 0 check (occurrence >= 0),
  amount_cents bigint not null check (amount_cents > 0),
  created_at timestamptz not null default now(),
  check ((kind = 'guaranteed' and goal_slot = 0) or (kind = 'bonus' and goal_slot in (1, 2))),
  unique (contract_id, week_key, kind, goal_slot, occurrence)
);

-- 3. rules enforced in the database (hold for ANY writer, including a future signing function) -------------------------
create or replace function public.sponsor_offers_guard() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_league text; v_open int;
begin
  if tg_op = 'INSERT' then        -- league rules are judged when the offer is created; a later promotion must never block rejecting/expiring it
    select league into v_league from public.profiles where id = new.player_id;
    if v_league is null then raise exception 'no_profile'; end if;
    if not public.sponsor_duration_allowed(v_league, new.kind, new.duration_weeks) then raise exception 'duration_not_allowed'; end if;
    if not public.sponsor_goal_allowed(new.goal1_type, v_league) or not public.sponsor_goal_allowed(new.goal2_type, v_league) then
      raise exception 'goal_not_available_in_league';
    end if;
  end if;
  if new.status = 'open' and (tg_op = 'INSERT' or old.status <> 'open') then
    perform 1 from public.profiles where id = new.player_id for update;      -- serialises concurrent inserts for one player
    select count(*) into v_open from public.sponsor_offers
      where player_id = new.player_id and kind = new.kind and status = 'open' and id <> new.id;
    if v_open >= 3 then raise exception 'market_full_for_kind'; end if;       -- 3 main + 3 secondary = at most 6
  end if;
  return new;
end $$;
drop trigger if exists sponsor_offers_guard_trg on public.sponsor_offers;
create trigger sponsor_offers_guard_trg before insert or update on public.sponsor_offers for each row execute function public.sponsor_offers_guard();

create or replace function public.sponsor_contracts_guard() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_league text; v_active int; v_last uuid; v_offer public.sponsor_offers;
begin
  if tg_op = 'UPDATE' and (new.player_id, new.company_id, new.kind, new.duration_weeks, new.weekly_income_cents, new.signed_at, new.ends_at, new.offer_id,
        new.goal1_type, new.goal1_bonus_cents, new.goal2_type, new.goal2_bonus_cents)
      is distinct from (old.player_id, old.company_id, old.kind, old.duration_weeks, old.weekly_income_cents, old.signed_at, old.ends_at, old.offer_id,
        old.goal1_type, old.goal1_bonus_cents, old.goal2_type, old.goal2_bonus_cents) then
    raise exception 'contract_terms_are_immutable';
  end if;
  if tg_op = 'INSERT' then
    select league into v_league from public.profiles where id = new.player_id for update;     -- one signing at a time per player
    if v_league is null then raise exception 'no_profile'; end if;
    select * into v_offer from public.sponsor_offers where id = new.offer_id;
    if v_offer.id is null or v_offer.player_id <> new.player_id or v_offer.company_id <> new.company_id then raise exception 'offer_mismatch'; end if;
    if not public.sponsor_duration_allowed(v_league, new.kind, new.duration_weeks) then raise exception 'duration_not_allowed'; end if;
    select count(*) into v_active from public.sponsor_contracts where player_id = new.player_id and kind = new.kind and status = 'active';
    if v_active >= public.sponsor_limit(v_league, new.kind) then raise exception 'sponsor_slots_full'; end if;
    select company_id into v_last from public.sponsor_contracts where player_id = new.player_id order by signed_at desc, id limit 1;
    if v_last is not null and v_last = new.company_id then raise exception 'same_sponsor_twice_in_a_row'; end if;
    if new.status <> 'active' then raise exception 'new_contract_must_be_active'; end if;
  end if;
  return new;
end $$;
drop trigger if exists sponsor_contracts_guard_trg on public.sponsor_contracts;
create trigger sponsor_contracts_guard_trg before insert or update on public.sponsor_contracts for each row execute function public.sponsor_contracts_guard();

-- 4. the only client action available today: reject an open offer (no money moves) ------------------------------------------
create or replace function public.reject_my_sponsor_offer(p_offer_id uuid)
returns boolean language plpgsql security definer set search_path = public, pg_temp as $$
declare v_n int;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  update public.sponsor_offers set status = 'rejected', resolved_at = now()
    where id = p_offer_id and player_id = auth.uid() and status = 'open';
  get diagnostics v_n = row_count;
  return v_n = 1;                                            -- the rejected offer disappears at once; a new one comes with the next weekly update
end $$;

-- internal weekly step (NOT callable by players): expire open offers whose time is up
create or replace function public.expire_sponsor_offers(p_now timestamptz default now())
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare v_n int;
begin
  update public.sponsor_offers set status = 'expired', resolved_at = p_now where status = 'open' and expires_at <= p_now;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- 5. access: players READ only their own rows; nobody writes from the browser ---------------------------------------------
alter table public.sponsor_settings enable row level security;
alter table public.sponsor_companies enable row level security;
alter table public.sponsor_offers enable row level security;
alter table public.sponsor_contracts enable row level security;
alter table public.sponsor_payouts enable row level security;
revoke all on public.sponsor_settings, public.sponsor_companies, public.sponsor_offers, public.sponsor_contracts, public.sponsor_payouts from public, anon, authenticated;
grant select on public.sponsor_settings, public.sponsor_companies, public.sponsor_offers, public.sponsor_contracts, public.sponsor_payouts to authenticated;

drop policy if exists sponsor_settings_select on public.sponsor_settings;
create policy sponsor_settings_select on public.sponsor_settings for select to authenticated using (true);
drop policy if exists sponsor_companies_select on public.sponsor_companies;
create policy sponsor_companies_select on public.sponsor_companies for select to authenticated using (active);
drop policy if exists sponsor_offers_select_own on public.sponsor_offers;
create policy sponsor_offers_select_own on public.sponsor_offers for select to authenticated using (player_id = auth.uid());
drop policy if exists sponsor_contracts_select_own on public.sponsor_contracts;
create policy sponsor_contracts_select_own on public.sponsor_contracts for select to authenticated using (player_id = auth.uid());
drop policy if exists sponsor_payouts_select_own on public.sponsor_payouts;
create policy sponsor_payouts_select_own on public.sponsor_payouts for select to authenticated
  using (exists (select 1 from public.sponsor_contracts c where c.id = contract_id and c.player_id = auth.uid()));

revoke execute on function public.sponsor_limit(text, text), public.sponsor_duration_allowed(text, text, int), public.sponsor_goal_allowed(text, text),
  public.sponsor_week_key(timestamptz), public.sponsor_severance_cents(bigint, int), public.sponsor_offers_guard(), public.sponsor_contracts_guard(),
  public.reject_my_sponsor_offer(uuid), public.expire_sponsor_offers(timestamptz) from public, anon, authenticated;
grant execute on function public.sponsor_limit(text, text), public.sponsor_duration_allowed(text, text, int), public.sponsor_goal_allowed(text, text),
  public.sponsor_week_key(timestamptz), public.sponsor_severance_cents(bigint, int), public.reject_my_sponsor_offer(uuid) to authenticated;

commit;


-- ======== 20261122_02_sponsor_catalog_main_30 ========
-- ============================================================================
-- Sponzori — katalóg 30 schválených HLAVNÝCH sponzorov (owner 2026-11-22). Whole file, idempotent, additive.
-- Run AFTER 20261122_01_sponsors_foundation.sql (it refuses to run without it). Changes no existing row, no rider, no contract.
--
--   * sponsor_companies gets `kind` ('main' | 'secondary', default 'main') and `catalog_no` (order inside the catalogue).
--     A separate catalogue of SECONDARY sponsors can be added later (kind = 'secondary'), nothing here blocks it.
--   * inserts the 30 approved fictional companies (kind 'main', catalog_no 1..30). Re-running creates no duplicate
--     (unique name; ON CONFLICT DO NOTHING) and ends with a self-check that exactly these 30 exist as main sponsors.
--   * offers/contracts: the company's kind must equal the offer's kind (a main offer can only come from a main company).
--   * an offer lives EXACTLY 21 days (expires_at = created_at + 21 days) — owner rule, enforced by a CHECK.
--   * one company may sponsor any number of different players (no global exclusivity; unchanged).
--   * players can only READ the catalogue (RLS from 20261122_01 unchanged); nobody can change it from the browser.
-- NO money is created here and no offer is generated. The economy switch stays FALSE.
-- Rollback (only if needed): delete from public.sponsor_companies where kind='main' and catalog_no between 1 and 30
--   and not exists (select 1 from public.sponsor_offers o where o.company_id = sponsor_companies.id); the columns can stay.
-- ============================================================================

-- One transaction: either the whole file is applied or nothing (a failed run leaves no half-state).
begin;

-- ORDER GUARD: this file is OLDER than a migration that is already applied. Running it again would silently put an older version of shared
-- functions back, so it refuses (nothing is changed). Run the sponsor migrations once, in order; only the NEWEST one may be repeated.
do $order$ begin
  if to_regclass('public.sponsor_player_state') is not null then
    raise exception '20261122_02 must not be run again: a newer sponsor migration (_03 or later) is already applied. Nothing was changed.';
  end if;
end $order$;

do $guard$ begin
  if to_regclass('public.sponsor_companies') is null or to_regclass('public.sponsor_offers') is null then
    raise exception 'Run 20261122_01_sponsors_foundation.sql first (sponsor tables are missing).';
  end if;
end $guard$;

alter table public.sponsor_companies add column if not exists kind text not null default 'main';
alter table public.sponsor_companies add column if not exists catalog_no int;

do $c$ begin
  if not exists (select 1 from pg_constraint where conname = 'sponsor_companies_kind_check') then
    alter table public.sponsor_companies add constraint sponsor_companies_kind_check check (kind in ('main', 'secondary'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'sponsor_companies_catalog_no_check') then
    alter table public.sponsor_companies add constraint sponsor_companies_catalog_no_check check (catalog_no is null or catalog_no > 0);
  end if;
  -- an offer lives exactly 21 days from creation
  if not exists (select 1 from pg_constraint where conname = 'sponsor_offers_valid_21_days') then
    alter table public.sponsor_offers add constraint sponsor_offers_valid_21_days check (expires_at = created_at + interval '21 days');
  end if;
end $c$;
create unique index if not exists sponsor_companies_catalog_pos on public.sponsor_companies (kind, catalog_no) where catalog_no is not null;

-- the approved catalogue of main sponsors (order = the approved list)
insert into public.sponsor_companies (name, kind, catalog_no)
select n, 'main', o from unnest(array[
  'Veltaro Cycling','Kadrin Wheels','Aerovex','Torvello Bikes','Rydexa','Solvanta Energy','Noryx Power','Voltaris Group','Eltrava Energy','Energonix',
  'Veltrion Motors','Arvexa Automotive','Nordaris Mobility','Motravia','Axeron Motors','Datrix Systems','Quantelis','Nexoria Tech','Syntrava','Corevanta',
  'Monvera Capital','Asteriq Finance','Valtrix Bank','Norvella Insurance','Fintravo','Altivex Logistics','Montaris Group','Avendra Global','Trinex Industries','Orvanta Holdings'
]) with ordinality as t(n, o)
on conflict (name) do nothing;

-- a re-run (or a name that already existed) still gets its catalogue number, without touching anything else
update public.sponsor_companies c set catalog_no = t.o
from unnest(array[
  'Veltaro Cycling','Kadrin Wheels','Aerovex','Torvello Bikes','Rydexa','Solvanta Energy','Noryx Power','Voltaris Group','Eltrava Energy','Energonix',
  'Veltrion Motors','Arvexa Automotive','Nordaris Mobility','Motravia','Axeron Motors','Datrix Systems','Quantelis','Nexoria Tech','Syntrava','Corevanta',
  'Monvera Capital','Asteriq Finance','Valtrix Bank','Norvella Insurance','Fintravo','Altivex Logistics','Montaris Group','Avendra Global','Trinex Industries','Orvanta Holdings'
]) with ordinality as t(n, o)
where c.name = t.n and c.catalog_no is null and c.kind = 'main';

do $v$ declare v_n int; begin
  select count(*) into v_n from public.sponsor_companies where kind = 'main' and catalog_no between 1 and 30 and active;
  if v_n <> 30 then raise exception 'sponsor catalogue check failed: expected 30 main sponsors, found %', v_n; end if;
end $v$;

-- the company's kind must match the offer's kind (replaces the guards from 20261122_01, same rules plus this one)
create or replace function public.sponsor_offers_guard() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_league text; v_open int; v_ckind text;
begin
  if tg_op = 'INSERT' then        -- league rules are judged when the offer is created; a later promotion must never block rejecting/expiring it
    select league into v_league from public.profiles where id = new.player_id;
    if v_league is null then raise exception 'no_profile'; end if;
    if not public.sponsor_duration_allowed(v_league, new.kind, new.duration_weeks) then raise exception 'duration_not_allowed'; end if;
    if not public.sponsor_goal_allowed(new.goal1_type, v_league) or not public.sponsor_goal_allowed(new.goal2_type, v_league) then
      raise exception 'goal_not_available_in_league';
    end if;
    select kind into v_ckind from public.sponsor_companies where id = new.company_id;
    if v_ckind is distinct from new.kind then raise exception 'company_kind_mismatch'; end if;
  end if;
  if new.status = 'open' and (tg_op = 'INSERT' or old.status <> 'open') then
    perform 1 from public.profiles where id = new.player_id for update;
    select count(*) into v_open from public.sponsor_offers
      where player_id = new.player_id and kind = new.kind and status = 'open' and id <> new.id;
    if v_open >= 3 then raise exception 'market_full_for_kind'; end if;
  end if;
  return new;
end $$;

revoke execute on function public.sponsor_offers_guard() from public, anon, authenticated;

commit;


-- ======== 20261122_03_sponsor_offer_generator ========
-- ============================================================================
-- Sponzori — GENERÁTOR OSOBNÝCH PONÚK HLAVNÝCH SPONZOROV (owner 2026-11-22). Whole file, idempotent, additive.
-- Run AFTER 20261122_01 and 20261122_02 (it refuses otherwise). Deletes nothing, changes no rider, no contract, no money.
--
-- WHAT IT DOES (all on the SERVER, in the database)
--   * every player gets up to 3 personal MAIN offers chosen from the 30-company catalogue (sponsor_companies kind 'main');
--     a set never contains the same company twice; the choice is individual (hash of player + update period + company);
--     the company of the player's most recently signed contract is not offered again (the existing "not twice in a row" rule, interpretation unchanged);
--   * each offer has EXACTLY 2 different goals chosen from sponsor_goal_catalog: an easier one and a harder one, by league, contract length,
--     calendar and (after >= 2 Tours with REAL results) the player's real form; only goals the game can really evaluate are offered;
--   * an offer lives exactly 21 days from creation (CHECK from 20261122_02); money columns stay NULL ("Zatiaľ neurčené");
--   * a new player gets the first 3 offers AT ONCE (trigger on profiles, best effort) and, as a safety net, on the first visit of /sponsors
--     (ensure_my_sponsor_offers());
--   * refill = the next weekly update (Sunday 00:00 Europe/Bratislava, DST-safe) after the offers were rejected/expired: unexpired offers stay,
--     only the missing ones are added (never above 3); repeated calls in the same period create nothing (sponsor_player_state);
--   * players are generated offers even when every main slot is taken (signing is blocked later by the contract guard).
-- NOT DONE ON PURPOSE: no money, no signing, no payout, no secondary offers, no scheduler (see the weekly update note at the end).
-- Players can no longer read the whole catalogue: RLS now returns only the companies of their OWN offers/contracts.
-- Rollback: drop the trigger sponsor_profile_created_trg and the functions below, restore policy sponsor_companies_select from 20261122_01.
-- ============================================================================

-- One transaction: either the whole file is applied or nothing (a failed run leaves no half-state).
begin;

-- ORDER GUARD: this file is OLDER than a migration that is already applied. Running it again would silently put an older version of shared
-- functions back, so it refuses (nothing is changed). Run the sponsor migrations once, in order; only the NEWEST one may be repeated.
do $order$ begin
  if to_regprocedure('public.sponsor_reachable_tours(timestamptz, integer)') is not null then
    raise exception '20261122_03 must not be run again: _04 (or later) is already applied and would be overwritten by an older generator. Nothing was changed.';
  end if;
end $order$;

do $guard$ begin
  if to_regclass('public.sponsor_companies') is null or to_regclass('public.sponsor_offers') is null
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='sponsor_companies' and column_name='catalog_no') then
    raise exception 'Run 20261122_01_sponsors_foundation.sql and 20261122_02_sponsor_catalog_main_30.sql first.';
  end if;
end $guard$;

-- 1. configuration tables (data-driven, owner can tune them later without code) ---------------------------------------------
-- rank = the difficulty ladder used to choose "easier" and "harder". implemented = the game can really evaluate this goal today.
create table if not exists public.sponsor_goal_catalog (
  goal_type text primary key check (goal_type in ('participateTour','finishTour','top50','top10','winStage','anyJersey','winTour','winSeason','promotion','participateWorlds','top3Worlds','winWorlds')),
  rank smallint not null unique,
  repeatable boolean not null,
  implemented boolean not null,
  min_tours smallint not null default 1 check (min_tours >= 0),      -- Tours that must be reachable during the contract
  note text
);
insert into public.sponsor_goal_catalog (goal_type, rank, repeatable, implemented, min_tours, note) values
  ('participateTour', 1, true,  true,  1, null),
  ('finishTour',      2, true,  true,  1, null),
  ('top50',           3, true,  true,  1, null),
  ('top10',           4, true,  true,  1, null),
  ('winStage',        5, true,  true,  1, null),
  ('anyJersey',       6, true,  true,  1, 'every Tour in data/tours.ts has jerseys'),
  ('winTour',         7, true,  true,  1, null),
  ('winSeason',       8, false, false, 1, 'NOT offered: the definition of "winning the season" is not decided'),
  ('promotion',       9, false, false, 1, 'NOT offered: promotion/relegation is not implemented (C-025)'),
  ('participateWorlds',10, false, false, 1, 'NOT offered: World Championships are not implemented (C-021)'),
  ('top3Worlds',     11, false, false, 1, 'NOT offered: World Championships are not implemented'),
  ('winWorlds',      12, false, false, 1, 'NOT offered: World Championships are not implemented')
on conflict (goal_type) do nothing;

-- which ranks of the ladder are "easier" / "harder" in each league (base form). PROPOSAL awaiting owner approval (O-032).
create table if not exists public.sponsor_league_goal_windows (
  league text primary key check (league in ('rookie','amateur','continental','pro','elite')),
  easy_from smallint not null, easy_to smallint not null, hard_from smallint not null, hard_to smallint not null,
  check (easy_from <= easy_to and hard_from <= hard_to and easy_from <= hard_from and easy_to <= hard_to)
);
insert into public.sponsor_league_goal_windows (league, easy_from, easy_to, hard_from, hard_to) values
  ('rookie', 1, 2, 3, 4), ('amateur', 2, 3, 4, 5), ('continental', 2, 3, 4, 6), ('pro', 3, 4, 5, 7), ('elite', 3, 4, 5, 7)
on conflict (league) do nothing;

create table if not exists public.sponsor_generator_settings (
  id boolean primary key default true check (id),
  generator_enabled boolean not null default true,                      -- pause switch
  form_min_tours int not null default 2 check (form_min_tours >= 1),    -- real results are used after this many Tours (owner: after the first two)
  form_high_pct numeric not null default 0.25,                          -- average finishing percentile <= this -> 'high' form (PROPOSAL, O-032)
  form_low_pct numeric not null default 0.75                            -- >= this -> 'low' form (PROPOSAL, O-032)
);
insert into public.sponsor_generator_settings (id) values (true) on conflict (id) do nothing;

-- one row per player: the update period in which the market was last filled (idempotency of the weekly refill)
create table if not exists public.sponsor_player_state (
  player_id uuid primary key references auth.users (id) on delete cascade,
  last_fill_week_key date not null,
  last_fill_at timestamptz not null
);

alter table public.sponsor_offers add column if not exists generator_version text;
alter table public.sponsor_offers add column if not exists generator_tier text;
do $c$ begin
  if not exists (select 1 from pg_constraint where conname = 'sponsor_offers_generator_tier_check') then
    alter table public.sponsor_offers add constraint sponsor_offers_generator_tier_check check (generator_tier is null or generator_tier in ('base','low','high'));
  end if;
end $c$;

alter table public.sponsor_goal_catalog enable row level security;
alter table public.sponsor_league_goal_windows enable row level security;
alter table public.sponsor_generator_settings enable row level security;
alter table public.sponsor_player_state enable row level security;
revoke all on public.sponsor_goal_catalog, public.sponsor_league_goal_windows, public.sponsor_generator_settings, public.sponsor_player_state from public, anon, authenticated;

-- 2. a player sees only the companies of HIS OWN offers and contracts (not the catalogue) ------------------------------------
drop policy if exists sponsor_companies_select on public.sponsor_companies;
drop policy if exists sponsor_companies_select_own on public.sponsor_companies;
create policy sponsor_companies_select_own on public.sponsor_companies for select to authenticated
  using (exists (select 1 from public.sponsor_offers o where o.company_id = sponsor_companies.id and o.player_id = auth.uid())
      or exists (select 1 from public.sponsor_contracts c where c.company_id = sponsor_companies.id and c.player_id = auth.uid()));

-- 3. helpers -------------------------------------------------------------------------------------------------------------------
-- Tours reachable during ANY window of the contract length, counted conservatively: a season has 10 weeks and a player may select at most 3 Tours
-- per season (lib/leagues.ts maxSeasonTours), so a contract of >= 10 weeks always allows >= 3 Tours per 10 weeks; shorter ones are credited 1.
create or replace function public.sponsor_min_reachable_tours(p_weeks int)
returns int language sql immutable as $$ select case when p_weeks >= 10 then 3 * (p_weeks / 10) else 1 end $$;

-- the player's form from REAL results only: 'base' until he has results from >= form_min_tours different Tours.
-- percentile = position / number of recorded results of that Tour. Nothing writes race_results yet, so today everyone is 'base'.
create or replace function public.sponsor_player_form(p_player uuid)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare s public.sponsor_generator_settings; v_tours int; v_avg numeric;
begin
  select * into s from public.sponsor_generator_settings where id;
  with mine as (
    select rr.season_id, rr.tour_id, rr.position::numeric
           / nullif((select count(*) from public.race_results f where f.season_id = rr.season_id and f.tour_id = rr.tour_id), 0) as pct
    from public.race_results rr join public.riders r on r.id = rr.rider_id
    where r.player_id = p_player)
  select count(distinct (season_id, tour_id)), avg(pct) into v_tours, v_avg from mine;
  if v_tours is null or v_tours < s.form_min_tours or v_avg is null then return 'base'; end if;
  if v_avg <= s.form_high_pct then return 'high'; end if;
  if v_avg >= s.form_low_pct then return 'low'; end if;
  return 'base';
end $$;

-- chooses the easier and the harder goal; returns NULLs when fewer than 2 distinct goals are possible (then no offer is made)
create or replace function public.sponsor_pick_goals(p_league text, p_weeks int, p_tier text, p_seed text, out g1 text, out g2 text)
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare w public.sponsor_league_goal_windows; v_shift int := case p_tier when 'high' then 1 when 'low' then -1 else 0 end;
        v_reach int := public.sponsor_min_reachable_tours(p_weeks); v_min int; v_max int; e_rank int;
begin
  select * into w from public.sponsor_league_goal_windows where league = p_league;
  if not found then return; end if;
  select min(rank), max(rank) into v_min, v_max from public.sponsor_goal_catalog c
    where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league);
  if v_min is null or v_min = v_max then return; end if;

  select c.goal_type, c.rank into g1, e_rank from public.sponsor_goal_catalog c
   where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league)
     and c.rank between greatest(v_min, least(v_max, w.easy_from + v_shift)) and greatest(v_min, least(v_max, w.easy_to + v_shift))
   order by md5(p_seed || 'easy' || c.goal_type) limit 1;
  if g1 is null then
    select c.goal_type, c.rank into g1, e_rank from public.sponsor_goal_catalog c
     where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league) order by c.rank limit 1;
  end if;

  select c.goal_type into g2 from public.sponsor_goal_catalog c
   where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league) and c.rank > e_rank
     and c.rank between greatest(v_min, least(v_max, w.hard_from + v_shift)) and greatest(v_min, least(v_max, w.hard_to + v_shift))
   order by md5(p_seed || 'hard' || c.goal_type) limit 1;
  if g2 is null then          -- nothing in the harder window: the next harder possible goal
    select c.goal_type into g2 from public.sponsor_goal_catalog c
     where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league) and c.rank > e_rank order by c.rank limit 1;
  end if;
  if g2 is null then         -- the easy goal was already the hardest one: keep it as the hard goal and take the next easier one as the easy goal
    g2 := g1;
    select c.goal_type into g1 from public.sponsor_goal_catalog c
     where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league) and c.rank < e_rank order by c.rank desc limit 1;
  end if;
end $$;

-- 4. the generator (internal) ------------------------------------------------------------------------------------------------
-- Fills the player's personal MAIN market up to 3 offers. Called (a) at registration, (b) lazily when the player opens /sponsors,
-- (c) by sponsor_weekly_update(). It does something only when the player has no state yet (first fill, at once) or when a new weekly
-- update period (Sunday 00:00 Europe/Bratislava) has started since the last fill. Returns the number of offers created.
create or replace function public.sponsor_generate_offers_internal(p_player uuid, p_now timestamptz default now())
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_key date := public.sponsor_week_key(p_now); v_league text; v_state public.sponsor_player_state; v_enabled boolean;
  v_open int; v_need int; v_last uuid; v_tier text; v_made int := 0; v_eligible int; r record; v_weeks int; v_seed text; v_g1 text; v_g2 text;
begin
  select generator_enabled into v_enabled from public.sponsor_generator_settings where id;
  if not coalesce(v_enabled, false) then return 0; end if;
  select league into v_league from public.profiles where id = p_player for update;       -- serialises concurrent runs for this player
  if v_league is null then return 0; end if;
  select * into v_state from public.sponsor_player_state where player_id = p_player;
  if found and v_state.last_fill_week_key >= v_key then return 0; end if;                -- already filled in this update period

  select count(*) into v_eligible from public.sponsor_companies where kind = 'main' and active and catalog_no is not null;
  if v_eligible = 0 then return 0; end if;                                               -- empty catalogue: change nothing, retry later

  -- weekly step 1: offers whose 21 days are over expire (main offers only; secondary offers are never touched)
  update public.sponsor_offers set status = 'expired', resolved_at = p_now
   where player_id = p_player and kind = 'main' and status = 'open' and expires_at <= p_now;

  select count(*) into v_open from public.sponsor_offers where player_id = p_player and kind = 'main' and status = 'open';
  v_need := greatest(0, 3 - v_open);
  select company_id into v_last from public.sponsor_contracts where player_id = p_player order by signed_at desc, id limit 1;
  v_tier := public.sponsor_player_form(p_player);

  -- weekly step 2: add the missing offers (unexpired ones stay); never the same company twice, never the last signed one
  for r in
    select c.id from public.sponsor_companies c
     where c.kind = 'main' and c.active and c.catalog_no is not null
       and not exists (select 1 from public.sponsor_offers o where o.player_id = p_player and o.company_id = c.id and o.status = 'open')
       and (v_last is null or c.id <> v_last)
     order by md5(p_player::text || v_key::text || c.id::text)
  loop
    exit when v_made >= v_need;
    v_seed := p_player::text || v_key::text || r.id::text;
    v_weeks := case when v_league = 'elite' and get_byte(decode(md5(v_seed || 'len'), 'hex'), 0) % 2 = 1 then 20 else 10 end;
    select g1, g2 into v_g1, v_g2 from public.sponsor_pick_goals(v_league, v_weeks, v_tier, v_seed);
    continue when v_g1 is null or v_g2 is null or v_g1 = v_g2;
    insert into public.sponsor_offers (player_id, company_id, kind, duration_weeks, goal1_type, goal2_type, status, created_at, expires_at, generator_version, generator_tier)
    values (p_player, r.id, 'main', v_weeks, v_g1, v_g2, 'open', p_now, p_now + interval '21 days', 'g1', v_tier);
    v_made := v_made + 1;
  end loop;

  insert into public.sponsor_player_state (player_id, last_fill_week_key, last_fill_at) values (p_player, v_key, p_now)
  on conflict (player_id) do update set last_fill_week_key = excluded.last_fill_week_key, last_fill_at = excluded.last_fill_at;
  return v_made;
end $$;

-- the only generator entry point for players: acts for the CALLER only
create or replace function public.ensure_my_sponsor_offers()
returns int language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  return public.sponsor_generate_offers_internal(auth.uid(), now());
end $$;

-- weekly update for ALL players (internal; for a scheduler — see the note below). Idempotent: players already filled in this period are skipped.
create or replace function public.sponsor_weekly_update(p_now timestamptz default now())
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare r record; v_total int := 0;
begin
  for r in select id from public.profiles loop
    v_total := v_total + public.sponsor_generate_offers_internal(r.id, p_now);
  end loop;
  return v_total;
end $$;

-- registration: the first 3 offers at once. Best effort: a failure here must NEVER break sign-up (the /sponsors page repeats the call).
create or replace function public.sponsor_profile_created() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  begin
    perform public.sponsor_generate_offers_internal(new.id, now());
  exception when others then
    raise warning 'sponsor offers for new profile % failed: %', new.id, sqlerrm;
  end;
  return new;
end $$;
drop trigger if exists sponsor_profile_created_trg on public.profiles;
create trigger sponsor_profile_created_trg after insert on public.profiles for each row execute function public.sponsor_profile_created();

revoke execute on function public.sponsor_min_reachable_tours(int), public.sponsor_player_form(uuid), public.sponsor_pick_goals(text, int, text, text, out text, out text),
  public.sponsor_generate_offers_internal(uuid, timestamptz), public.ensure_my_sponsor_offers(), public.sponsor_weekly_update(timestamptz),
  public.sponsor_profile_created() from public, anon, authenticated;
grant execute on function public.ensure_my_sponsor_offers() to authenticated;

-- ============================================================================
-- SCHEDULER NOTE (NOT CONFIGURED): the project has no scheduler. Today the weekly refill happens LAZILY: the first time a player opens /sponsors after
-- Sunday 00:00 Europe/Bratislava, ensure_my_sponsor_offers() expires his overdue offers and adds the missing ones. That is correct for the player (nobody
-- else can see his market). If you also want it to run without anyone logging in, schedule ONE call after enabling the pg_cron extension (Supabase ->
-- Database -> Extensions), e.g. every hour (the function is idempotent, so the exact minute does not matter):
--     select cron.schedule('sponsor-weekly-update', '5 * * * *', $$select public.sponsor_weekly_update()$$);
-- Do NOT do this before the owner confirms. Until then no scheduler exists and none is claimed.
-- ============================================================================

commit;


-- ======== 20261122_04_sponsor_generator_fixes ========
-- ============================================================================
-- Sponzori — OPRAVA GENERÁTORA (owner 2026-11-22): zákaz duplicitnej firmy u jedného hráča, súbežnosť, ciele podľa skutočného kalendára.
-- Whole file, one transaction, idempotent, additive. Run AFTER 20261122_01, _02 and _03 (it refuses otherwise).
-- Deletes nothing, changes no existing offer/contract/money. NOT RUN in production.
--
--  1. ONE PLAYER, ONE COMPANY (binding): a player never gets an offer from a company he already has a valid (open) offer from, or an ACTIVE
--     contract with (any kind: main or secondary — the check is by company_id, so a later secondary catalogue is covered automatically),
--     or the company of his most recently signed contract (the approved "not twice in a row" rule, interpretation unchanged).
--     The same company may still offer to OTHER players; after a rejection/expiry it is available again (unless a rule above blocks it).
--  2. DATABASE PROTECTION (not only the generator): trigger on sponsor_offers (INSERT) and sponsor_contracts (INSERT) + partial unique indexes,
--     serialised per player with a transaction advisory lock, so concurrent requests cannot create a duplicate. The generator takes the same lock.
--  3. EXISTING DUPLICATES: read-only report sponsor_duplicate_report(); sponsor_fix_duplicate_offers(p_apply) is a DRY RUN by default and, when
--     applied, only sets a conflicting OPEN offer to 'expired' (never deletes, never touches a contract). Both are owner-only (not granted to clients).
--  4. GOALS BY THE REAL CALENDAR: sponsor_reachable_tours() counts the race weeks of the real calendar (public.tour_schedule + the season start,
--     the same data the game uses) that are guaranteed to fall inside the contract whatever day the player signs within the 21-day validity.
--     A goal needing more Tours than that is not offered. If the calendar is not available nothing is generated (and no state is stored, so the
--     next visit retries) — no goal is ever guessed.
-- No refill after a rejection: unchanged (only the Sunday update refills; tested).
-- ============================================================================

-- One transaction: either the whole file is applied or nothing (a failed run leaves no half-state).
begin;

-- ORDER GUARD: this file is OLDER than a migration that is already applied. Running it again would silently put an older version of shared
-- functions back, so it refuses (nothing is changed). Run the sponsor migrations once, in order; only the NEWEST one may be repeated.
do $order$ begin
  if exists (select 1 from pg_trigger where tgname = 'sponsor_offers_company_guard_upd_trg' and not tgisinternal) then
    raise exception '20261122_04 must not be run again: _05 is already applied. Nothing was changed.';
  end if;
end $order$;

do $guard$ begin
  if to_regclass('public.sponsor_player_state') is null or to_regprocedure('public.sponsor_generate_offers_internal(uuid, timestamptz)') is null then
    raise exception 'Run 20261122_01, _02 and _03 first.';
  end if;
  if to_regclass('public.tour_schedule') is null then
    raise exception 'public.tour_schedule (the game calendar) does not exist: the generator needs the real calendar. Nothing was changed.';
  end if;
end $guard$;

-- 1. the real calendar: guaranteed Tour weeks inside a contract ---------------------------------------------------------------
-- A contract signed in week s covers the game weeks s .. s+W-1 (same arithmetic as contract_expiry_at). The player may sign any day of the
-- 21 days the offer is valid, so only weeks that lie after the LATEST possible signing week (registration still possible) and inside the
-- EARLIEST possible contract are guaranteed. Several Tours in the same week count once (a rider enters only one of them).
-- The season start is read from public.game_season_one_start() when that exists, else the project constant 2026-08-17 (apps/web/src/lib/calendar/season.ts).
create or replace function public.sponsor_reachable_tours(p_now timestamptz, p_weeks int)
returns int language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_start date; v_w_now int; v_w_latest int; v_first int; v_last int; v_n int;
begin
  if to_regclass('public.tour_schedule') is null or p_weeks is null or p_weeks < 1 then return 0; end if;
  if to_regprocedure('public.game_season_one_start()') is not null then execute 'select public.game_season_one_start()' into v_start; end if;
  v_start := coalesce(v_start, date '2026-08-17');
  v_w_now    := greatest(0, (p_now at time zone 'utc')::date - v_start) / 7;
  v_w_latest := greatest(0, ((p_now + interval '21 days') at time zone 'utc')::date - v_start) / 7;
  v_first := v_w_latest + 1;
  v_last  := v_w_now + p_weeks - 1;
  if v_last < v_first then return 0; end if;
  select count(*) into v_n from generate_series(v_first, v_last) k
   where exists (select 1 from public.tour_schedule s where s.week_number = (k % 10) + 1);
  return v_n;
end $$;

-- the goal picker now receives the REAL number of reachable Tour weeks (it used to receive the contract length and estimate)
drop function if exists public.sponsor_pick_goals(text, int, text, text);
create function public.sponsor_pick_goals(p_league text, p_reach_tours int, p_tier text, p_seed text, out g1 text, out g2 text)
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare w public.sponsor_league_goal_windows; v_shift int := case p_tier when 'high' then 1 when 'low' then -1 else 0 end;
        v_reach int := coalesce(p_reach_tours, 0); v_min int; v_max int; e_rank int;
begin
  select * into w from public.sponsor_league_goal_windows where league = p_league;
  if not found then return; end if;
  select min(rank), max(rank) into v_min, v_max from public.sponsor_goal_catalog c
    where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league);
  if v_min is null or v_min = v_max then return; end if;

  select c.goal_type, c.rank into g1, e_rank from public.sponsor_goal_catalog c
   where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league)
     and c.rank between greatest(v_min, least(v_max, w.easy_from + v_shift)) and greatest(v_min, least(v_max, w.easy_to + v_shift))
   order by md5(p_seed || 'easy' || c.goal_type) limit 1;
  if g1 is null then
    select c.goal_type, c.rank into g1, e_rank from public.sponsor_goal_catalog c
     where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league) order by c.rank limit 1;
  end if;

  select c.goal_type into g2 from public.sponsor_goal_catalog c
   where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league) and c.rank > e_rank
     and c.rank between greatest(v_min, least(v_max, w.hard_from + v_shift)) and greatest(v_min, least(v_max, w.hard_to + v_shift))
   order by md5(p_seed || 'hard' || c.goal_type) limit 1;
  if g2 is null then
    select c.goal_type into g2 from public.sponsor_goal_catalog c
     where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league) and c.rank > e_rank order by c.rank limit 1;
  end if;
  if g2 is null then
    g2 := g1;
    select c.goal_type into g1 from public.sponsor_goal_catalog c
     where c.implemented and c.min_tours <= v_reach and public.sponsor_goal_allowed(c.goal_type, p_league) and c.rank < e_rank order by c.rank desc limit 1;
  end if;
end $$;

-- 2. database guards: one company per player (valid offer / active contract / last signed) ----------------------------------------
create or replace function public.sponsor_player_lock(p_player uuid) returns void
language sql as $$ select pg_advisory_xact_lock(hashtextextended('sponsor_player:' || p_player::text, 0)) $$;

create or replace function public.sponsor_offer_company_guard() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_last uuid;
begin
  if new.status <> 'open' then return new; end if;
  perform public.sponsor_player_lock(new.player_id);                       -- concurrent offers/contracts of ONE player queue here
  if exists (select 1 from public.sponsor_offers o where o.player_id = new.player_id and o.company_id = new.company_id and o.status = 'open' and o.id <> new.id) then
    raise exception 'sponsor_company_already_offered' using errcode = '23505';
  end if;
  if exists (select 1 from public.sponsor_contracts c where c.player_id = new.player_id and c.company_id = new.company_id and c.status = 'active') then
    raise exception 'sponsor_company_has_active_contract' using errcode = '23505';
  end if;
  select company_id into v_last from public.sponsor_contracts where player_id = new.player_id order by signed_at desc, id limit 1;
  if v_last is not null and v_last = new.company_id then
    raise exception 'sponsor_same_company_twice' using errcode = '23505';
  end if;
  return new;
end $$;
drop trigger if exists sponsor_offers_company_guard_trg on public.sponsor_offers;
create trigger sponsor_offers_company_guard_trg before insert on public.sponsor_offers for each row execute function public.sponsor_offer_company_guard();

create or replace function public.sponsor_contract_company_guard() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.status <> 'active' then return new; end if;
  perform public.sponsor_player_lock(new.player_id);
  if exists (select 1 from public.sponsor_contracts c where c.player_id = new.player_id and c.company_id = new.company_id and c.status = 'active' and c.id <> new.id) then
    raise exception 'sponsor_company_has_active_contract' using errcode = '23505';
  end if;
  -- any OTHER valid offer of the same firm (the offer being signed is new.offer_id): the pair "contract + offer of one firm" must never exist
  if exists (select 1 from public.sponsor_offers o where o.player_id = new.player_id and o.company_id = new.company_id and o.status = 'open' and o.id <> new.offer_id) then
    raise exception 'sponsor_company_already_offered' using errcode = '23505';
  end if;
  return new;
end $$;
drop trigger if exists sponsor_contracts_company_guard_trg on public.sponsor_contracts;
create trigger sponsor_contracts_company_guard_trg before insert on public.sponsor_contracts for each row execute function public.sponsor_contract_company_guard();

revoke execute on function public.sponsor_player_lock(uuid), public.sponsor_offer_company_guard(), public.sponsor_contract_company_guard(),
  public.sponsor_reachable_tours(timestamptz, int), public.sponsor_pick_goals(text, int, text, text, out text, out text) from public, anon, authenticated;

-- belt and braces: a unique index for active contracts. Created only when NO duplicate exists yet (otherwise the trigger still protects new rows
-- and sponsor_duplicate_report() lists the old ones; nothing is deleted and this file does not fail).
do $idx$ begin
  if exists (select 1 from public.sponsor_contracts where status = 'active' group by player_id, company_id having count(*) > 1) then
    raise warning 'sponsor_contracts has duplicate ACTIVE contracts of one company for one player: unique index NOT created; run select * from public.sponsor_duplicate_report();';
  else
    create unique index if not exists sponsor_contracts_one_active_per_company on public.sponsor_contracts (player_id, company_id) where status = 'active';
  end if;
end $idx$;

-- 3. existing duplicates: read-only report + dry-run fixer (owner only) --------------------------------------------------------
create or replace function public.sponsor_duplicate_report()
returns table (issue text, player_id uuid, company_id uuid, company_name text, offer_id uuid, contract_id uuid)
language sql stable security definer set search_path = public, pg_temp as $$
  select 'open_offer_and_active_contract', o.player_id, o.company_id, co.name, o.id, k.id
    from public.sponsor_offers o join public.sponsor_contracts k on k.player_id = o.player_id and k.company_id = o.company_id and k.status = 'active'
    join public.sponsor_companies co on co.id = o.company_id where o.status = 'open'
  union all
  select 'two_open_offers_same_company', o.player_id, o.company_id, co.name, o.id, null::uuid
    from public.sponsor_offers o join public.sponsor_companies co on co.id = o.company_id
   where o.status = 'open' and exists (select 1 from public.sponsor_offers x where x.player_id = o.player_id and x.company_id = o.company_id and x.status = 'open' and x.id <> o.id)
  union all
  select 'two_active_contracts_same_company', k.player_id, k.company_id, co.name, null::uuid, k.id
    from public.sponsor_contracts k join public.sponsor_companies co on co.id = k.company_id
   where k.status = 'active' and exists (select 1 from public.sponsor_contracts x where x.player_id = k.player_id and x.company_id = k.company_id and x.status = 'active' and x.id <> k.id)
  order by 1, 2, 4
$$;

-- p_apply = false (default): only lists. p_apply = true: sets the conflicting OPEN OFFER to 'expired' (history kept). Contracts are never touched:
-- two active contracts of one company must be reviewed by the owner by hand.
create or replace function public.sponsor_fix_duplicate_offers(p_apply boolean default false)
returns table (action text, player_id uuid, company_name text, offer_id uuid)
language plpgsql security definer set search_path = public, pg_temp as $$
declare r record;
begin
  for r in select * from public.sponsor_duplicate_report() d where d.issue = 'open_offer_and_active_contract' loop
    if p_apply then update public.sponsor_offers set status = 'expired', resolved_at = now() where id = r.offer_id and status = 'open'; end if;
    action := case when p_apply then 'expired' else 'would_expire' end; player_id := r.player_id; company_name := r.company_name; offer_id := r.offer_id;
    return next;
  end loop;
end $$;
revoke execute on function public.sponsor_duplicate_report(), public.sponsor_fix_duplicate_offers(boolean) from public, anon, authenticated;

-- 4. the generator, now with: per-player lock, ALL active contracts excluded, real calendar --------------------------------------
create or replace function public.sponsor_generate_offers_internal(p_player uuid, p_now timestamptz default now())
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_key date := public.sponsor_week_key(p_now); v_league text; v_state public.sponsor_player_state; v_enabled boolean;
  v_open int; v_need int; v_last uuid; v_tier text; v_made int := 0; v_eligible int; r record; v_weeks int; v_seed text; v_g1 text; v_g2 text; v_reach int;
begin
  select generator_enabled into v_enabled from public.sponsor_generator_settings where id;
  if not coalesce(v_enabled, false) then return 0; end if;
  perform public.sponsor_player_lock(p_player);                                         -- same lock the database guards use: concurrent runs queue here
  select league into v_league from public.profiles where id = p_player for update;
  if v_league is null then return 0; end if;
  select * into v_state from public.sponsor_player_state where player_id = p_player;     -- read AFTER the lock: a queued run sees the first run's state
  if found and v_state.last_fill_week_key >= v_key then return 0; end if;

  select count(*) into v_eligible from public.sponsor_companies where kind = 'main' and active and catalog_no is not null;
  if v_eligible = 0 then return 0; end if;
  -- real calendar: no Tour guaranteed inside a 10-week contract (or no calendar at all) -> nothing is generated and NO state is stored (retry on the next call)
  if public.sponsor_reachable_tours(p_now, 10) = 0 then return 0; end if;

  update public.sponsor_offers set status = 'expired', resolved_at = p_now
   where player_id = p_player and kind = 'main' and status = 'open' and expires_at <= p_now;

  select count(*) into v_open from public.sponsor_offers where player_id = p_player and kind = 'main' and status = 'open';
  v_need := greatest(0, 3 - v_open);
  select company_id into v_last from public.sponsor_contracts where player_id = p_player order by signed_at desc, id limit 1;
  v_tier := public.sponsor_player_form(p_player);

  for r in
    select c.id from public.sponsor_companies c
     where c.kind = 'main' and c.active and c.catalog_no is not null
       and not exists (select 1 from public.sponsor_offers o where o.player_id = p_player and o.company_id = c.id and o.status = 'open')          -- valid offer (any kind)
       and not exists (select 1 from public.sponsor_contracts k where k.player_id = p_player and k.company_id = c.id and k.status = 'active')    -- active contract
       and (v_last is null or c.id <> v_last)                                                                                                   -- not twice in a row
     order by md5(p_player::text || v_key::text || c.id::text)
  loop
    exit when v_made >= v_need;
    v_seed := p_player::text || v_key::text || r.id::text;
    v_weeks := case when v_league = 'elite' and get_byte(decode(md5(v_seed || 'len'), 'hex'), 0) % 2 = 1 then 20 else 10 end;
    v_reach := public.sponsor_reachable_tours(p_now, v_weeks);
    select g1, g2 into v_g1, v_g2 from public.sponsor_pick_goals(v_league, v_reach, v_tier, v_seed);
    continue when v_g1 is null or v_g2 is null or v_g1 = v_g2;
    insert into public.sponsor_offers (player_id, company_id, kind, duration_weeks, goal1_type, goal2_type, status, created_at, expires_at, generator_version, generator_tier)
    values (p_player, r.id, 'main', v_weeks, v_g1, v_g2, 'open', p_now, p_now + interval '21 days', 'g2', v_tier);
    v_made := v_made + 1;
  end loop;

  insert into public.sponsor_player_state (player_id, last_fill_week_key, last_fill_at) values (p_player, v_key, p_now)
  on conflict (player_id) do update set last_fill_week_key = excluded.last_fill_week_key, last_fill_at = excluded.last_fill_at;
  return v_made;
end $$;
revoke execute on function public.sponsor_generate_offers_internal(uuid, timestamptz) from public, anon, authenticated;

commit;


-- ======== 20261122_05_sponsor_update_guards ========
-- ============================================================================
-- Sponzori — OCHRANA PRI UPDATE (owner 2026-11-22). Whole file, one transaction, idempotent, additive. Run AFTER 20261122_01 .. _04 (refuses otherwise).
-- Deletes nothing, changes no row. NOT RUN in production.
--
-- _04 guarded INSERT only. This closes the UPDATE side so the "one company per player" rule cannot be bypassed later by changing the firm, the player
-- or the status of an offer or contract:
--   offers    : when an offer becomes/is 'open' and its player, company or status changes  -> same checks as at INSERT
--               (no second valid offer of the firm, no offer of a firm with an ACTIVE contract, not the last signed firm)
--   contracts : when a contract becomes/is 'active' and its player, company or status changes (e.g. ended -> active)
--               -> no second active contract of the firm for the player, no other valid offer of that firm
--   (the player/company/terms of a contract were already immutable since _01; this also covers status changes.)
-- Everything is serialised per player by the same advisory lock as in _04, so concurrent updates/inserts queue instead of racing.
-- Ordinary operations are NOT affected: rejecting, expiring, ending a contract never pass through the guard (the trigger fires only when the row
-- is or becomes open/active), and unrelated updates of a legacy row are not blocked.
-- ============================================================================

-- One transaction: either the whole file is applied or nothing (a failed run leaves no half-state).
begin;

do $guard$ begin
  if to_regprocedure('public.sponsor_offer_company_guard()') is null or to_regprocedure('public.sponsor_contract_company_guard()') is null
     or to_regprocedure('public.sponsor_reachable_tours(timestamptz, integer)') is null then
    raise exception 'Run 20261122_01, _02, _03 and _04 first. Nothing was changed.';
  end if;
end $guard$;

drop trigger if exists sponsor_offers_company_guard_upd_trg on public.sponsor_offers;
create trigger sponsor_offers_company_guard_upd_trg before update on public.sponsor_offers for each row
  when (new.status = 'open' and (old.status is distinct from new.status or old.player_id is distinct from new.player_id or old.company_id is distinct from new.company_id))
  execute function public.sponsor_offer_company_guard();

drop trigger if exists sponsor_contracts_company_guard_upd_trg on public.sponsor_contracts;
create trigger sponsor_contracts_company_guard_upd_trg before update on public.sponsor_contracts for each row
  when (new.status = 'active' and (old.status is distinct from new.status or old.player_id is distinct from new.player_id or old.company_id is distinct from new.company_id))
  execute function public.sponsor_contract_company_guard();

commit;


-- ======== 20261122_06_sponsor_secondary ========
-- ============================================================================
-- Sponzori — VEDĽAJŠÍ SPONZORI (owner 2026-11-22). Whole file, one transaction, idempotent, additive.
-- Run ONCE, AFTER 20261122_01 .. _05 (they are already applied in production: do NOT run them again). NOT RUN yet.
--
--  1. CATALOGUE: the 50 approved fictional SECONDARY sponsors (sponsor_companies.kind = 'secondary', catalog_no 1..50) next to the 30 main ones
--     = 80 companies. Re-running creates no duplicate (unique name, ON CONFLICT DO NOTHING) and ends with a self-check (exactly 30 main + 50 secondary).
--  2. GENERATOR: the existing server-side generator now fills TWO personal markets per player: up to 3 MAIN and up to 3 SECONDARY offers (max 6).
--     Same rules for both: one company per player (a valid offer of ANY kind / an active contract of ANY kind / the last signed company are excluded;
--     the database guards from _04/_05 already work by company_id, so they cover secondary offers at INSERT and UPDATE and under concurrency),
--     exactly 21 days of validity, no money, 2 different goals (easier / harder), nothing is created without suitable goals.
--     A secondary contract is always 5 game weeks (sponsor_duration_allowed) and its goals are judged against the REAL calendar of THOSE 5 weeks:
--     sponsor_reachable_tours_min() = the number of race weeks (tour_schedule) that the contract is GUARANTEED to contain after the signing week,
--     taken as the MINIMUM over every possible signing week inside the 21 days of validity. (The main-offer function from _04 is left untouched.)
--  3. PER-KIND STATE: sponsor_player_state gets secondary_fill_week_key/at. A player who already has his main offers (state from _03) has no
--     secondary key yet, so his FIRST visit of /sponsors after this migration fills the 3 secondary offers ONCE and immediately; his main offers are not
--     touched (the main part is skipped: its period key is already current). From then on the secondary market follows the same rule as the main one:
--     a rejected/expired offer is replaced at the next update period = Sunday 00:00 Europe/Bratislava, never at once. A new player gets 3 + 3 at registration.
--  4. LOG: when fewer offers than needed can be made, the reason is stored (sponsor_generator_log, closed to players, one row per player/kind/period/reason).
-- NOT DONE ON PURPOSE: no money, no signing, no payout, no early termination, no scheduler (the weekly refill is still lazy: first visit after Sunday 00:00).
-- Changes no existing offer, contract, rider or money. Deletes nothing.
-- ============================================================================

-- One transaction: either the whole file is applied or nothing (a failed run leaves no half-state).
begin;

do $guard$ begin
  if to_regprocedure('public.sponsor_reachable_tours(timestamptz, integer)') is null
     or not exists (select 1 from pg_trigger where tgname = 'sponsor_offers_company_guard_upd_trg' and not tgisinternal)
     or to_regclass('public.sponsor_player_state') is null then
    raise exception 'Run 20261122_01 .. _05 first (they must already be applied). Nothing was changed.';
  end if;
end $guard$;

-- 1. the approved catalogue of SECONDARY sponsors (order = the approved list) ------------------------------------------------------
insert into public.sponsor_companies (name, kind, catalog_no)
select n, 'secondary', o from unnest(array[
  'Velora Nutrition','Endriva Fuel','Nutrexia Sport','Proventa Hydration','Carbion Energy','Hydrava','Peakora Nutrition','Vitanex Sport','Geltrix','Revora Recovery',
  'Aerion Helmets','Veltrix Apparel','Gripora','Pedalix','Carbonex Components','Optivelo','Rovenna Sportswear','Spinora','Vexaro Gear','Lumetra Lights',
  'Nexbit Digital','Trackora Systems','Pulsion Tech','DataVelo','Synexis Mobile','Velometric','Optaris Electronics','Cloudvanta','Nexaro Devices','Chronexa',
  'Montiva Hotels','Traveon','Alpiora Resorts','Routevia Travel','Velmont Coffee','Frutella Foods','Granovia','Naturivo','Aquenor Water','Bravento Foods',
  'Transvex Express','Moventra Logistics','Packora','Urbanexa','Servion Auto','Finora Pay','Insurevia','Noventra Media','Printora Studio','EcoVantis'
]) with ordinality as t(n, o)
on conflict (name) do nothing;

-- a re-run (or a name that already existed) still gets its catalogue number, without touching anything else
update public.sponsor_companies c set catalog_no = t.o
from unnest(array[
  'Velora Nutrition','Endriva Fuel','Nutrexia Sport','Proventa Hydration','Carbion Energy','Hydrava','Peakora Nutrition','Vitanex Sport','Geltrix','Revora Recovery',
  'Aerion Helmets','Veltrix Apparel','Gripora','Pedalix','Carbonex Components','Optivelo','Rovenna Sportswear','Spinora','Vexaro Gear','Lumetra Lights',
  'Nexbit Digital','Trackora Systems','Pulsion Tech','DataVelo','Synexis Mobile','Velometric','Optaris Electronics','Cloudvanta','Nexaro Devices','Chronexa',
  'Montiva Hotels','Traveon','Alpiora Resorts','Routevia Travel','Velmont Coffee','Frutella Foods','Granovia','Naturivo','Aquenor Water','Bravento Foods',
  'Transvex Express','Moventra Logistics','Packora','Urbanexa','Servion Auto','Finora Pay','Insurevia','Noventra Media','Printora Studio','EcoVantis'
]) with ordinality as t(n, o)
where c.name = t.n and c.catalog_no is null and c.kind = 'secondary';

do $v$ declare v_s int; v_m int; v_all int; begin
  select count(*) into v_s from public.sponsor_companies where kind = 'secondary' and catalog_no between 1 and 50 and active;
  select count(*) into v_m from public.sponsor_companies where kind = 'main' and catalog_no between 1 and 30 and active;
  select count(*) into v_all from public.sponsor_companies where catalog_no is not null;
  if v_s <> 50 then raise exception 'sponsor catalogue check failed: expected 50 secondary sponsors, found %', v_s; end if;
  if v_m <> 30 then raise exception 'sponsor catalogue check failed: expected 30 main sponsors, found %', v_m; end if;
  if v_all <> 80 then raise exception 'sponsor catalogue check failed: expected 80 numbered companies, found %', v_all; end if;
end $v$;

-- 2. per-kind state + the log ----------------------------------------------------------------------------------------------------------------
alter table public.sponsor_player_state alter column last_fill_week_key drop not null;
alter table public.sponsor_player_state alter column last_fill_at drop not null;
alter table public.sponsor_player_state add column if not exists secondary_fill_week_key date;
alter table public.sponsor_player_state add column if not exists secondary_fill_at timestamptz;

create table if not exists public.sponsor_generator_log (
  id bigint generated always as identity primary key,
  player_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('main', 'secondary')),
  week_key date not null,
  reason text not null check (reason in ('no_catalogue', 'no_race_weeks_in_contract', 'fewer_offers_than_needed')),
  needed int not null,
  made int not null,
  created_at timestamptz not null default now(),
  unique (player_id, kind, week_key, reason)
);
alter table public.sponsor_generator_log enable row level security;
revoke all on public.sponsor_generator_log from public, anon, authenticated;

-- 3. calendar: race weeks a contract of p_weeks weeks is guaranteed to contain, whatever week the player signs in -----------------
-- Signing week s lies between the week of p_now and the week of p_now + 21 days; the contract covers game weeks s .. s+p_weeks-1; only weeks AFTER
-- the signing week count (registration still possible); several Tours in one week count once. Result = the minimum over all possible s.
create or replace function public.sponsor_reachable_tours_min(p_now timestamptz, p_weeks int)
returns int language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_start date; v_w_now int; v_w_latest int; v_min int;
begin
  if to_regclass('public.tour_schedule') is null or p_weeks is null or p_weeks < 2 then return 0; end if;
  if to_regprocedure('public.game_season_one_start()') is not null then execute 'select public.game_season_one_start()' into v_start; end if;
  v_start := coalesce(v_start, date '2026-08-17');
  v_w_now    := greatest(0, (p_now at time zone 'utc')::date - v_start) / 7;
  v_w_latest := greatest(0, ((p_now + interval '21 days') at time zone 'utc')::date - v_start) / 7;
  select min(c) into v_min from (
    select (select count(*) from generate_series(s + 1, s + p_weeks - 1) k
             where exists (select 1 from public.tour_schedule t where t.week_number = (k % 10) + 1)) as c
    from generate_series(v_w_now, v_w_latest) s) z;
  return coalesce(v_min, 0);
end $$;

-- 4. the generator, one kind at a time ------------------------------------------------------------------------------------------------------
-- p_kind 'main' behaves EXACTLY as the generator of _04 (same selection, same goals, same calendar function); 'secondary' uses 5-week contracts and the
-- calendar function above. Returns made (offers created) and store (true = the period of this kind counts as handled; false = nothing could be judged
-- yet, e.g. no calendar or no catalogue, so the next call retries).
create or replace function public.sponsor_fill_kind_internal(p_player uuid, p_kind text, p_league text, p_tier text, p_last uuid, p_now timestamptz, p_key date,
                                                             out made int, out store boolean)
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_eligible int; v_reach int; v_open int; v_need int; r record; v_weeks int; v_seed text; v_g1 text; v_g2 text; v_ver text := case p_kind when 'main' then 'g2' else 'g3' end;
begin
  made := 0; store := false;
  select count(*) into v_eligible from public.sponsor_companies where kind = p_kind and active and catalog_no is not null;
  if v_eligible = 0 then
    insert into public.sponsor_generator_log (player_id, kind, week_key, reason, needed, made) values (p_player, p_kind, p_key, 'no_catalogue', 3, 0) on conflict do nothing;
    return;
  end if;
  v_reach := case p_kind when 'main' then public.sponsor_reachable_tours(p_now, 10) else public.sponsor_reachable_tours_min(p_now, 5) end;
  if v_reach = 0 then
    insert into public.sponsor_generator_log (player_id, kind, week_key, reason, needed, made) values (p_player, p_kind, p_key, 'no_race_weeks_in_contract', 3, 0) on conflict do nothing;
    return;
  end if;

  update public.sponsor_offers set status = 'expired', resolved_at = p_now
   where player_id = p_player and kind = p_kind and status = 'open' and expires_at <= p_now;
  select count(*) into v_open from public.sponsor_offers where player_id = p_player and kind = p_kind and status = 'open';
  v_need := greatest(0, 3 - v_open);

  for r in
    select c.id from public.sponsor_companies c
     where c.kind = p_kind and c.active and c.catalog_no is not null
       and not exists (select 1 from public.sponsor_offers o where o.player_id = p_player and o.company_id = c.id and o.status = 'open')          -- valid offer (any kind)
       and not exists (select 1 from public.sponsor_contracts k where k.player_id = p_player and k.company_id = c.id and k.status = 'active')    -- active contract (any kind)
       and (p_last is null or c.id <> p_last)                                                                                                   -- not twice in a row
     order by md5(p_player::text || p_key::text || c.id::text)
  loop
    exit when made >= v_need;
    v_seed := p_player::text || p_key::text || r.id::text;
    if p_kind = 'main' then
      v_weeks := case when p_league = 'elite' and get_byte(decode(md5(v_seed || 'len'), 'hex'), 0) % 2 = 1 then 20 else 10 end;
      v_reach := public.sponsor_reachable_tours(p_now, v_weeks);
    else
      v_weeks := 5;
      v_reach := public.sponsor_reachable_tours_min(p_now, 5);
    end if;
    select g1, g2 into v_g1, v_g2 from public.sponsor_pick_goals(p_league, v_reach, p_tier, v_seed);
    continue when v_g1 is null or v_g2 is null or v_g1 = v_g2;
    insert into public.sponsor_offers (player_id, company_id, kind, duration_weeks, goal1_type, goal2_type, status, created_at, expires_at, generator_version, generator_tier)
    values (p_player, r.id, p_kind, v_weeks, v_g1, v_g2, 'open', p_now, p_now + interval '21 days', v_ver, p_tier);
    made := made + 1;
  end loop;

  if made < v_need then
    insert into public.sponsor_generator_log (player_id, kind, week_key, reason, needed, made) values (p_player, p_kind, p_key, 'fewer_offers_than_needed', v_need, made) on conflict do nothing;
  end if;
  store := true;
end $$;

-- the entry point keeps its name and signature (ensure_my_sponsor_offers, the weekly update and the registration trigger call it unchanged)
create or replace function public.sponsor_generate_offers_internal(p_player uuid, p_now timestamptz default now())
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_key date := public.sponsor_week_key(p_now); v_league text; v_state public.sponsor_player_state; v_found boolean; v_enabled boolean;
  v_do_main boolean; v_do_sec boolean; v_tier text; v_last uuid; v_made int := 0; v_n int; v_main_store boolean := false; v_sec_store boolean := false;
begin
  select generator_enabled into v_enabled from public.sponsor_generator_settings where id;
  if not coalesce(v_enabled, false) then return 0; end if;
  perform public.sponsor_player_lock(p_player);                                         -- same lock the database guards use: concurrent runs queue here
  select league into v_league from public.profiles where id = p_player for update;
  if v_league is null then return 0; end if;
  select * into v_state from public.sponsor_player_state where player_id = p_player;     -- read AFTER the lock
  v_found := found;
  -- main: its own period key (unchanged meaning). secondary: its own key; a missing key = the one-time first fill, which does not touch the main market.
  v_do_main := not v_found or v_state.last_fill_week_key is null or v_state.last_fill_week_key < v_key;
  v_do_sec  := not v_found or v_state.secondary_fill_week_key is null or v_state.secondary_fill_week_key < v_key;
  if not v_do_main and not v_do_sec then return 0; end if;

  v_tier := public.sponsor_player_form(p_player);
  select company_id into v_last from public.sponsor_contracts where player_id = p_player order by signed_at desc, id limit 1;

  if v_do_main then select f.made, f.store into v_n, v_main_store from public.sponsor_fill_kind_internal(p_player, 'main', v_league, v_tier, v_last, p_now, v_key) f; v_made := v_made + v_n; end if;
  if v_do_sec  then select f.made, f.store into v_n, v_sec_store from public.sponsor_fill_kind_internal(p_player, 'secondary', v_league, v_tier, v_last, p_now, v_key) f; v_made := v_made + v_n; end if;

  if v_main_store or v_sec_store then
    insert into public.sponsor_player_state (player_id) values (p_player) on conflict (player_id) do nothing;
    if v_main_store then update public.sponsor_player_state set last_fill_week_key = v_key, last_fill_at = p_now where player_id = p_player; end if;
    if v_sec_store then update public.sponsor_player_state set secondary_fill_week_key = v_key, secondary_fill_at = p_now where player_id = p_player; end if;
  end if;
  return v_made;
end $$;

revoke execute on function public.sponsor_reachable_tours_min(timestamptz, int), public.sponsor_fill_kind_internal(uuid, text, text, text, uuid, timestamptz, date, out int, out boolean),
  public.sponsor_generate_offers_internal(uuid, timestamptz) from public, anon, authenticated;

commit;


-- ======== 20261130_01_facility_scale_15 ========
-- ============================================================================
-- Zázemie 1–15 (Mládežnícka akadémia, etapa 1). NOT RUN on production. Whole file = ONE transaction, idempotent, additive.
--
--  1. SCALE: every building level moves from 1..5 to 1..15. Existing levels are multiplied by 3 EXACTLY ONCE (1->3, 2->6, 3->9, 4->12, 5->15);
--     a marker row (facility_scale_migration) makes a second run change nothing. A new manager starts at 1 (column default), as does the new academy.
--  2. LEAGUE CAPS: Rookie 3, Amateur 6, Continental 9, Pro 12, Elite 15 (facility_league_cap). Effective level = min(built, cap), as before.
--  3. TEAM CENTER RULE: the other buildings may be at most Team Center + 3 (the old "+1" on the old scale, owner O-A3).
--  4. EFFECTS ARE NOT MULTIPLIED (owner O-A1, temporary): every EXISTING effect (training / recovery / technical / scouting / team capacity) is read
--     through facility_effect_level(level) = max(1, level / 3 (integer division)), so at the migrated levels 3/6/9/12/15 each effect is EXACTLY what it
--     was at the old 1..5. The two live training functions are patched in place (see section 6). Final bonuses = a separate facility design.
--  5. UPGRADES ARE BLOCKED until the economy exists (owner O-A5): facility_settings.upgrades_enabled = false. Admin users are not blocked (testing).
--  6. ACADEMY: new building column player_facilities.academy_level (1..15, default 1). Not available in Rookie. It has NO influence on anything yet.
--  7. HOOK: upgrade_facility() first calls process_manager_events_before_change(manager). It is a no-op here; the academy migration replaces it, so
--     missed academy trainings are processed BEFORE a level changes and never earn a bonus from a later upgrade.
-- Nothing is deleted. No price, no money. Rollback: supabase/diagnostics/academy/ROLLBACK_facility_scale_15.sql
-- ============================================================================
begin;

do $guard$ begin
  if to_regclass('public.player_facilities') is null or to_regprocedure('public.upgrade_facility(text)') is null
     or to_regprocedure('public.apply_development_plan_v2(uuid)') is null or to_regprocedure('public.apply_training_plan_internal(uuid)') is null then
    raise exception 'Facilities / training functions are missing: run the earlier migrations first. Nothing was changed.';
  end if;
end $guard$;

lock table public.player_facilities in share row exclusive mode;

-- ---- 1. marker + settings ---------------------------------------------------------------------------------
create table if not exists public.facility_scale_migration (
  id         boolean primary key default true check (id),
  scale_from int  not null,
  scale_to   int  not null,
  applied_at timestamptz not null default now()
);
alter table public.facility_scale_migration enable row level security;
revoke all on public.facility_scale_migration from public, anon, authenticated;

create table if not exists public.facility_settings (
  id               boolean primary key default true check (id),
  upgrades_enabled boolean not null default false,
  changed_at       timestamptz not null default now()
);
insert into public.facility_settings (id) values (true) on conflict (id) do nothing;
alter table public.facility_settings enable row level security;
revoke all on public.facility_settings from public, anon, authenticated;

create or replace function public.facility_upgrades_enabled()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select upgrades_enabled from public.facility_settings where id), false);
$$;
revoke all on function public.facility_upgrades_enabled() from public, anon;
grant execute on function public.facility_upgrades_enabled() to authenticated;

-- ---- 2. pure helpers (mirrored by lib/leagues.ts maxFacilityLevel() and lib/facilities/config.ts effectLevelOf()) --
create or replace function public.facility_league_cap(p_league text)
returns int language sql immutable as $$
  select case coalesce(p_league, 'rookie')
    when 'rookie' then 3 when 'amateur' then 6 when 'continental' then 9 when 'pro' then 12 when 'elite' then 15 else 3 end;
$$;
grant execute on function public.facility_league_cap(text) to authenticated;

create or replace function public.facility_effect_level(p_level int)
returns int language sql immutable as $$
  select least(5, greatest(1, coalesce(p_level, 1) / 3));
$$;
grant execute on function public.facility_effect_level(int) to authenticated;

-- ---- 3. columns, constraints, the ONE-TIME multiplication ----------------------------------------------------------
alter table public.player_facilities add column if not exists academy_level int not null default 1;

do $c$ declare r record; begin
  for r in select conname from pg_constraint
            where conrelid = 'public.player_facilities'::regclass and contype = 'c' and pg_get_constraintdef(oid) ~ '_level <= 5\)'
  loop execute format('alter table public.player_facilities drop constraint %I', r.conname); end loop;
end $c$;

do $m$ begin
  if not exists (select 1 from public.facility_scale_migration) then
    update public.player_facilities set
      training_level = training_level * 3, recovery_level = recovery_level * 3, scouting_level = scouting_level * 3,
      technical_level = technical_level * 3, team_center_level = team_center_level * 3, updated_at = now();
    insert into public.facility_scale_migration (id, scale_from, scale_to) values (true, 5, 15);
  end if;
end $m$;

do $k$ begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.player_facilities'::regclass and conname = 'player_facilities_levels_1_15') then
    alter table public.player_facilities add constraint player_facilities_levels_1_15 check (
      training_level between 1 and 15 and recovery_level between 1 and 15 and scouting_level between 1 and 15
      and technical_level between 1 and 15 and team_center_level between 1 and 15 and academy_level between 1 and 15);
  end if;
end $k$;

-- ---- 4. the hook (a no-op placeholder; migration 20261130_03 replaces it with the real one) -----------------------------
-- It is created ONLY when it does not exist yet. Re-running this file after migration 03 must NEVER put the empty version back over the working one.
do $hook$ begin
  if to_regprocedure('public.process_manager_events_before_change(uuid)') is null then
    execute $f$
      create function public.process_manager_events_before_change(p_manager uuid)
      returns void language plpgsql security definer set search_path = public as $b$
      begin
        return;
      end;
      $b$
    $f$;
    revoke all on function public.process_manager_events_before_change(uuid) from public, anon, authenticated;
  end if;
end $hook$;

-- ---- 5. upgrade_facility(): new scale, new caps, +3 rule, blocked until the economy exists ---------------------------
create or replace function public.upgrade_facility(p_facility text)
returns public.player_facilities
language plpgsql
security definer set search_path = public
as $$
declare
  v_player_id  uuid := auth.uid();
  v_is_admin   boolean;
  v_league     text;
  v_league_cap int;
  v_row        public.player_facilities;
  v_current    int;
  v_cap        int;
  v_new_row    public.player_facilities;
begin
  if v_player_id is null then raise exception 'not_authenticated'; end if;
  if p_facility not in ('training', 'recovery', 'scouting', 'technical', 'team_center', 'academy') then raise exception 'invalid_facility'; end if;

  select exists(select 1 from public.admin_users a where a.user_id = v_player_id) into v_is_admin;
  if not v_is_admin and not public.facility_upgrades_enabled() then raise exception 'upgrades_disabled'; end if;

  select league into v_league from public.profiles where id = v_player_id;
  v_league := coalesce(v_league, 'rookie');
  v_league_cap := case when v_is_admin then 15 else public.facility_league_cap(v_league) end;

  insert into public.player_facilities (player_id) values (v_player_id) on conflict (player_id) do nothing;
  -- Missed academy trainings are processed BEFORE the level changes (no retroactive bonus).
  perform public.process_manager_events_before_change(v_player_id);
  select * into v_row from public.player_facilities where player_id = v_player_id for update;

  if p_facility = 'team_center' then
    v_current := v_row.team_center_level; v_cap := v_league_cap;
  elsif p_facility = 'academy' then
    v_current := v_row.academy_level;
    v_cap := case when v_league = 'rookie' and not v_is_admin then 0 else v_league_cap end;   -- Rookie has no academy
  else
    v_cap := least(v_league_cap, v_row.team_center_level + 3);
    v_current := case p_facility
      when 'training' then v_row.training_level when 'recovery' then v_row.recovery_level
      when 'scouting' then v_row.scouting_level when 'technical' then v_row.technical_level end;
  end if;

  if v_current >= 15 then raise exception 'facility_max_level'; end if;
  if v_current >= v_cap then raise exception 'facility_cap_reached'; end if;

  update public.player_facilities set
    training_level    = case when p_facility = 'training'    then v_current + 1 else training_level end,
    recovery_level    = case when p_facility = 'recovery'    then v_current + 1 else recovery_level end,
    scouting_level    = case when p_facility = 'scouting'    then v_current + 1 else scouting_level end,
    technical_level   = case when p_facility = 'technical'   then v_current + 1 else technical_level end,
    team_center_level = case when p_facility = 'team_center' then v_current + 1 else team_center_level end,
    academy_level     = case when p_facility = 'academy'     then v_current + 1 else academy_level end,
    updated_at = now()
  where player_id = v_player_id
  returning * into v_new_row;
  return v_new_row;
end;
$$;
grant execute on function public.upgrade_facility(text) to authenticated;

-- ---- 6. patch the two LIVE training functions in place (exact text checked; fails loudly instead of guessing) ------------
create or replace function pg_temp.patch_fn(p_sig regprocedure, p_from text[], p_to text[])
returns void language plpgsql as $$
declare v_def text := pg_get_functiondef(p_sig); v_new text; i int;
begin
  for i in 1 .. array_length(p_from, 1) loop
    v_new := replace(v_def, p_from[i], p_to[i]);
    if v_new = v_def then raise exception 'patch_fn: text not found in %: %', p_sig, p_from[i]; end if;
    if (length(v_def) - length(replace(v_def, p_from[i], ''))) <> length(p_from[i]) then
      raise exception 'patch_fn: text not unique in %: %', p_sig, p_from[i];
    end if;
    v_def := v_new;
  end loop;
  execute v_def;
end;
$$;

do $p$ declare v_def text; begin
  -- apply_development_plan_v2 (Development V2) — skip when already patched (re-run)
  select pg_get_functiondef('public.apply_development_plan_v2(uuid)'::regprocedure) into v_def;
  if position('facility_effect_level' in v_def) = 0 then
    perform pg_temp.patch_fn('public.apply_development_plan_v2(uuid)'::regprocedure,
      array[
        'v_league_cap := case coalesce(v_league, ''rookie'') when ''rookie'' then 1 when ''amateur'' then 2 when ''continental'' then 3 when ''pro'' then 4 when ''elite'' then 5 else 1 end;',
        'if v_is_admin then v_league_cap := 5; end if;',
        'v_team_cap := least(5, v_tcl + 1);',
        'v_etl := least(v_tl, v_cap); v_erl := least(v_rl, v_cap);'],
      array[
        'v_league_cap := public.facility_league_cap(coalesce(v_league, ''rookie''));',
        'if v_is_admin then v_league_cap := 15; end if;',
        'v_team_cap := least(15, v_tcl + 3);',
        'v_etl := public.facility_effect_level(least(v_tl, v_cap)); v_erl := public.facility_effect_level(least(v_rl, v_cap));']);
  end if;
  -- apply_training_plan_internal (the original single-focus path; reachable while the V2 switch is off)
  select pg_get_functiondef('public.apply_training_plan_internal(uuid)'::regprocedure) into v_def;
  if position('facility_effect_level' in v_def) = 0 then
    perform pg_temp.patch_fn('public.apply_training_plan_internal(uuid)'::regprocedure,
      array[
        E'v_league_cap := case v_league\n    when ''rookie'' then 1\n    when ''amateur'' then 2\n    when ''continental'' then 3\n    when ''pro'' then 4\n    when ''elite'' then 5\n    else 1\n  end;',
        E'if v_is_admin then\n    v_league_cap := 5;\n  end if;',
        'v_team_center_cap := least(5, v_team_center_level + 1);',
        'v_effective_training_level := least(v_training_level, v_training_cap);',
        'v_effective_recovery_level := least(v_recovery_level, v_training_cap);'],
      array[
        'v_league_cap := public.facility_league_cap(v_league);',
        E'if v_is_admin then\n    v_league_cap := 15;\n  end if;',
        'v_team_center_cap := least(15, v_team_center_level + 3);',
        'v_effective_training_level := public.facility_effect_level(least(v_training_level, v_training_cap));',
        'v_effective_recovery_level := public.facility_effect_level(least(v_recovery_level, v_training_cap));']);
  end if;
end $p$;

-- ---- 7. self-check ------------------------------------------------------------------------------------------------------
do $s$ begin
  if (select count(*) from public.facility_scale_migration) <> 1 then raise exception 'self-check: marker missing'; end if;
  if exists (select 1 from public.player_facilities where training_level not between 1 and 15 or academy_level not between 1 and 15) then
    raise exception 'self-check: level out of range'; end if;
  if position('facility_effect_level' in pg_get_functiondef('public.apply_development_plan_v2(uuid)'::regprocedure)) = 0
     or position('facility_effect_level' in pg_get_functiondef('public.apply_training_plan_internal(uuid)'::regprocedure)) = 0 then
    raise exception 'self-check: training functions not patched'; end if;
end $s$;

commit;


-- ======== 20261130_02_academy_foundation ========
-- ============================================================================
-- Youth academy, stage 2: data model, secure candidate generator, weekly offers, accept / reject / release.
-- Owner decisions O-A1..O-A9 (2026-11-30). TESTING values are marked "TESTING" and live ONLY in public.academy_config.
-- NOT RUN anywhere except the isolated test database. Production is not touched. The feature flag academy_settings.enabled is FALSE.
--
-- What this file does NOT contain (by owner rule): prices, penalties, wages, junior races (stage 5), automatic replacement (stage 6), market (stage 7).
-- Security model: every client call is a security definer RPC that reads auth.uid(); the hidden values (true attributes, Potential and
-- the other hidden traits, aptitudes, shape) live in tables WITHOUT any client grant. The candidate is generated inside the database
-- from the strong random source gen_random_uuid(); the client sends only an offer id.
-- Rollback: supabase/diagnostics/academy/ROLLBACK_academy_foundation.sql (drops only objects created here).
-- ============================================================================
begin;

do $guard$ begin
  if to_regclass('public.facility_scale_migration') is null then
    raise exception 'run 20261130_01_facility_scale_15.sql first (facility scale 1..15 and the academy building)';
  end if;
end $guard$;

-- 1. central configuration (the ONLY place with TESTING numbers; parity with lib/academy/config.ts is tested) --------------------------
create table if not exists public.academy_config (
  key   text primary key,
  value jsonb not null,
  note  text
);
alter table public.academy_config enable row level security;
revoke all on public.academy_config from public, anon, authenticated;

insert into public.academy_config (key, value, note) values
  ('capacity', '3', 'one academy per manager, shared by U19 and U23'),
  ('offer_valid_days', '7', 'a weekly candidate is valid for 7 days, no accumulation'),
  ('age_windows', '{"u19":[{"age":17,"min":40,"max":50,"share":50},{"age":18,"min":47,"max":57,"share":30},{"age":19,"min":54,"max":64,"share":20}],
                    "u23":[{"age":19,"min":45,"max":55,"share":30},{"age":20,"min":47,"max":57,"share":25},{"age":21,"min":49,"max":59,"share":20},{"age":22,"min":51,"max":61,"share":15},{"age":23,"min":53,"max":63,"share":10}]}', 'TESTING: age / OVR windows (simulation 2)'),
  ('potential_bands', '[{"min":1,"max":39,"share":35},{"min":40,"max":59,"share":45},{"min":60,"max":74,"share":14},{"min":75,"max":87,"share":4.5},{"min":88,"max":94,"share":1.2},{"min":95,"max":100,"share":0.3}]', 'same as rider/config.ts POTENTIAL_BANDS (5 stars = 88..94 + 95..100)'),
  ('training_bonus_pct', '[0,2,4,6,8,10,12,13,14,15,16,17,18,19,20]', 'TESTING: weekly training budget bonus by EFFECTIVE academy level 1..15'),
  ('training', '{"perSeason":10,"capacity":0.75,"readiness":100,"trainerCoefficient":1.0}', 'TESTING: trainer coefficient 1.00 (O-A8), readiness 100 % and no fatigue (O-A9), no Training Center bonus'),
  ('max_age', '{"u19":19,"u23":23}', 'oldest age a junior of the category may train at (he leaves when that season ends; stage 6)'),
  ('successor_extra_years', '1', 'a designated successor may stay one year longer (stage 6, not active)'),
  ('reveal_days', '{"performance":70,"techniqueTactics":140,"development":210}', 'real days since the junior joined (not game weeks)'),
  ('generator', '{"groupSd":3.5,"physOff":6,"techOff":-6,"tactOff":-8,"maxAttempts":600,"maxTacticsShift":40,"maxPhysShift":40,"absorbPhysShare":0.7,"absorbExpShare":0,"expFloor":1,"expCeiling":20,"targetSd":2.6,"typeDeltaMin":8,"typeDeltaRange":17,"weakShare":0.7,"physAptSpanMin":6,"physAptSpanRange":8,"techAptSpan":18,"shapeTactBoost":8,"shapeTechBoost":0,"noisePhys":3,"noiseTech":5,"noiseTact":4,"expMin":1,"expRange":19.999,"hiddenMean":50,"hiddenSd":20}', 'MARKET_GEN_CONFIG + LAUNCH_MARKET_CONFIG of the existing generator (launchMarket.ts)'),
  ('aptitude', '{"pBalanced":0.14,"balancedSd":0.07,"unevenSdMin":0.40,"unevenSdRange":0.50,"typeBias":0.25,"techLevelSd":0.15}', 'APTITUDE_CONFIG of aptitude.ts')
on conflict (key) do nothing;

create or replace function public.academy_cfg(p_key text) returns jsonb
language sql stable security definer set search_path = public as $$ select value from public.academy_config where key = p_key $$;
revoke all on function public.academy_cfg(text) from public, anon, authenticated;

-- 2. feature flag (default OFF; only the owner flips it with SQL) -------------------------------------------------------------------
create table if not exists public.academy_settings (
  id boolean primary key default true check (id),
  enabled boolean not null default false
);
insert into public.academy_settings (id, enabled) values (true, false) on conflict (id) do nothing;
alter table public.academy_settings enable row level security;
revoke all on public.academy_settings from public, anon, authenticated;

create or replace function public.academy_enabled() returns boolean
language sql stable security definer set search_path = public as $$ select coalesce((select enabled from public.academy_settings where id), false) $$;
revoke all on function public.academy_enabled() from public, anon, authenticated;
grant execute on function public.academy_enabled() to authenticated;

-- 3. names pool (copy of apps/web/src/lib/rider/data/names.json; the SQL generator cannot read files) -------------------------------
create table if not exists public.academy_countries (iso2 text primary key, name text not null, weight numeric not null check (weight > 0));
create table if not exists public.academy_first_names (iso2 text not null, ord int not null, name text not null, primary key (iso2, ord));
create table if not exists public.academy_surnames   (iso2 text not null, ord int not null, name text not null, primary key (iso2, ord));
alter table public.academy_countries enable row level security; alter table public.academy_first_names enable row level security; alter table public.academy_surnames enable row level security;
revoke all on public.academy_countries, public.academy_first_names, public.academy_surnames from public, anon, authenticated;
insert into public.academy_countries (iso2, name, weight) values
  ('SK', 'Slovakia', 4),
  ('CZ', 'Czechia', 4),
  ('PL', 'Poland', 6),
  ('FR', 'France', 10),
  ('IT', 'Italy', 10),
  ('ES', 'Spain', 9),
  ('BE', 'Belgium', 8),
  ('NL', 'Netherlands', 7),
  ('DE', 'Germany', 6),
  ('GB', 'United Kingdom', 5),
  ('US', 'United States', 7),
  ('CO', 'Colombia', 6),
  ('SI', 'Slovenia', 3),
  ('DK', 'Denmark', 4),
  ('NO', 'Norway', 3),
  ('AU', 'Australia', 8)
on conflict (iso2) do nothing;
insert into public.academy_first_names (iso2, ord, name) values
  ('SK', 0, 'Martin'),
  ('SK', 1, 'Peter'),
  ('SK', 2, 'Tomáš'),
  ('SK', 3, 'Michal'),
  ('SK', 4, 'Ján'),
  ('SK', 5, 'Marek'),
  ('SK', 6, 'Lukáš'),
  ('SK', 7, 'Samuel'),
  ('SK', 8, 'Jakub'),
  ('SK', 9, 'Filip'),
  ('SK', 10, 'Matej'),
  ('SK', 11, 'Patrik'),
  ('SK', 12, 'Dominik'),
  ('SK', 13, 'Adam'),
  ('SK', 14, 'Andrej'),
  ('SK', 15, 'Richard'),
  ('SK', 16, 'Dávid'),
  ('SK', 17, 'Oliver'),
  ('SK', 18, 'Matúš'),
  ('SK', 19, 'Erik'),
  ('CZ', 0, 'Jan'),
  ('CZ', 1, 'Jakub'),
  ('CZ', 2, 'Tomáš'),
  ('CZ', 3, 'Martin'),
  ('CZ', 4, 'Petr'),
  ('CZ', 5, 'Lukáš'),
  ('CZ', 6, 'David'),
  ('CZ', 7, 'Adam'),
  ('CZ', 8, 'Matěj'),
  ('CZ', 9, 'Ondřej'),
  ('CZ', 10, 'Filip'),
  ('CZ', 11, 'Michal'),
  ('CZ', 12, 'Dominik'),
  ('CZ', 13, 'Vojtěch'),
  ('CZ', 14, 'Daniel'),
  ('CZ', 15, 'Jiří'),
  ('CZ', 16, 'Marek'),
  ('CZ', 17, 'Patrik'),
  ('CZ', 18, 'Roman'),
  ('CZ', 19, 'Radek'),
  ('PL', 0, 'Jakub'),
  ('PL', 1, 'Kacper'),
  ('PL', 2, 'Mateusz'),
  ('PL', 3, 'Piotr'),
  ('PL', 4, 'Michał'),
  ('PL', 5, 'Tomasz'),
  ('PL', 6, 'Adam'),
  ('PL', 7, 'Paweł'),
  ('PL', 8, 'Bartosz'),
  ('PL', 9, 'Maciej'),
  ('PL', 10, 'Kamil'),
  ('PL', 11, 'Filip'),
  ('PL', 12, 'Szymon'),
  ('PL', 13, 'Dawid'),
  ('PL', 14, 'Patryk'),
  ('PL', 15, 'Łukasz'),
  ('PL', 16, 'Marcin'),
  ('PL', 17, 'Wojciech'),
  ('PL', 18, 'Rafał'),
  ('PL', 19, 'Daniel'),
  ('FR', 0, 'Lucas'),
  ('FR', 1, 'Hugo'),
  ('FR', 2, 'Louis'),
  ('FR', 3, 'Gabriel'),
  ('FR', 4, 'Arthur'),
  ('FR', 5, 'Jules'),
  ('FR', 6, 'Théo'),
  ('FR', 7, 'Nathan'),
  ('FR', 8, 'Mathis'),
  ('FR', 9, 'Maxime'),
  ('FR', 10, 'Antoine'),
  ('FR', 11, 'Alexandre'),
  ('FR', 12, 'Thomas'),
  ('FR', 13, 'Julien'),
  ('FR', 14, 'Clément'),
  ('FR', 15, 'Baptiste'),
  ('FR', 16, 'Romain'),
  ('FR', 17, 'Pierre'),
  ('FR', 18, 'Nicolas'),
  ('FR', 19, 'Florian'),
  ('IT', 0, 'Luca'),
  ('IT', 1, 'Matteo'),
  ('IT', 2, 'Marco'),
  ('IT', 3, 'Andrea'),
  ('IT', 4, 'Alessandro'),
  ('IT', 5, 'Francesco'),
  ('IT', 6, 'Davide'),
  ('IT', 7, 'Federico'),
  ('IT', 8, 'Simone'),
  ('IT', 9, 'Lorenzo'),
  ('IT', 10, 'Giovanni'),
  ('IT', 11, 'Stefano'),
  ('IT', 12, 'Giacomo'),
  ('IT', 13, 'Nicola'),
  ('IT', 14, 'Filippo'),
  ('IT', 15, 'Riccardo'),
  ('IT', 16, 'Antonio'),
  ('IT', 17, 'Michele'),
  ('IT', 18, 'Daniele'),
  ('IT', 19, 'Emanuele'),
  ('ES', 0, 'Alejandro'),
  ('ES', 1, 'Carlos'),
  ('ES', 2, 'Javier'),
  ('ES', 3, 'Daniel'),
  ('ES', 4, 'Sergio'),
  ('ES', 5, 'Pablo'),
  ('ES', 6, 'Álvaro'),
  ('ES', 7, 'David'),
  ('ES', 8, 'Adrián'),
  ('ES', 9, 'Mario'),
  ('ES', 10, 'Miguel'),
  ('ES', 11, 'Jorge'),
  ('ES', 12, 'Rubén'),
  ('ES', 13, 'Iván'),
  ('ES', 14, 'Raúl'),
  ('ES', 15, 'Marcos'),
  ('ES', 16, 'Diego'),
  ('ES', 17, 'Hugo'),
  ('ES', 18, 'Álex'),
  ('ES', 19, 'Óscar'),
  ('BE', 0, 'Wout'),
  ('BE', 1, 'Jasper'),
  ('BE', 2, 'Victor'),
  ('BE', 3, 'Lars'),
  ('BE', 4, 'Thomas'),
  ('BE', 5, 'Seppe'),
  ('BE', 6, 'Louis'),
  ('BE', 7, 'Arthur'),
  ('BE', 8, 'Mathias'),
  ('BE', 9, 'Thibau'),
  ('BE', 10, 'Tim'),
  ('BE', 11, 'Dries'),
  ('BE', 12, 'Jens'),
  ('BE', 13, 'Bram'),
  ('BE', 14, 'Sander'),
  ('BE', 15, 'Jonas'),
  ('BE', 16, 'Robbe'),
  ('BE', 17, 'Niels'),
  ('BE', 18, 'Florian'),
  ('BE', 19, 'Maxim'),
  ('NL', 0, 'Daan'),
  ('NL', 1, 'Bram'),
  ('NL', 2, 'Lars'),
  ('NL', 3, 'Jesse'),
  ('NL', 4, 'Tom'),
  ('NL', 5, 'Thijs'),
  ('NL', 6, 'Luuk'),
  ('NL', 7, 'Niels'),
  ('NL', 8, 'Joris'),
  ('NL', 9, 'Milan'),
  ('NL', 10, 'Koen'),
  ('NL', 11, 'Wout'),
  ('NL', 12, 'Sem'),
  ('NL', 13, 'Ruben'),
  ('NL', 14, 'Sven'),
  ('NL', 15, 'Timo'),
  ('NL', 16, 'Max'),
  ('NL', 17, 'Jeroen'),
  ('NL', 18, 'Bas'),
  ('NL', 19, 'Floris'),
  ('DE', 0, 'Lukas'),
  ('DE', 1, 'Jonas'),
  ('DE', 2, 'Felix'),
  ('DE', 3, 'Maximilian'),
  ('DE', 4, 'Leon'),
  ('DE', 5, 'Paul'),
  ('DE', 6, 'Nico'),
  ('DE', 7, 'Julian'),
  ('DE', 8, 'Tim'),
  ('DE', 9, 'Florian'),
  ('DE', 10, 'Simon'),
  ('DE', 11, 'David'),
  ('DE', 12, 'Jan'),
  ('DE', 13, 'Moritz'),
  ('DE', 14, 'Alexander'),
  ('DE', 15, 'Sebastian'),
  ('DE', 16, 'Philipp'),
  ('DE', 17, 'Tobias'),
  ('DE', 18, 'Marcel'),
  ('DE', 19, 'Fabian'),
  ('GB', 0, 'Oliver'),
  ('GB', 1, 'Jack'),
  ('GB', 2, 'Harry'),
  ('GB', 3, 'George'),
  ('GB', 4, 'Noah'),
  ('GB', 5, 'Charlie'),
  ('GB', 6, 'Thomas'),
  ('GB', 7, 'James'),
  ('GB', 8, 'William'),
  ('GB', 9, 'Daniel'),
  ('GB', 10, 'Ben'),
  ('GB', 11, 'Sam'),
  ('GB', 12, 'Luke'),
  ('GB', 13, 'Matthew'),
  ('GB', 14, 'Jacob'),
  ('GB', 15, 'Adam'),
  ('GB', 16, 'Ryan'),
  ('GB', 17, 'Connor'),
  ('GB', 18, 'Nathan'),
  ('GB', 19, 'Alex'),
  ('US', 0, 'James'),
  ('US', 1, 'Michael'),
  ('US', 2, 'John'),
  ('US', 3, 'Robert'),
  ('US', 4, 'David'),
  ('US', 5, 'William'),
  ('US', 6, 'Daniel'),
  ('US', 7, 'Matthew'),
  ('US', 8, 'Joseph'),
  ('US', 9, 'Andrew'),
  ('US', 10, 'Ryan'),
  ('US', 11, 'Joshua'),
  ('US', 12, 'Christopher'),
  ('US', 13, 'Nicholas'),
  ('US', 14, 'Tyler'),
  ('US', 15, 'Brandon'),
  ('US', 16, 'Justin'),
  ('US', 17, 'Ethan'),
  ('US', 18, 'Noah'),
  ('US', 19, 'Logan'),
  ('CO', 0, 'Juan'),
  ('CO', 1, 'Santiago'),
  ('CO', 2, 'Andrés'),
  ('CO', 3, 'Carlos'),
  ('CO', 4, 'Miguel'),
  ('CO', 5, 'Sebastián'),
  ('CO', 6, 'Daniel'),
  ('CO', 7, 'Alejandro'),
  ('CO', 8, 'David'),
  ('CO', 9, 'Felipe'),
  ('CO', 10, 'Nairo'),
  ('CO', 11, 'Esteban'),
  ('CO', 12, 'Camilo'),
  ('CO', 13, 'Jhon'),
  ('CO', 14, 'Diego'),
  ('CO', 15, 'Óscar'),
  ('CO', 16, 'Egan'),
  ('CO', 17, 'Brandon'),
  ('CO', 18, 'Cristian'),
  ('CO', 19, 'Wilson'),
  ('SI', 0, 'Tadej'),
  ('SI', 1, 'Primož'),
  ('SI', 2, 'Matej'),
  ('SI', 3, 'Luka'),
  ('SI', 4, 'Žiga'),
  ('SI', 5, 'Jan'),
  ('SI', 6, 'Jaka'),
  ('SI', 7, 'Miha'),
  ('SI', 8, 'Rok'),
  ('SI', 9, 'Nejc'),
  ('SI', 10, 'Blaž'),
  ('SI', 11, 'Anže'),
  ('SI', 12, 'Gregor'),
  ('SI', 13, 'Marko'),
  ('SI', 14, 'Domen'),
  ('SI', 15, 'Urban'),
  ('SI', 16, 'Tim'),
  ('SI', 17, 'Nik'),
  ('SI', 18, 'Klemen'),
  ('SI', 19, 'Aljaž'),
  ('DK', 0, 'Mads'),
  ('DK', 1, 'Jonas'),
  ('DK', 2, 'Magnus'),
  ('DK', 3, 'Kasper'),
  ('DK', 4, 'Frederik'),
  ('DK', 5, 'Rasmus'),
  ('DK', 6, 'Anders'),
  ('DK', 7, 'Mikkel'),
  ('DK', 8, 'Emil'),
  ('DK', 9, 'Mathias'),
  ('DK', 10, 'Nikolaj'),
  ('DK', 11, 'Lasse'),
  ('DK', 12, 'Søren'),
  ('DK', 13, 'Martin'),
  ('DK', 14, 'Jakob'),
  ('DK', 15, 'Christian'),
  ('DK', 16, 'Oliver'),
  ('DK', 17, 'Victor'),
  ('DK', 18, 'Sebastian'),
  ('DK', 19, 'Simon'),
  ('NO', 0, 'Tobias'),
  ('NO', 1, 'Jonas'),
  ('NO', 2, 'Andreas'),
  ('NO', 3, 'Kristoffer'),
  ('NO', 4, 'Alexander'),
  ('NO', 5, 'Sander'),
  ('NO', 6, 'Magnus'),
  ('NO', 7, 'Henrik'),
  ('NO', 8, 'Marius'),
  ('NO', 9, 'Eirik'),
  ('NO', 10, 'Martin'),
  ('NO', 11, 'Emil'),
  ('NO', 12, 'Mathias'),
  ('NO', 13, 'Ole'),
  ('NO', 14, 'Lars'),
  ('NO', 15, 'Vegard'),
  ('NO', 16, 'Fredrik'),
  ('NO', 17, 'Simen'),
  ('NO', 18, 'Thomas'),
  ('NO', 19, 'Bjørn'),
  ('AU', 0, 'Jack'),
  ('AU', 1, 'Luke'),
  ('AU', 2, 'Ben'),
  ('AU', 3, 'Michael'),
  ('AU', 4, 'Matthew'),
  ('AU', 5, 'Sam'),
  ('AU', 6, 'James'),
  ('AU', 7, 'Lachlan'),
  ('AU', 8, 'Caleb'),
  ('AU', 9, 'Cameron'),
  ('AU', 10, 'Thomas'),
  ('AU', 11, 'Nathan'),
  ('AU', 12, 'Daniel'),
  ('AU', 13, 'Ryan'),
  ('AU', 14, 'Mitchell'),
  ('AU', 15, 'Jay'),
  ('AU', 16, 'Chris'),
  ('AU', 17, 'Ethan'),
  ('AU', 18, 'Oliver'),
  ('AU', 19, 'William')
on conflict (iso2, ord) do nothing;
insert into public.academy_surnames (iso2, ord, name) values
  ('SK', 0, 'Novák'),
  ('SK', 1, 'Kováč'),
  ('SK', 2, 'Horváth'),
  ('SK', 3, 'Varga'),
  ('SK', 4, 'Tóth'),
  ('SK', 5, 'Nagy'),
  ('SK', 6, 'Baláž'),
  ('SK', 7, 'Molnár'),
  ('SK', 8, 'Lukáč'),
  ('SK', 9, 'Polák'),
  ('SK', 10, 'Hudák'),
  ('SK', 11, 'Kollár'),
  ('SK', 12, 'Šimko'),
  ('SK', 13, 'Kováčik'),
  ('SK', 14, 'Bartoš'),
  ('SK', 15, 'Mikula'),
  ('SK', 16, 'Urban'),
  ('SK', 17, 'Krištof'),
  ('SK', 18, 'Majer'),
  ('SK', 19, 'Benko'),
  ('SK', 20, 'Gajdoš'),
  ('SK', 21, 'Juhás'),
  ('SK', 22, 'Kučera'),
  ('SK', 23, 'Švec'),
  ('SK', 24, 'Blaško'),
  ('SK', 25, 'Pavlík'),
  ('SK', 26, 'Oravec'),
  ('SK', 27, 'Kmeť'),
  ('SK', 28, 'Valach'),
  ('SK', 29, 'Zeman'),
  ('CZ', 0, 'Novák'),
  ('CZ', 1, 'Svoboda'),
  ('CZ', 2, 'Novotný'),
  ('CZ', 3, 'Dvořák'),
  ('CZ', 4, 'Černý'),
  ('CZ', 5, 'Procházka'),
  ('CZ', 6, 'Kučera'),
  ('CZ', 7, 'Veselý'),
  ('CZ', 8, 'Horák'),
  ('CZ', 9, 'Němec'),
  ('CZ', 10, 'Marek'),
  ('CZ', 11, 'Pokorný'),
  ('CZ', 12, 'Pospíšil'),
  ('CZ', 13, 'Hájek'),
  ('CZ', 14, 'Král'),
  ('CZ', 15, 'Jelínek'),
  ('CZ', 16, 'Růžička'),
  ('CZ', 17, 'Beneš'),
  ('CZ', 18, 'Fiala'),
  ('CZ', 19, 'Sedláček'),
  ('CZ', 20, 'Doležal'),
  ('CZ', 21, 'Zeman'),
  ('CZ', 22, 'Kolář'),
  ('CZ', 23, 'Navrátil'),
  ('CZ', 24, 'Čermák'),
  ('CZ', 25, 'Vaněk'),
  ('CZ', 26, 'Urban'),
  ('CZ', 27, 'Blažek'),
  ('CZ', 28, 'Kříž'),
  ('CZ', 29, 'Kopecký'),
  ('PL', 0, 'Nowak'),
  ('PL', 1, 'Kowalski'),
  ('PL', 2, 'Wiśniewski'),
  ('PL', 3, 'Wójcik'),
  ('PL', 4, 'Kowalczyk'),
  ('PL', 5, 'Kamiński'),
  ('PL', 6, 'Lewandowski'),
  ('PL', 7, 'Zieliński'),
  ('PL', 8, 'Szymański'),
  ('PL', 9, 'Woźniak'),
  ('PL', 10, 'Dąbrowski'),
  ('PL', 11, 'Kozłowski'),
  ('PL', 12, 'Jankowski'),
  ('PL', 13, 'Mazur'),
  ('PL', 14, 'Wojciechowski'),
  ('PL', 15, 'Kwiatkowski'),
  ('PL', 16, 'Krawczyk'),
  ('PL', 17, 'Kaczmarek'),
  ('PL', 18, 'Piotrowski'),
  ('PL', 19, 'Grabowski'),
  ('PL', 20, 'Pawłowski'),
  ('PL', 21, 'Michalski'),
  ('PL', 22, 'Król'),
  ('PL', 23, 'Wieczorek'),
  ('PL', 24, 'Jabłoński'),
  ('PL', 25, 'Wróbel'),
  ('PL', 26, 'Nowicki'),
  ('PL', 27, 'Majewski'),
  ('PL', 28, 'Olszewski'),
  ('PL', 29, 'Stępień'),
  ('FR', 0, 'Martin'),
  ('FR', 1, 'Bernard'),
  ('FR', 2, 'Dubois'),
  ('FR', 3, 'Thomas'),
  ('FR', 4, 'Robert'),
  ('FR', 5, 'Richard'),
  ('FR', 6, 'Petit'),
  ('FR', 7, 'Durand'),
  ('FR', 8, 'Leroy'),
  ('FR', 9, 'Moreau'),
  ('FR', 10, 'Simon'),
  ('FR', 11, 'Laurent'),
  ('FR', 12, 'Lefebvre'),
  ('FR', 13, 'Michel'),
  ('FR', 14, 'Garcia'),
  ('FR', 15, 'David'),
  ('FR', 16, 'Bertrand'),
  ('FR', 17, 'Roux'),
  ('FR', 18, 'Vincent'),
  ('FR', 19, 'Fournier'),
  ('FR', 20, 'Morel'),
  ('FR', 21, 'Girard'),
  ('FR', 22, 'André'),
  ('FR', 23, 'Lefèvre'),
  ('FR', 24, 'Mercier'),
  ('FR', 25, 'Dupont'),
  ('FR', 26, 'Lambert'),
  ('FR', 27, 'Bonnet'),
  ('FR', 28, 'François'),
  ('FR', 29, 'Martinez'),
  ('IT', 0, 'Rossi'),
  ('IT', 1, 'Russo'),
  ('IT', 2, 'Ferrari'),
  ('IT', 3, 'Esposito'),
  ('IT', 4, 'Bianchi'),
  ('IT', 5, 'Romano'),
  ('IT', 6, 'Colombo'),
  ('IT', 7, 'Ricci'),
  ('IT', 8, 'Marino'),
  ('IT', 9, 'Greco'),
  ('IT', 10, 'Bruno'),
  ('IT', 11, 'Gallo'),
  ('IT', 12, 'Conti'),
  ('IT', 13, 'De Luca'),
  ('IT', 14, 'Costa'),
  ('IT', 15, 'Giordano'),
  ('IT', 16, 'Mancini'),
  ('IT', 17, 'Rizzo'),
  ('IT', 18, 'Lombardi'),
  ('IT', 19, 'Moretti'),
  ('IT', 20, 'Barbieri'),
  ('IT', 21, 'Fontana'),
  ('IT', 22, 'Santoro'),
  ('IT', 23, 'Mariani'),
  ('IT', 24, 'Rinaldi'),
  ('IT', 25, 'Caruso'),
  ('IT', 26, 'Ferrara'),
  ('IT', 27, 'Galli'),
  ('IT', 28, 'Martini'),
  ('IT', 29, 'Leone'),
  ('ES', 0, 'García'),
  ('ES', 1, 'Rodríguez'),
  ('ES', 2, 'González'),
  ('ES', 3, 'Fernández'),
  ('ES', 4, 'López'),
  ('ES', 5, 'Martínez'),
  ('ES', 6, 'Sánchez'),
  ('ES', 7, 'Pérez'),
  ('ES', 8, 'Gómez'),
  ('ES', 9, 'Martín'),
  ('ES', 10, 'Jiménez'),
  ('ES', 11, 'Ruiz'),
  ('ES', 12, 'Hernández'),
  ('ES', 13, 'Díaz'),
  ('ES', 14, 'Moreno'),
  ('ES', 15, 'Muñoz'),
  ('ES', 16, 'Álvarez'),
  ('ES', 17, 'Romero'),
  ('ES', 18, 'Alonso'),
  ('ES', 19, 'Gutiérrez'),
  ('ES', 20, 'Navarro'),
  ('ES', 21, 'Torres'),
  ('ES', 22, 'Domínguez'),
  ('ES', 23, 'Vázquez'),
  ('ES', 24, 'Ramos'),
  ('ES', 25, 'Gil'),
  ('ES', 26, 'Ramírez'),
  ('ES', 27, 'Serrano'),
  ('ES', 28, 'Blanco'),
  ('ES', 29, 'Molina'),
  ('BE', 0, 'Peeters'),
  ('BE', 1, 'Janssens'),
  ('BE', 2, 'Maes'),
  ('BE', 3, 'Jacobs'),
  ('BE', 4, 'Mertens'),
  ('BE', 5, 'Willems'),
  ('BE', 6, 'Claes'),
  ('BE', 7, 'Goossens'),
  ('BE', 8, 'Wouters'),
  ('BE', 9, 'De Smet'),
  ('BE', 10, 'De Smedt'),
  ('BE', 11, 'Vermeulen'),
  ('BE', 12, 'Vandamme'),
  ('BE', 13, 'Vercauteren'),
  ('BE', 14, 'Verhoeven'),
  ('BE', 15, 'Van den Broeck'),
  ('BE', 16, 'Van Damme'),
  ('BE', 17, 'De Clercq'),
  ('BE', 18, 'Aerts'),
  ('BE', 19, 'Vermeiren'),
  ('BE', 20, 'De Vos'),
  ('BE', 21, 'Van Acker'),
  ('BE', 22, 'Vandenberghe'),
  ('BE', 23, 'Van de Velde'),
  ('BE', 24, 'Dierckx'),
  ('BE', 25, 'Ceulemans'),
  ('BE', 26, 'Vercammen'),
  ('BE', 27, 'Van Loon'),
  ('BE', 28, 'Boonen'),
  ('BE', 29, 'Verstraete'),
  ('NL', 0, 'De Jong'),
  ('NL', 1, 'Jansen'),
  ('NL', 2, 'De Vries'),
  ('NL', 3, 'Van den Berg'),
  ('NL', 4, 'Van Dijk'),
  ('NL', 5, 'Bakker'),
  ('NL', 6, 'Janssen'),
  ('NL', 7, 'Visser'),
  ('NL', 8, 'Smit'),
  ('NL', 9, 'Meijer'),
  ('NL', 10, 'De Boer'),
  ('NL', 11, 'Mulder'),
  ('NL', 12, 'De Groot'),
  ('NL', 13, 'Bos'),
  ('NL', 14, 'Vos'),
  ('NL', 15, 'Peters'),
  ('NL', 16, 'Hendriks'),
  ('NL', 17, 'Van Leeuwen'),
  ('NL', 18, 'Dekker'),
  ('NL', 19, 'Brouwer'),
  ('NL', 20, 'De Wit'),
  ('NL', 21, 'Dijkstra'),
  ('NL', 22, 'Smits'),
  ('NL', 23, 'De Graaf'),
  ('NL', 24, 'Van der Meer'),
  ('NL', 25, 'Van der Linden'),
  ('NL', 26, 'Kok'),
  ('NL', 27, 'Jacobs'),
  ('NL', 28, 'De Haan'),
  ('NL', 29, 'Verhoeven'),
  ('DE', 0, 'Müller'),
  ('DE', 1, 'Schmidt'),
  ('DE', 2, 'Schneider'),
  ('DE', 3, 'Fischer'),
  ('DE', 4, 'Weber'),
  ('DE', 5, 'Meyer'),
  ('DE', 6, 'Wagner'),
  ('DE', 7, 'Becker'),
  ('DE', 8, 'Schulz'),
  ('DE', 9, 'Hoffmann'),
  ('DE', 10, 'Schäfer'),
  ('DE', 11, 'Koch'),
  ('DE', 12, 'Bauer'),
  ('DE', 13, 'Richter'),
  ('DE', 14, 'Klein'),
  ('DE', 15, 'Wolf'),
  ('DE', 16, 'Schröder'),
  ('DE', 17, 'Neumann'),
  ('DE', 18, 'Schwarz'),
  ('DE', 19, 'Zimmermann'),
  ('DE', 20, 'Braun'),
  ('DE', 21, 'Krüger'),
  ('DE', 22, 'Hofmann'),
  ('DE', 23, 'Hartmann'),
  ('DE', 24, 'Lange'),
  ('DE', 25, 'Schmitt'),
  ('DE', 26, 'Werner'),
  ('DE', 27, 'Schmitz'),
  ('DE', 28, 'Krause'),
  ('DE', 29, 'Meier'),
  ('GB', 0, 'Smith'),
  ('GB', 1, 'Jones'),
  ('GB', 2, 'Taylor'),
  ('GB', 3, 'Brown'),
  ('GB', 4, 'Williams'),
  ('GB', 5, 'Wilson'),
  ('GB', 6, 'Johnson'),
  ('GB', 7, 'Davies'),
  ('GB', 8, 'Robinson'),
  ('GB', 9, 'Wright'),
  ('GB', 10, 'Thompson'),
  ('GB', 11, 'Evans'),
  ('GB', 12, 'Walker'),
  ('GB', 13, 'White'),
  ('GB', 14, 'Roberts'),
  ('GB', 15, 'Green'),
  ('GB', 16, 'Hall'),
  ('GB', 17, 'Thomas'),
  ('GB', 18, 'Clarke'),
  ('GB', 19, 'Jackson'),
  ('GB', 20, 'Wood'),
  ('GB', 21, 'Harris'),
  ('GB', 22, 'Edwards'),
  ('GB', 23, 'Turner'),
  ('GB', 24, 'Martin'),
  ('GB', 25, 'Cooper'),
  ('GB', 26, 'Hill'),
  ('GB', 27, 'Ward'),
  ('GB', 28, 'Morris'),
  ('GB', 29, 'Moore'),
  ('US', 0, 'Smith'),
  ('US', 1, 'Johnson'),
  ('US', 2, 'Williams'),
  ('US', 3, 'Brown'),
  ('US', 4, 'Jones'),
  ('US', 5, 'Garcia'),
  ('US', 6, 'Miller'),
  ('US', 7, 'Davis'),
  ('US', 8, 'Rodriguez'),
  ('US', 9, 'Martinez'),
  ('US', 10, 'Hernandez'),
  ('US', 11, 'Lopez'),
  ('US', 12, 'Gonzalez'),
  ('US', 13, 'Wilson'),
  ('US', 14, 'Anderson'),
  ('US', 15, 'Thomas'),
  ('US', 16, 'Taylor'),
  ('US', 17, 'Moore'),
  ('US', 18, 'Jackson'),
  ('US', 19, 'Martin'),
  ('US', 20, 'Lee'),
  ('US', 21, 'Perez'),
  ('US', 22, 'Thompson'),
  ('US', 23, 'White'),
  ('US', 24, 'Harris'),
  ('US', 25, 'Sanchez'),
  ('US', 26, 'Clark'),
  ('US', 27, 'Ramirez'),
  ('US', 28, 'Lewis'),
  ('US', 29, 'Robinson'),
  ('CO', 0, 'Rodríguez'),
  ('CO', 1, 'Gómez'),
  ('CO', 2, 'González'),
  ('CO', 3, 'Martínez'),
  ('CO', 4, 'García'),
  ('CO', 5, 'López'),
  ('CO', 6, 'Hernández'),
  ('CO', 7, 'Sánchez'),
  ('CO', 8, 'Ramírez'),
  ('CO', 9, 'Pérez'),
  ('CO', 10, 'Díaz'),
  ('CO', 11, 'Torres'),
  ('CO', 12, 'Muñoz'),
  ('CO', 13, 'Rojas'),
  ('CO', 14, 'Moreno'),
  ('CO', 15, 'Vargas'),
  ('CO', 16, 'Ortiz'),
  ('CO', 17, 'Jiménez'),
  ('CO', 18, 'Castro'),
  ('CO', 19, 'Álvarez'),
  ('CO', 20, 'Romero'),
  ('CO', 21, 'Suárez'),
  ('CO', 22, 'Ruiz'),
  ('CO', 23, 'Herrera'),
  ('CO', 24, 'Medina'),
  ('CO', 25, 'Agudelo'),
  ('CO', 26, 'Cárdenas'),
  ('CO', 27, 'Quintero'),
  ('CO', 28, 'Restrepo'),
  ('CO', 29, 'Giraldo'),
  ('SI', 0, 'Novak'),
  ('SI', 1, 'Horvat'),
  ('SI', 2, 'Kovačič'),
  ('SI', 3, 'Krajnc'),
  ('SI', 4, 'Zupančič'),
  ('SI', 5, 'Kovač'),
  ('SI', 6, 'Potočnik'),
  ('SI', 7, 'Mlakar'),
  ('SI', 8, 'Vidmar'),
  ('SI', 9, 'Kos'),
  ('SI', 10, 'Golob'),
  ('SI', 11, 'Turk'),
  ('SI', 12, 'Božič'),
  ('SI', 13, 'Kralj'),
  ('SI', 14, 'Korošec'),
  ('SI', 15, 'Bizjak'),
  ('SI', 16, 'Zajc'),
  ('SI', 17, 'Kocjan'),
  ('SI', 18, 'Kastelic'),
  ('SI', 19, 'Petek'),
  ('SI', 20, 'Kavčič'),
  ('SI', 21, 'Rozman'),
  ('SI', 22, 'Kuhar'),
  ('SI', 23, 'Jereb'),
  ('SI', 24, 'Kolar'),
  ('SI', 25, 'Žagar'),
  ('SI', 26, 'Pogačar'),
  ('SI', 27, 'Roglič'),
  ('SI', 28, 'Mohorič'),
  ('SI', 29, 'Tratnik'),
  ('DK', 0, 'Jensen'),
  ('DK', 1, 'Nielsen'),
  ('DK', 2, 'Hansen'),
  ('DK', 3, 'Pedersen'),
  ('DK', 4, 'Andersen'),
  ('DK', 5, 'Christensen'),
  ('DK', 6, 'Larsen'),
  ('DK', 7, 'Sørensen'),
  ('DK', 8, 'Rasmussen'),
  ('DK', 9, 'Jørgensen'),
  ('DK', 10, 'Petersen'),
  ('DK', 11, 'Madsen'),
  ('DK', 12, 'Kristensen'),
  ('DK', 13, 'Olsen'),
  ('DK', 14, 'Thomsen'),
  ('DK', 15, 'Christiansen'),
  ('DK', 16, 'Poulsen'),
  ('DK', 17, 'Johansen'),
  ('DK', 18, 'Møller'),
  ('DK', 19, 'Mortensen'),
  ('DK', 20, 'Knudsen'),
  ('DK', 21, 'Jakobsen'),
  ('DK', 22, 'Jacobsen'),
  ('DK', 23, 'Mikkelsen'),
  ('DK', 24, 'Frederiksen'),
  ('DK', 25, 'Laursen'),
  ('DK', 26, 'Henriksen'),
  ('DK', 27, 'Lund'),
  ('DK', 28, 'Holm'),
  ('DK', 29, 'Schmidt'),
  ('NO', 0, 'Hansen'),
  ('NO', 1, 'Johansen'),
  ('NO', 2, 'Olsen'),
  ('NO', 3, 'Larsen'),
  ('NO', 4, 'Andersen'),
  ('NO', 5, 'Pedersen'),
  ('NO', 6, 'Nilsen'),
  ('NO', 7, 'Kristiansen'),
  ('NO', 8, 'Jensen'),
  ('NO', 9, 'Karlsen'),
  ('NO', 10, 'Johnsen'),
  ('NO', 11, 'Pettersen'),
  ('NO', 12, 'Eriksen'),
  ('NO', 13, 'Berg'),
  ('NO', 14, 'Haugen'),
  ('NO', 15, 'Hagen'),
  ('NO', 16, 'Johannessen'),
  ('NO', 17, 'Andreassen'),
  ('NO', 18, 'Jacobsen'),
  ('NO', 19, 'Dahl'),
  ('NO', 20, 'Jørgensen'),
  ('NO', 21, 'Henriksen'),
  ('NO', 22, 'Lund'),
  ('NO', 23, 'Halvorsen'),
  ('NO', 24, 'Sørensen'),
  ('NO', 25, 'Jakobsen'),
  ('NO', 26, 'Moen'),
  ('NO', 27, 'Gundersen'),
  ('NO', 28, 'Iversen'),
  ('NO', 29, 'Strand'),
  ('AU', 0, 'Smith'),
  ('AU', 1, 'Jones'),
  ('AU', 2, 'Williams'),
  ('AU', 3, 'Brown'),
  ('AU', 4, 'Wilson'),
  ('AU', 5, 'Taylor'),
  ('AU', 6, 'Johnson'),
  ('AU', 7, 'White'),
  ('AU', 8, 'Martin'),
  ('AU', 9, 'Anderson'),
  ('AU', 10, 'Thompson'),
  ('AU', 11, 'Thomas'),
  ('AU', 12, 'Walker'),
  ('AU', 13, 'Harris'),
  ('AU', 14, 'Lee'),
  ('AU', 15, 'Ryan'),
  ('AU', 16, 'Robinson'),
  ('AU', 17, 'Kelly'),
  ('AU', 18, 'King'),
  ('AU', 19, 'Davis'),
  ('AU', 20, 'Wright'),
  ('AU', 21, 'Evans'),
  ('AU', 22, 'Green'),
  ('AU', 23, 'Baker'),
  ('AU', 24, 'Hall'),
  ('AU', 25, 'Young'),
  ('AU', 26, 'Turner'),
  ('AU', 27, 'Hill'),
  ('AU', 28, 'Campbell'),
  ('AU', 29, 'Mitchell')
on conflict (iso2, ord) do nothing;

-- 4. randomness: ONE source. Production: gen_random_uuid() (cryptographically strong, server side). Tests replace ONLY this function inside the
--    test database. There is no client-settable seed or GUC, so a client cannot steer the draw. 48 usable bits (the 13th hex digit of a uuid is the version).
create or replace function public.academy_rand() returns float8
language sql volatile as $$
  select (('x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))::bit(48)::bigint)::float8 / 281474976710656.0
$$;
-- sum of 6 uniforms, centred: same as gauss() in initialMarket.ts
create or replace function public.academy_gauss() returns float8
language plpgsql volatile as $$
declare s float8 := 0; i int;
begin for i in 1..6 loop s := s + public.academy_rand(); end loop; return (s - 3) / 0.7071; end $$;
-- Box-Muller: same as normal() in aptitude.ts
create or replace function public.academy_normal() returns float8
language plpgsql volatile as $$
declare a float8 := public.academy_rand(); b float8 := public.academy_rand();
begin return sqrt(-2 * ln(greatest(a, 1e-12))) * cos(2 * pi() * b); end $$;
-- Math.round (half up, also for negatives), result stays float8
create or replace function public.academy_round(p float8) returns float8 language sql immutable as $$ select floor(p + 0.5) $$;
create or replace function public.academy_attr(p float8) returns int language sql immutable as $$ select greatest(1, least(200, floor(p + 0.5)))::int $$;

create or replace function public.academy_shape_name(p_shape int) returns text language sql immutable as $$
  select (array['climber','sprinter','timeTrial','puncheur','classics','rouleur','allrounder'])[p_shape + 1] $$;
-- strong / weak attributes of the production SHAPES (rider/config.ts), ALL groups
create or replace function public.academy_shape_strong(p_shape text) returns text[] language sql immutable as $$
  select case p_shape
    when 'allrounder' then array['endurance','positioning','experience']
    when 'rouleur' then array['flat','endurance','positioning','breakawaySkill']
    when 'climber' then array['climbing','hills','acceleration']
    when 'puncheur' then array['hills','acceleration','attackTiming','reaction']
    when 'sprinter' then array['sprint','flat','acceleration']
    when 'timeTrial' then array['flat','endurance','energyManagement','timeTrial']
    when 'classics' then array['roughSurface','packRiding','bikeHandling','positioning','wetHandling']
    else array[]::text[] end $$;
create or replace function public.academy_shape_weak(p_shape text) returns text[] language sql immutable as $$
  select case p_shape
    when 'rouleur' then array['climbing','hills'] when 'climber' then array['flat','sprint'] when 'puncheur' then array['flat','endurance']
    when 'sprinter' then array['climbing','hills'] when 'timeTrial' then array['climbing','sprint'] when 'classics' then array['climbing','sprint']
    else array[]::text[] end $$;

-- aptitude profile (13 values in [-1,1]); port of generateAptitudeProfile()
create or replace function public.academy_aptitude_group(p_n int, p_bias float8[], p_level_sd float8, p_cfg jsonb) returns float8[]
language plpgsql volatile as $$
declare v_bal boolean := public.academy_rand() < (p_cfg ->> 'pBalanced')::float8; v_sd float8; v_level float8; v float8[] := array[]::float8[]; i int; m float8; x float8;
begin
  v_sd := case when v_bal then (p_cfg ->> 'balancedSd')::float8 else (p_cfg ->> 'unevenSdMin')::float8 + (p_cfg ->> 'unevenSdRange')::float8 * public.academy_rand() end;
  v_level := p_level_sd * public.academy_normal();
  for i in 1..p_n loop v := v || (v_sd * public.academy_normal() + case when v_bal then 0 else p_bias[i] end); end loop;
  if p_level_sd = 0 then select avg(e) into m from unnest(v) e; for i in 1..p_n loop v[i] := v[i] - m; end loop; end if;
  for i in 1..p_n loop x := greatest(-1, least(1, v[i] + v_level)); v[i] := round((x * 100)::numeric)::float8 / 100; end loop;
  return v;
end $$;
create or replace function public.academy_aptitude(p_shape int) returns jsonb
language plpgsql volatile as $$
declare
  c jsonb := public.academy_cfg('aptitude'); phys text[] := array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'];
  tech text[] := array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface'];
  sh text := public.academy_shape_name(p_shape); bias float8[] := array[]::float8[]; k text; i int; pv float8[]; tv float8[]; o jsonb := '{}'::jsonb;
begin
  foreach k in array phys loop
    bias := bias || case when p_shape = 6 then 0::float8 when k = any (public.academy_shape_strong(sh)) then (c ->> 'typeBias')::float8
                         when k = any (public.academy_shape_weak(sh)) then -(c ->> 'typeBias')::float8 else 0::float8 end;
  end loop;
  pv := public.academy_aptitude_group(7, bias, 0, c);
  tv := public.academy_aptitude_group(6, array[0,0,0,0,0,0]::float8[], (c ->> 'techLevelSd')::float8, c);
  for i in 1..7 loop o := o || jsonb_build_object(phys[i], pv[i]); end loop;
  for i in 1..6 loop o := o || jsonb_build_object(tech[i], tv[i]); end loop;
  return o;
end $$;

-- one attribute candidate; port of candidate() in initialMarket.ts
create or replace function public.academy_candidate_attrs(p_shape int, p_apt jsonb, p_l float8, p_lt float8, p_lc float8, c jsonb) returns jsonb
language plpgsql volatile as $$
declare
  phys text[] := array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'];
  tech text[] := array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface'];
  tact text[] := array['positioning','attackTiming','reaction','energyManagement','breakawaySkill'];
  sh text := public.academy_shape_name(p_shape); st text[] := public.academy_shape_strong(sh); wk text[] := public.academy_shape_weak(sh);
  v_delta float8; v_span float8; a jsonb := '{}'::jsonb; k text;
begin
  v_delta := case when p_shape = 6 then 0 else (c ->> 'typeDeltaMin')::float8 + (c ->> 'typeDeltaRange')::float8 * public.academy_rand() end;
  v_span := (c ->> 'physAptSpanMin')::float8 + (c ->> 'physAptSpanRange')::float8 * public.academy_rand();
  foreach k in array phys loop
    a := a || jsonb_build_object(k, public.academy_attr(p_l + case when k = any (st) then v_delta else 0 end - case when k = any (wk) then (c ->> 'weakShare')::float8 * v_delta else 0 end
         + v_span * (p_apt ->> k)::float8 + (c ->> 'noisePhys')::float8 * public.academy_gauss()));
  end loop;
  foreach k in array tech loop
    a := a || jsonb_build_object(k, public.academy_attr(p_lt + (c ->> 'techAptSpan')::float8 * (p_apt ->> k)::float8 + case when k = any (st) then (c ->> 'shapeTechBoost')::float8 else 0 end
         + (c ->> 'noiseTech')::float8 * public.academy_gauss()));
  end loop;
  foreach k in array tact loop
    a := a || jsonb_build_object(k, public.academy_attr(p_lc + case when k = any (st) then (c ->> 'shapeTactBoost')::float8 else 0 end + (c ->> 'noiseTact')::float8 * public.academy_gauss()));
  end loop;
  a := a || jsonb_build_object('experience', public.academy_attr((c ->> 'expMin')::float8 + (c ->> 'expRange')::float8 * public.academy_rand()));
  return a;
end $$;

create or replace function public.academy_potential() returns int
language plpgsql volatile as $$
declare u float8 := public.academy_rand() * 100; acc float8 := 0; b jsonb;
begin
  for b in select value from jsonb_array_elements(public.academy_cfg('potential_bands')) loop
    acc := acc + (b ->> 'share')::float8;
    if u < acc then return (b ->> 'min')::int + floor(public.academy_rand() * ((b ->> 'max')::int - (b ->> 'min')::int + 1))::int; end if;
  end loop;
  return 100;
end $$;

-- the whole candidate (port of generateMarketRider with LAUNCH_MARKET_CONFIG; the OVR window comes from the academy age window).
-- Returns public AND hidden values: callable only by the database owner (no client grant).
create or replace function public.academy_generate_candidate(p_kind text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  c jsonb := public.academy_cfg('generator'); w jsonb; wr jsonb; u float8; acc float8 := 0; v_age int; v_min int; v_max int; v_centre float8;
  v_tot numeric; v_ord int; v_r float8; v_iso text; v_cname text; v_first text; v_sur text; v_n int; v_shape int; v_apt jsonb; v_hid jsonb := '{}'::jsonb; hk text;
  phys text[] := array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'];
  tact text[] := array['positioning','attackTiming','reaction','energyManagement','breakawaySkill'];
  v_lp float8; v_lt float8; v_lc float8; attrs jsonb; t jsonb; target float8; dlt float8; d_phys int; d_exp int; d_tact int; tries int; kk int; k text; g int; sgn int;
begin
  if p_kind not in ('u19', 'u23') then raise exception 'bad_kind'; end if;
  w := public.academy_cfg('age_windows') -> p_kind;
  -- age by share
  u := public.academy_rand() * (select sum((e ->> 'share')::float8) from jsonb_array_elements(w) e);
  for wr in select value from jsonb_array_elements(w) loop
    acc := acc + (wr ->> 'share')::float8; v_age := (wr ->> 'age')::int; v_min := (wr ->> 'min')::int; v_max := (wr ->> 'max')::int;
    exit when u < acc;
  end loop;
  v_centre := (v_min + v_max) / 2.0;
  -- country by weight, names
  select sum(weight) into v_tot from public.academy_countries;
  v_r := public.academy_rand() * v_tot::float8;
  for v_iso, v_cname, v_tot in select iso2, name, weight from public.academy_countries order by iso2 loop
    v_r := v_r - v_tot::float8; exit when v_r <= 0;
  end loop;
  if not exists (select 1 from public.academy_first_names where iso2 = v_iso) then v_iso := 'SK'; select name into v_cname from public.academy_countries where iso2 = 'SK'; end if;
  select count(*) into v_n from public.academy_first_names where iso2 = v_iso;
  v_ord := floor(public.academy_rand() * v_n)::int;     -- drawn ONCE (a volatile call inside WHERE would be re-drawn for every row)
  select name into v_first from public.academy_first_names where iso2 = v_iso and ord = v_ord;
  select count(*) into v_n from public.academy_surnames where iso2 = v_iso;
  v_ord := floor(public.academy_rand() * v_n)::int;
  select name into v_sur from public.academy_surnames where iso2 = v_iso and ord = v_ord;
  v_shape := floor(public.academy_rand() * 7)::int;
  v_apt := public.academy_aptitude(v_shape);
  -- hidden traits: potential from the bands, the others N(50, 20) on 1..100
  foreach hk in array array['potential','trainability','professionalism','recovery','vitality'] loop
    v_hid := v_hid || jsonb_build_object(hk, case when hk = 'potential' then public.academy_potential()
      else greatest(1, least(100, floor((c ->> 'hiddenMean')::float8 + (c ->> 'hiddenSd')::float8 * public.academy_gauss() + 0.5)))::int end);
  end loop;
  v_lp := v_centre + (c ->> 'physOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
  v_lt := v_centre + (c ->> 'techOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
  v_lc := v_centre + (c ->> 'tactOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
  attrs := public.academy_candidate_attrs(v_shape, v_apt, v_lp, v_lt, v_lc, c);
  -- rejection sampling on REAL attributes (the physical block and the tactics share the difference to a target inside the window)
  for tries in 0 .. (c ->> 'maxAttempts')::int - 1 loop
    target := v_centre + (c ->> 'targetSd')::float8 * public.academy_gauss();
    for kk in 0..19 loop exit when not (target < v_min - 0.5 or target > v_max + 0.5); target := v_centre + (c ->> 'targetSd')::float8 * public.academy_gauss(); end loop;
    dlt := target - public.rider_overall_rating(attrs);
    d_phys := floor((c ->> 'absorbPhysShare')::float8 * dlt / 0.60 + 0.5)::int;
    d_exp  := floor((c ->> 'absorbExpShare')::float8 * dlt / 0.15 + 0.5)::int;
    d_tact := floor((1 - (c ->> 'absorbPhysShare')::float8 - (c ->> 'absorbExpShare')::float8) * dlt / 0.15 + 0.5)::int;
    if abs(d_tact) <= (c ->> 'maxTacticsShift')::float8 and abs(d_phys) <= (c ->> 'maxPhysShift')::float8 then
      t := attrs;
      foreach k in array phys loop t := jsonb_set(t, array[k], to_jsonb(public.academy_attr(((t ->> k)::int + d_phys)::float8))); end loop;
      foreach k in array tact loop t := jsonb_set(t, array[k], to_jsonb(public.academy_attr(((t ->> k)::int + d_tact)::float8))); end loop;
      t := jsonb_set(t, '{experience}', to_jsonb(greatest((c ->> 'expFloor')::int, least((c ->> 'expCeiling')::int, (t ->> 'experience')::int + d_exp))));
      if public.rider_overall_rating(t) between v_min and v_max then attrs := t; exit; end if;
    end if;
    v_lp := v_centre + (c ->> 'physOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
    v_lt := v_centre + (c ->> 'techOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
    v_lc := v_centre + (c ->> 'tactOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
    attrs := public.academy_candidate_attrs(v_shape, v_apt, v_lp, v_lt, v_lc, c);
  end loop;
  g := 0;
  while public.rider_overall_rating(attrs) not between v_min and v_max and g < 60 loop   -- practically never
    sgn := case when public.rider_overall_rating(attrs) < v_min then 1 else -1 end;
    for k in select key from jsonb_each(attrs) where key <> 'experience' loop attrs := jsonb_set(attrs, array[k], to_jsonb(public.academy_attr(((attrs ->> k)::int + sgn)::float8))); end loop;
    g := g + 1;
  end loop;
  if public.rider_overall_rating(attrs) not between v_min and v_max then raise exception 'academy_generation_failed'; end if;
  return jsonb_build_object('first_name', v_first, 'surname', v_sur, 'country_iso2', v_iso, 'country_name', v_cname, 'age', v_age, 'window_min', v_min, 'window_max', v_max,
    'shape', public.academy_shape_name(v_shape), 'attributes', attrs, 'ovr', public.rider_overall_rating(attrs), 'hidden', v_hid, 'aptitude', v_apt);
end $$;

-- 5. tables ------------------------------------------------------------------------------------------------------------------------
-- weekly offer: only PUBLIC fields (name, nationality, age, OVR). One offer per manager and week (Sunday 00:00 Europe/Bratislava = sponsor_week_key).
create table if not exists public.academy_offers (
  id          uuid primary key default gen_random_uuid(),
  manager_id  uuid not null references auth.users (id) on delete cascade,
  week_key    date not null,
  kind        text not null check (kind in ('u19', 'u23')),
  first_name  text not null, surname text not null, country_iso2 text not null, country_name text not null,
  age         int  not null, ovr int not null,
  status      text not null default 'open' check (status in ('open', 'accepted', 'rejected', 'expired')),
  created_at  timestamptz not null default now(),
  valid_until timestamptz not null,
  decided_at  timestamptz,
  unique (manager_id, week_key)
);
create table if not exists public.academy_offer_hidden (
  offer_id uuid primary key references public.academy_offers (id) on delete cascade,
  payload  jsonb not null     -- the whole generator result (true attributes, hidden traits, aptitude, shape)
);
-- the junior: public fields only; ovr is kept up to date by training (stage 3). No row is ever changed by a season rollover.
create table if not exists public.academy_riders (
  id          uuid primary key default gen_random_uuid(),
  manager_id  uuid not null references auth.users (id) on delete cascade,
  offer_id    uuid not null unique references public.academy_offers (id),
  kind        text not null check (kind in ('u19', 'u23')),
  first_name  text not null, surname text not null, country_iso2 text not null, country_name text not null,
  joined_age  int  not null, joined_season int not null,   -- the age is DERIVED (academy_age()): joined_age + seasons since joined_season, so late training catch-up uses the right age
  ovr         int  not null,
  status      text not null default 'active' check (status in ('active', 'released', 'departed')),
  accepted_at timestamptz not null default now(),
  left_at     timestamptz
);
create index if not exists academy_riders_manager_idx on public.academy_riders (manager_id, status);
create table if not exists public.academy_rider_hidden (
  rider_id uuid primary key references public.academy_riders (id) on delete cascade,
  attributes jsonb not null, shape text not null, aptitude jsonb not null,
  potential int not null, trainability int not null, professionalism int not null, recovery int not null, vitality int not null
);
create table if not exists public.academy_ovr_history (
  id bigint generated always as identity primary key,
  rider_id uuid not null references public.academy_riders (id) on delete cascade,
  at timestamptz not null default now(), game_week int, ovr int not null, reason text not null
);
create table if not exists public.academy_events (
  id bigint generated always as identity primary key,
  manager_id uuid not null, rider_id uuid, offer_id uuid, kind text not null, created_at timestamptz not null default now()
);
create index if not exists academy_events_manager_idx on public.academy_events (manager_id, created_at);

alter table public.academy_offers enable row level security;       alter table public.academy_offer_hidden enable row level security;
alter table public.academy_riders enable row level security;       alter table public.academy_rider_hidden enable row level security;
alter table public.academy_ovr_history enable row level security;  alter table public.academy_events enable row level security;
revoke all on public.academy_offers, public.academy_offer_hidden, public.academy_riders, public.academy_rider_hidden, public.academy_ovr_history, public.academy_events from public, anon, authenticated;
-- clients may READ their own public rows; nobody can write directly; the hidden tables have no grant and no policy
grant select on public.academy_offers, public.academy_riders, public.academy_ovr_history, public.academy_events to authenticated;
drop policy if exists academy_offers_select_own on public.academy_offers;
create policy academy_offers_select_own on public.academy_offers for select to authenticated using (manager_id = auth.uid());
drop policy if exists academy_riders_select_own on public.academy_riders;
create policy academy_riders_select_own on public.academy_riders for select to authenticated using (manager_id = auth.uid());
drop policy if exists academy_ovr_history_select_own on public.academy_ovr_history;
create policy academy_ovr_history_select_own on public.academy_ovr_history for select to authenticated
  using (exists (select 1 from public.academy_riders r where r.id = rider_id and r.manager_id = auth.uid()));
drop policy if exists academy_events_select_own on public.academy_events;
create policy academy_events_select_own on public.academy_events for select to authenticated using (manager_id = auth.uid());

-- 6. rules as functions --------------------------------------------------------------------------------------------------------------
create or replace function public.academy_kind_for_league(p_league text) returns text language sql immutable as $$
  select case coalesce(p_league, 'rookie') when 'amateur' then 'u23' when 'continental' then 'u19' when 'pro' then 'u19' when 'elite' then 'u19' else null end $$;

-- effective level = min(built, league cap); admins are not limited by the league (same as upgrade_facility)
create or replace function public.academy_effective_level(p_manager uuid) returns int
language sql stable security definer set search_path = public as $$
  select case when exists (select 1 from public.admin_users a where a.user_id = p_manager)
              then least(15, coalesce(f.academy_level, 1))
              else least(coalesce(f.academy_level, 1), public.facility_league_cap(coalesce(p.league, 'rookie'))) end
    from (select 1) x left join public.player_facilities f on f.player_id = p_manager left join public.profiles p on p.id = p_manager $$;
create or replace function public.academy_season_number(p_at timestamptz) returns int language sql stable as $$ select public.season_number_of(public.season_id_at(p_at)) $$;
create or replace function public.academy_age(p_joined_age int, p_joined_season int, p_at timestamptz) returns int language sql stable as $$
  select p_joined_age + greatest(0, public.academy_season_number(p_at) - p_joined_season) $$;
create or replace function public.academy_training_bonus_pct(p_level int) returns int language sql stable security definer set search_path = public as $$
  select coalesce((public.academy_cfg('training_bonus_pct') ->> (greatest(1, least(15, p_level)) - 1))::int, 0) $$;
create or replace function public.academy_reveal_stage(p_accepted_at timestamptz, p_now timestamptz) returns int
language sql stable security definer set search_path = public as $$
  select (case when p_now - p_accepted_at >= make_interval(days => (public.academy_cfg('reveal_days') ->> 'performance')::int) then 1 else 0 end)
       + (case when p_now - p_accepted_at >= make_interval(days => (public.academy_cfg('reveal_days') ->> 'techniqueTactics')::int) then 1 else 0 end)
       + (case when p_now - p_accepted_at >= make_interval(days => (public.academy_cfg('reveal_days') ->> 'development')::int) then 1 else 0 end) $$;
revoke all on function public.academy_kind_for_league(text), public.academy_effective_level(uuid), public.academy_training_bonus_pct(int), public.academy_reveal_stage(timestamptz, timestamptz), public.academy_season_number(timestamptz), public.academy_age(int, int, timestamptz),
  public.academy_rand(), public.academy_gauss(), public.academy_normal(), public.academy_round(float8), public.academy_attr(float8), public.academy_shape_name(int),
  public.academy_shape_strong(text), public.academy_shape_weak(text), public.academy_aptitude_group(int, float8[], float8, jsonb), public.academy_aptitude(int),
  public.academy_candidate_attrs(int, jsonb, float8, float8, float8, jsonb), public.academy_potential(), public.academy_generate_candidate(text) from public, anon, authenticated;

-- 7. client RPCs (security definer; identity only from auth.uid()) -------------------------------------------------------------------
-- weekly offer: idempotent, one per manager and week. Called when the academy page opens; a repeated call returns the same offer.
-- the individual "academy founded" state of a manager (stage 7 of the owner brief 2026-12-01): created here ONLY as an empty placeholder (everybody passes);
-- migration 06 replaces it with the real check. Re-running this file never overwrites the real one.
do $stub06$ begin
  if to_regprocedure('public.academy_require_founded(uuid)') is null then
    execute $f$
      create function public.academy_require_founded(p_manager uuid)
      returns void language plpgsql security definer set search_path = public as $b$
      begin
        return;
      end;
      $b$
    $f$;
    revoke all on function public.academy_require_founded(uuid) from public, anon, authenticated;
  end if;
end $stub06$;

create or replace function public.academy_claim_weekly_offer() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); v_key date; v_league text; v_kind text; v_offer public.academy_offers; v_cand jsonb; v_id uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  select league into v_league from public.profiles where id = v_uid;
  v_kind := public.academy_kind_for_league(v_league);
  if v_kind is null then raise exception 'academy_not_available_in_league'; end if;
  perform public.academy_require_founded(v_uid);                                     -- no candidates until the manager has founded the academy
  v_key := public.sponsor_week_key(v_now);
  perform pg_advisory_xact_lock(hashtextextended('academy_offer:' || v_uid::text, 0));
  update public.academy_offers set status = 'expired', decided_at = v_now where manager_id = v_uid and status = 'open' and valid_until <= v_now;
  select * into v_offer from public.academy_offers where manager_id = v_uid and week_key = v_key;
  if found then return to_jsonb(v_offer); end if;
  v_cand := public.academy_generate_candidate(v_kind);
  insert into public.academy_offers (manager_id, week_key, kind, first_name, surname, country_iso2, country_name, age, ovr, valid_until)
    values (v_uid, v_key, v_kind, v_cand ->> 'first_name', v_cand ->> 'surname', v_cand ->> 'country_iso2', v_cand ->> 'country_name', (v_cand ->> 'age')::int, (v_cand ->> 'ovr')::int,
            ((v_key + public.academy_cfg('offer_valid_days')::int)::timestamp at time zone 'Europe/Bratislava'))
    on conflict (manager_id, week_key) do nothing returning id into v_id;
  if v_id is null then select * into v_offer from public.academy_offers where manager_id = v_uid and week_key = v_key; return to_jsonb(v_offer); end if;
  insert into public.academy_offer_hidden (offer_id, payload) values (v_id, v_cand - 'first_name' - 'surname');
  insert into public.academy_events (manager_id, offer_id, kind) values (v_uid, v_id, 'offer_created');
  select * into v_offer from public.academy_offers where id = v_id;
  return to_jsonb(v_offer);
end $$;

create or replace function public.academy_accept_offer(p_offer_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); o public.academy_offers; v_kind text; v_active int; v_h jsonb; v_rid uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  perform pg_advisory_xact_lock(hashtextextended('academy_cap:' || v_uid::text, 0));       -- capacity is checked and filled under ONE lock per manager
  select * into o from public.academy_offers where id = p_offer_id and manager_id = v_uid for update;
  if not found then raise exception 'offer_not_found'; end if;
  if o.status <> 'open' then raise exception 'offer_not_open'; end if;
  if o.valid_until <= v_now then update public.academy_offers set status = 'expired', decided_at = v_now where id = o.id; raise exception 'offer_expired'; end if;
  select public.academy_kind_for_league(league) into v_kind from public.profiles where id = v_uid;
  if v_kind is distinct from o.kind then raise exception 'academy_not_available_in_league'; end if;
  perform public.academy_require_founded(v_uid);
  select count(*) into v_active from public.academy_riders where manager_id = v_uid and status = 'active';
  if v_active >= (public.academy_cfg('capacity'))::int then raise exception 'academy_full'; end if;
  select payload into v_h from public.academy_offer_hidden where offer_id = o.id;
  insert into public.academy_riders (manager_id, offer_id, kind, first_name, surname, country_iso2, country_name, joined_age, joined_season, ovr, accepted_at)
    values (v_uid, o.id, o.kind, o.first_name, o.surname, o.country_iso2, o.country_name, o.age, public.academy_season_number(v_now), o.ovr, v_now) returning id into v_rid;
  insert into public.academy_rider_hidden (rider_id, attributes, shape, aptitude, potential, trainability, professionalism, recovery, vitality)
    values (v_rid, v_h -> 'attributes', v_h ->> 'shape', v_h -> 'aptitude', (v_h #>> '{hidden,potential}')::int, (v_h #>> '{hidden,trainability}')::int,
            (v_h #>> '{hidden,professionalism}')::int, (v_h #>> '{hidden,recovery}')::int, (v_h #>> '{hidden,vitality}')::int);
  insert into public.academy_ovr_history (rider_id, at, game_week, ovr, reason) values (v_rid, v_now, public.game_week_index(v_now), o.ovr, 'joined');
  update public.academy_offers set status = 'accepted', decided_at = v_now where id = o.id;
  insert into public.academy_events (manager_id, rider_id, offer_id, kind) values (v_uid, v_rid, o.id, 'offer_accepted');
  return jsonb_build_object('rider_id', v_rid);
end $$;

create or replace function public.academy_reject_offer(p_offer_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); n int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  update public.academy_offers set status = 'rejected', decided_at = v_now where id = p_offer_id and manager_id = v_uid and status = 'open' and valid_until > v_now;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'offer_not_open'; end if;
  insert into public.academy_events (manager_id, offer_id, kind) values (v_uid, p_offer_id, 'offer_rejected');
end $$;

-- releasing a junior frees the slot. No refund and no payment exist yet (finance is not part of this stage).
create or replace function public.academy_release_junior(p_rider_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); n int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  perform pg_advisory_xact_lock(hashtextextended('academy_cap:' || v_uid::text, 0));
  update public.academy_riders set status = 'released', left_at = v_now where id = p_rider_id and manager_id = v_uid and status = 'active';
  get diagnostics n = row_count;
  if n = 0 then raise exception 'junior_not_found'; end if;
  insert into public.academy_events (manager_id, rider_id, kind) values (v_uid, p_rider_id, 'junior_released');
end $$;

-- the page: everything the client may see. True attributes of a group appear ONLY after its real-day threshold; Potential and the other hidden
-- traits never; the development group is an estimate (star band of Potential and a 3-step band of Trainability).
create or replace function public.academy_my_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); v_league text; v_kind text; v_built int; v_eff int; v_cap int; v_active int; v_key date; v_offer public.academy_offers;
  v_j jsonb := '[]'::jsonb; r record; v_st int; v_days int; v_attrs jsonb; v_rev jsonb; v_hist jsonb; rd jsonb := public.academy_cfg('reveal_days');
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then return jsonb_build_object('enabled', false); end if;
  select league into v_league from public.profiles where id = v_uid;
  v_kind := public.academy_kind_for_league(v_league);
  select coalesce(academy_level, 1) into v_built from public.player_facilities where player_id = v_uid;
  v_built := coalesce(v_built, 1); v_eff := public.academy_effective_level(v_uid); v_cap := public.academy_cfg('capacity')::int;
  select count(*) into v_active from public.academy_riders where manager_id = v_uid and status = 'active';
  v_key := public.sponsor_week_key(v_now);
  select * into v_offer from public.academy_offers where manager_id = v_uid and week_key = v_key and status = 'open' and valid_until > v_now;
  for r in select * from public.academy_riders where manager_id = v_uid and status = 'active' order by accepted_at loop
    v_st := public.academy_reveal_stage(r.accepted_at, v_now); v_days := floor(extract(epoch from (v_now - r.accepted_at)) / 86400)::int;
    select h.attributes into v_attrs from public.academy_rider_hidden h where h.rider_id = r.id;
    v_rev := '{}'::jsonb;
    if v_st >= 1 then v_rev := v_rev || (select coalesce(jsonb_object_agg(k, v_attrs -> k), '{}'::jsonb) from unnest(array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration']) k); end if;
    if v_st >= 2 then v_rev := v_rev || (select coalesce(jsonb_object_agg(k, v_attrs -> k), '{}'::jsonb)
        from unnest(array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface','positioning','attackTiming','reaction','energyManagement','breakawaySkill','experience']) k); end if;
    select coalesce(jsonb_agg(jsonb_build_object('at', at, 'ovr', ovr, 'reason', reason) order by id), '[]'::jsonb) into v_hist from public.academy_ovr_history where rider_id = r.id;
    v_j := v_j || jsonb_build_object('id', r.id, 'kind', r.kind, 'first_name', r.first_name, 'surname', r.surname, 'country_iso2', r.country_iso2, 'country_name', r.country_name,
      'age', public.academy_age(r.joined_age, r.joined_season, v_now), 'ovr', r.ovr, 'accepted_at', r.accepted_at, 'days_in_academy', v_days, 'reveal_stage', v_st, 'attributes', v_rev, 'ovr_history', v_hist,
      'reveal_at', jsonb_build_object('performance', r.accepted_at + make_interval(days => (rd ->> 'performance')::int),
                                      'techniqueTactics', r.accepted_at + make_interval(days => (rd ->> 'techniqueTactics')::int),
                                      'development', r.accepted_at + make_interval(days => (rd ->> 'development')::int)),
      'development', case when v_st >= 3 then (select jsonb_build_object('potential_stars', public.potential_to_stars(h.potential),
          'trainability_band', case when h.trainability < 40 then 'low' when h.trainability < 65 then 'medium' else 'high' end)
          from public.academy_rider_hidden h where h.rider_id = r.id) else null end);
  end loop;
  return jsonb_build_object('enabled', true, 'kind', v_kind, 'available', v_kind is not null, 'built_level', v_built, 'effective_level', v_eff,
    'training_bonus_pct', public.academy_training_bonus_pct(v_eff), 'capacity', v_cap, 'occupied', v_active,
    'next_offer_at', ((v_key + 7)::timestamp at time zone 'Europe/Bratislava'), 'offer', case when v_offer.id is null then null else to_jsonb(v_offer) end, 'juniors', v_j);
end $$;

revoke all on function public.academy_claim_weekly_offer(), public.academy_accept_offer(uuid), public.academy_reject_offer(uuid), public.academy_release_junior(uuid), public.academy_my_overview() from public, anon;
grant execute on function public.academy_claim_weekly_offer(), public.academy_accept_offer(uuid), public.academy_reject_offer(uuid), public.academy_release_junior(uuid), public.academy_my_overview() to authenticated;

commit;


-- ======== 20261130_03_academy_training ========
-- ============================================================================
-- Youth academy, stage 3: automatic weekly training of the juniors (Development V2 core), OVR history, due-training catch-up, the real
-- "process due events BEFORE a parameter changes" hook. Owner decisions O-A8 (trainer coefficient 1.00) and O-A9 (readiness 100, no fatigue).
-- NOT RUN anywhere except the isolated test database. Rollback: supabase/diagnostics/academy/ROLLBACK_academy_training.sql
--
-- Training rule (brief sections 8-10, TESTING values in public.academy_config):
--   * every completed game week (race weeks too), basic capacity 75 %, readiness 100 (no fatigue / energy), no Training Center multiplier,
--   * the weekly budget of Development V2 is multiplied by (1 + academy bonus of the EFFECTIVE level) x trainer coefficient (1.00),
--   * all 13 trainable attributes (7 performance + 6 technique) are trained by the same V2 maths; the natural shape and the individual aptitude profile decide
--     the different speed; tactics and experience are not trained here; OVR is recalculated after each training (the one F4 formula),
--   * first trained week = the first game week that STARTS after the junior joined; a week is trained when it is over (Monday 00:00 UTC to Monday 00:00 UTC),
--   * a junior trains while his age (derived: joined age + seasons since joining) is not above the category limit.
-- Fairness: nothing stores the history of league or facility levels, so a late catch-up uses the CURRENT values. That is why the hook below runs
-- the due weeks BEFORE a league change or a facility change; a missed training can never earn a bonus from a later upgrade.
-- ============================================================================
begin;

do $guard$ begin
  if to_regclass('public.academy_riders') is null then raise exception 'run 20261130_02_academy_foundation.sql first'; end if;
end $guard$;

-- a designated successor (stage 6) may keep training and racing one year longer than the category limit (successor_extra_years) while the age limit allows; the flag is set by stage 6.
alter table public.academy_riders add column if not exists is_successor boolean not null default false;

create table if not exists public.academy_training_progress (
  rider_id uuid not null references public.academy_riders (id) on delete cascade,
  attribute text not null, progress float8 not null default 0, primary key (rider_id, attribute)
);
create table if not exists public.academy_training_log (
  rider_id uuid not null references public.academy_riders (id) on delete cascade,
  game_week int not null, season_id text not null, week_number int not null,
  applied_at timestamptz not null default now(),
  effective_level int not null, bonus_pct int not null, trainer_coefficient float8 not null,
  ovr_before int not null, ovr_after int not null,
  primary key (rider_id, game_week)                      -- one training per junior and game week: the catch-up is idempotent
);
alter table public.academy_training_progress enable row level security; alter table public.academy_training_log enable row level security;
revoke all on public.academy_training_progress, public.academy_training_log from public, anon, authenticated;
grant select on public.academy_training_log to authenticated;
drop policy if exists academy_training_log_select_own on public.academy_training_log;
create policy academy_training_log_select_own on public.academy_training_log for select to authenticated
  using (exists (select 1 from public.academy_riders r where r.id = rider_id and r.manager_id = auth.uid()));

-- start of a game week (Monday 00:00 UTC)
create or replace function public.academy_week_start(p_game_week int) returns timestamptz language sql stable as $$
  select ((public.game_season_one_start() + p_game_week * 7)::timestamp at time zone 'utc') $$;

-- ONE training week of one junior (the Development V2 step of apply_development_plan_v2, with the academy parameters).
-- Constants mirror DEV_CONFIG exactly like the V2 function does; parity with TypeScript weeklyTraining() is tested by supabase/tests/academy_training.test.sh.
create or replace function public.academy_train_week(p_rider uuid, p_game_week int, p_level int, p_trainer float8)
returns int
language plpgsql
volatile security definer set search_path = public
as $$
declare
  c_threshold constant float8 := 12;      c_max constant float8 := 200;
  c_budget constant float8 := 93.72;
  c_sh_main constant float8 := 0.58;      c_sh_supp constant float8 := 0.18;   c_sh_op constant float8 := 0.14;   c_sh_ot constant float8 := 0.10;
  c_ratio_main constant float8[] := array[1.15, 0.95, 0.75]; c_ratio_supp constant float8[] := array[0.85, 0.45];
  c_tech_all constant text[] := array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface'];
  c_tech_weekly_max constant int := 4;
  c_w_tr constant float8 := 0.30;         c_w_pr constant float8 := 0.15;      c_gmin constant float8 := 0.6; c_gmax constant float8 := 1.5;
  c_cap_base constant float8 := 80;       c_cap_slope constant float8 := 1.5; c_cap_exp constant float8 := 2;
  c_soft_off constant float8 := 10;       c_soft_w constant float8 := 7;
  c_room_tech_span constant float8 := 60; c_room_tech_min constant float8 := 0.1;
  c_apt_phys constant float8 := 30; c_tech_cap_base constant float8 := 160; c_tech_cap_spread constant float8 := 40;
  v_cfg jsonb := public.academy_cfg('training');
  v_at timestamptz := public.academy_week_start(p_game_week);
  v_joined_age int; v_joined_season int; v_age int; v_attrs jsonb; v_shape text; v_apt jsonb; v_po float8; v_tr float8; v_pr float8; v_plan int;
  v_bonus float8; v_budget float8; v_a float8; v_eff float8; v_g float8; v_al float8; v_alt float8; v_cap0 float8;
  v_phys text[]; v_tech text[]; v_attr text; v_i int; v_gap int; v_cur float8; v_room float8; v_raw float8; v_prog float8; v_total float8; v_gain int; v_new float8;
  v_share float8; v_rsum float8; v_aptv float8; v_techcap float8; v_before int; v_after int;
begin
  select r.joined_age, r.joined_season, h.attributes, h.shape, h.aptitude, h.potential, h.trainability, h.professionalism
    into v_joined_age, v_joined_season, v_attrs, v_shape, v_apt, v_po, v_tr, v_pr
    from public.academy_riders r join public.academy_rider_hidden h on h.rider_id = r.id where r.id = p_rider for update of h;
  if v_attrs is null then raise exception 'junior_not_found'; end if;
  v_age := public.academy_age(v_joined_age, v_joined_season, v_at);
  v_plan := public.dev_shape_plan(v_shape);
  v_before := public.rider_overall_rating(v_attrs);
  v_bonus := public.academy_training_bonus_pct(p_level) / 100.0;
  v_budget := c_budget * (1 + v_bonus) * p_trainer;
  v_a := (v_cfg ->> 'capacity')::float8;                                           -- basic mode capacity 75 %
  v_eff := public.dev_efficiency(((v_cfg ->> 'readiness')::numeric), true)::float8; -- readiness 100 -> 1.0
  v_g := greatest(c_gmin, least(c_gmax, 1 + c_w_tr * (v_tr - 50) / 50 + c_w_pr * (v_pr - 50) / 50));
  v_al := case when v_age <= 19 then 1.30 when v_age <= 22 then 1.20 when v_age <= 25 then 1.10 when v_age <= 28 then 1.00 when v_age <= 31 then 0.80 when v_age <= 34 then 0.55 else 0.30 end;
  v_alt := (1 + v_al) / 2;
  v_cap0 := c_cap_base + c_cap_slope * 100 * power(v_po / 100, c_cap_exp);
  v_phys := public.dev_plan_phys(v_plan); v_tech := public.dev_plan_tech(v_plan);

  foreach v_attr in array array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'] loop
    v_i := array_position(v_phys, v_attr);
    select sum(x) into v_rsum from unnest(c_ratio_main) x;
    v_share := case when v_i is null then c_sh_op / 4 else c_sh_main * c_ratio_main[v_i] / v_rsum end;
    v_gap := public.dev_attribute_gap(v_shape, v_attr);
    v_cur := (v_attrs ->> v_attr)::float8;
    v_aptv := coalesce((v_apt ->> v_attr)::float8, 0);
    v_room := public.dev_phys_room(v_cur, v_cap0 - v_gap + c_apt_phys * v_aptv, v_age);
    v_raw := v_budget * v_a * v_share * v_eff * v_g * v_al * v_room;                  -- no Training Center factor
    insert into public.academy_training_progress (rider_id, attribute, progress) values (p_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.academy_training_progress where rider_id = p_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int);
    v_new := v_cur + v_gain;
    update public.academy_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end
      where rider_id = p_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
  end loop;

  foreach v_attr in array c_tech_all loop
    v_i := array_position(v_tech, v_attr);
    select sum(x) into v_rsum from unnest(c_ratio_supp) x;
    v_share := case when v_i is null then c_sh_ot / 4 else c_sh_supp * c_ratio_supp[v_i] / v_rsum end;
    v_cur := (v_attrs ->> v_attr)::float8;
    v_room := greatest(c_room_tech_min, least(1, (c_max - v_cur) / c_room_tech_span));
    if v_apt ? v_attr then
      v_techcap := c_tech_cap_base + c_tech_cap_spread * (v_apt ->> v_attr)::float8;
      v_room := case when v_cur >= c_max then 0 else v_room / (1 + exp((v_cur - (v_techcap - c_soft_off)) / c_soft_w)) end;
    end if;
    v_raw := v_budget * v_a * v_share * v_eff * v_g * v_alt * v_room;
    insert into public.academy_training_progress (rider_id, attribute, progress) values (p_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.academy_training_progress where rider_id = p_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int, c_tech_weekly_max);
    v_new := v_cur + v_gain;
    update public.academy_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end
      where rider_id = p_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
  end loop;

  v_after := public.rider_overall_rating(v_attrs);
  update public.academy_rider_hidden set attributes = v_attrs where rider_id = p_rider;
  update public.academy_riders set ovr = v_after where id = p_rider;
  insert into public.academy_training_log (rider_id, game_week, season_id, week_number, effective_level, bonus_pct, trainer_coefficient, ovr_before, ovr_after)
    values (p_rider, p_game_week, 'season-' || (p_game_week / 10 + 1), p_game_week % 10 + 1, p_level, public.academy_training_bonus_pct(p_level), p_trainer, v_before, v_after);
  insert into public.academy_ovr_history (rider_id, at, game_week, ovr, reason) values (p_rider, public.academy_week_start(p_game_week + 1), p_game_week, v_after, 'training');
  return v_after;
end;
$$;

-- hook point of stage 5: created here ONLY if missing (an empty placeholder); migration 04 replaces it. Re-running this file never overwrites the real one.
do $stub$ begin
  if to_regprocedure('public.academy_after_training_week(uuid,integer,boolean)') is null then
    execute $f$
      create function public.academy_after_training_week(p_junior uuid, p_game_week int, p_may_race boolean)
      returns void language plpgsql security definer set search_path = public as $b$
      begin
        return;
      end;
      $b$
    $f$;
    revoke all on function public.academy_after_training_week(uuid, integer, boolean) from public, anon, authenticated;
  end if;
end $stub$;

-- hook point of stage 6 (age departure): same placeholder rule as above, migration 05 replaces it.
do $stub2$ begin
  if to_regprocedure('public.academy_after_due_junior(uuid)') is null then
    execute $f$
      create function public.academy_after_due_junior(p_junior uuid)
      returns void language plpgsql security definer set search_path = public as $b$
      begin
        return;
      end;
      $b$
    $f$;
    revoke all on function public.academy_after_due_junior(uuid) from public, anon, authenticated;
  end if;
end $stub2$;

-- every due training of ONE manager, oldest first, idempotent (the log primary key) and serialised per manager.
create or replace function public.academy_process_due(p_manager uuid)
returns int
language plpgsql
volatile security definer set search_path = public
as $$
declare
  v_now timestamptz := clock_timestamp(); v_current int := public.game_week_index(clock_timestamp()); v_level int; v_trainer float8 := (public.academy_cfg('training') ->> 'trainerCoefficient')::float8;
  j record; w int; v_first int; v_last int; v_n int := 0; v_max int; v_extra int; v_age int;
begin
  perform pg_advisory_xact_lock(hashtextextended('academy_train:' || p_manager::text, 0));
  v_level := public.academy_effective_level(p_manager);
  for j in select * from public.academy_riders where manager_id = p_manager and status = 'active' order by accepted_at, id loop
    v_max := (public.academy_cfg('max_age') ->> j.kind)::int;
    v_extra := case when j.is_successor then (public.academy_cfg('successor_extra_years'))::int else 0 end;
    v_first := public.game_week_index(j.accepted_at) + 1;           -- the first game week that starts after he joined
    v_first := greatest(v_first, coalesce((select max(game_week) from public.academy_training_log where rider_id = j.id), -1) + 1);   -- weeks are trained in order, so never walk the whole history again
    v_last := v_current - 1;                                        -- the last COMPLETED game week
    for w in v_first .. v_last loop
      v_age := public.academy_age(j.joined_age, j.joined_season, public.academy_week_start(w));
      exit when v_age > v_max + v_extra;                                  -- the successor trains one year longer
      if exists (select 1 from public.academy_training_log where rider_id = j.id and game_week = w) then continue; end if;
      perform public.academy_train_week(j.id, w, v_level, v_trainer);
      v_n := v_n + 1;
      -- junior races of that game week (stage 5); only a junior inside the age limit of his category may race (a successor too, until he passes it)
      perform public.academy_after_training_week(j.id, w, v_age <= v_max);
    end loop;
    perform public.academy_after_due_junior(j.id);                      -- stage 6: the mandatory age departure
  end loop;
  return v_n;
end;
$$;

-- the REAL hook of stage 1: due weeks are trained before a league or facility change
create or replace function public.process_manager_events_before_change(p_manager uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.academy_process_due(p_manager);
end;
$$;
revoke all on function public.process_manager_events_before_change(uuid) from public, anon, authenticated;

-- a league change (promotion / relegation, admin update, anything) first trains what is due under the OLD league.
-- FAIL-CLOSED: if the due weeks cannot be processed, the league change is REFUSED (the whole statement rolls back). Swallowing the error would let the
-- missed weeks be trained later with the NEW league cap, i.e. a wrong retroactive bonus (or loss). Nothing is lost by refusing: repeat after the cause is fixed.
create or replace function public.academy_profiles_league_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.league is distinct from old.league then
    perform public.academy_process_due(old.id);
  end if;
  return new;
end;
$$;
drop trigger if exists academy_profiles_league_guard on public.profiles;
create trigger academy_profiles_league_guard before update of league on public.profiles for each row execute function public.academy_profiles_league_guard();

-- client call: the page trains what is due before it shows anything. Nothing about the result is trusted from the client (no arguments).
create or replace function public.academy_process_my_training() returns int
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  return public.academy_process_due(v_uid);
end;
$$;

-- releasing a junior must first train the weeks he really spent in the academy
create or replace function public.academy_release_junior(p_rider_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); n int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  perform public.academy_process_due(v_uid);
  perform pg_advisory_xact_lock(hashtextextended('academy_cap:' || v_uid::text, 0));
  update public.academy_riders set status = 'released', left_at = v_now where id = p_rider_id and manager_id = v_uid and status = 'active';
  get diagnostics n = row_count;
  if n = 0 then raise exception 'junior_not_found'; end if;
  insert into public.academy_events (manager_id, rider_id, kind) values (v_uid, p_rider_id, 'junior_released');
end;
$$;

revoke all on function public.academy_week_start(int), public.academy_train_week(uuid, int, int, float8), public.academy_process_due(uuid), public.academy_profiles_league_guard() from public, anon, authenticated;
revoke all on function public.academy_process_my_training(), public.academy_release_junior(uuid) from public, anon;
grant execute on function public.academy_process_my_training(), public.academy_release_junior(uuid) to authenticated;

commit;


-- ======== 20261130_04_academy_junior_races ========
-- ============================================================================
-- Youth academy, stage 5: junior races. Owner rules (2026-12-01): ONLY real juniors (no computer riders), automatic registration, experience +2 for a finished
-- Tour (+1 unfinished, 0 did-not-start: prepared in the data, NOT produced - no withdrawal mechanism exists yet). TESTING values live in academy_config.
-- NOT RUN anywhere except the isolated test database. Rollback: supabase/diagnostics/academy/ROLLBACK_academy_junior_races.sql
--
--  1. WHO STARTS = the state of the academy at the moment the MAIN rider is registered. An AFTER INSERT trigger on tour_registrations writes one entry
--     ('registered') for every active junior who was already in the academy at that moment (accepted_at <= registered_at) and is inside the age limit of his
--     category in the Tour week. A junior accepted later waits for the next Tour. A successor races while he is inside the age limit. The registration
--     never fails because of the academy (any error is only a warning). The entry is cancelled when the registration is deleted before the Tour week is
--     over, or the junior leaves the academy (released / departed).
--  2. RESULT per entry (simple, deterministic, TESTING; no race simulation): for every stage of the Tour the junior gets
--       score = BaseSegmentSkill(attributes, terrain of the stage)  +  noise
--     BaseSegmentSkill uses the weight tables of the race engine (packages/race-engine config/segmentSkills.ts, copied into academy_config, parity tested),
--     the stage profile comes from data/tours.ts (copied, parity tested), noise = uniform [-1, 1] * amplitude, derived from a hash of (entry, stage):
--     the SAME every time, never re-drawn by a page load. The scores are stored once, when the Tour week is processed, from the attributes at the end of that week
--     (before the experience of the Tour itself). Stage order and overall order are ranked from the stored scores (overall = sum of the stage scores,
--     equal sum = equal place), per Tour, season and category.
--  3. The ranking is shown only when it is FINAL (no entry of the group waits for processing). Reading results processes only the viewer's own juniors and
--     a bounded batch (academy_config 'finalize_batch') of the managers that still wait in the Tours the viewer took part in - never "everybody".
--     The set of participants is fixed when the Tour week starts (entries exist only from registrations before it), so the final order never changes.
-- ============================================================================
begin;

do $guard$ begin
  if to_regclass('public.academy_training_log') is null then raise exception 'run 20261130_03_academy_training.sql first'; end if;
  if to_regclass('public.tour_registrations') is null or to_regclass('public.tour_schedule') is null then raise exception 'tour_registrations / tour_schedule missing'; end if;
end $guard$;

insert into public.academy_config (key, value, note) values
  ('experience_per_tour', '{"finished":2,"dnf":1,"dns":0}', 'TESTING: experience per Tour of a junior (owner 2026-12-01: +2 finished, +1 unfinished)'),
  ('race_weights', '{"flat":{"flat":40,"endurance":22,"energyManagement":12,"positioning":10,"packRiding":8,"experience":8},"hilly":{"hills":38,"endurance":20,"climbing":12,"acceleration":10,"energyManagement":10,"positioning":5,"experience":5},"mountain":{"climbing":52,"endurance":20,"acceleration":8,"energyManagement":10,"positioning":5,"experience":5},"classics":{"hills":25,"endurance":20,"flat":15,"acceleration":10,"positioning":10,"roughSurface":10,"packRiding":5,"bikeHandling":5}}', 'copy of SEGMENT_SKILL_WEIGHTS of the race engine (flat / hilly / mountain / classics); parity tested'),
  ('race_noise', '{"amplitude":4}', 'TESTING: junior stage result = BaseSegmentSkill + uniform(-1,1) * amplitude (attribute points)'),
  ('tour_stage_profiles', '{"danube-tour":["flat","hilly","flat","mountain","mountain"],"coastal-tour":["flat","flat","flat","hilly","flat"],"highlands-tour":["flat","hilly","mountain","mountain","mountain"],"northern-crown-tour":["flat","hilly","flat"],"silver-horizon-tour":["flat","hilly","flat"]}', 'copy of the stage profiles of data/tours.ts; parity tested'),
  ('finalize_batch', '{"managers":20}', 'TESTING: at most this many waiting managers are processed per Tour and per results request')
on conflict (key) do nothing;

create table if not exists public.academy_tour_entries (
  id          uuid primary key default gen_random_uuid(),
  junior_id   uuid not null references public.academy_riders (id) on delete cascade,
  registration_id uuid references public.tour_registrations (id) on delete set null,
  season_id   text not null, tour_id text not null, game_week int not null,
  kind        text not null check (kind in ('u19', 'u23')),
  status      text not null default 'registered' check (status in ('registered', 'finished', 'dnf', 'dns')),
  experience_gained int not null default 0 check (experience_gained >= 0),
  ovr_at_race int,
  registered_at timestamptz not null,        -- when the MAIN rider registered (the junior follows that registration)
  created_at  timestamptz not null default now(),
  unique (junior_id, season_id, tour_id)
);
create index if not exists academy_tour_entries_tour_idx on public.academy_tour_entries (season_id, tour_id, kind, status);
create index if not exists academy_tour_entries_registration_idx on public.academy_tour_entries (registration_id) where status = 'registered';
-- stage scores: stored once, never shown (they are derived from hidden attributes); only the PLACES leave the database
create table if not exists public.academy_tour_stage_scores (
  entry_id uuid not null references public.academy_tour_entries (id) on delete cascade,
  stage_number int not null, score float8 not null,
  primary key (entry_id, stage_number)
);
alter table public.academy_tour_entries enable row level security;
alter table public.academy_tour_stage_scores enable row level security;
revoke all on public.academy_tour_entries, public.academy_tour_stage_scores from public, anon, authenticated;
grant select on public.academy_tour_entries to authenticated;
drop policy if exists academy_tour_entries_select_own on public.academy_tour_entries;
create policy academy_tour_entries_select_own on public.academy_tour_entries for select to authenticated
  using (exists (select 1 from public.academy_riders r where r.id = junior_id and r.manager_id = auth.uid()));

create or replace function public.academy_experience_for(p_status text) returns int language sql stable security definer set search_path = public as $$
  select coalesce((public.academy_cfg('experience_per_tour') ->> p_status)::int, 0) $$;

-- the same noise for the same (entry, stage), always: uniform in [-1, 1]
create or replace function public.academy_race_noise(p_entry uuid, p_stage int) returns float8
language sql immutable security definer set search_path = public as $$
  select ((((hashtextextended(p_entry::text || ':' || p_stage::text, 7) % 2000001) + 2000001) % 2000001)::float8 / 1000000.0) - 1.0 $$;

-- BaseSegmentSkill of the engine for a stage profile (flat / hilly / mountain / classics) + the deterministic noise
create or replace function public.academy_stage_score(p_attrs jsonb, p_difficulty text, p_entry uuid, p_stage int) returns float8
language sql stable security definer set search_path = public as $$
  select round((coalesce((select sum(coalesce((p_attrs ->> w.key)::float8, 0) * w.value::float8) / 100.0
                            from jsonb_each_text(public.academy_cfg('race_weights') -> p_difficulty) w), 0)
         + public.academy_race_noise(p_entry, p_stage) * (public.academy_cfg('race_noise') ->> 'amplitude')::float8)::numeric, 3)::float8 $$;
revoke all on function public.academy_experience_for(text), public.academy_race_noise(uuid, int), public.academy_stage_score(jsonb, text, uuid, int) from public, anon, authenticated;

-- 1. the registration of the main rider takes a snapshot of the academy. Never blocks the registration (a failure is only a warning).
create or replace function public.academy_registration_snapshot() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_manager uuid; v_week int; v_gw int; v_start timestamptz;
begin
  begin
    select player_id into v_manager from public.riders where id = new.rider_id;
    if v_manager is null or not exists (select 1 from public.academy_riders where manager_id = v_manager and status = 'active') then return new; end if;
    select week_number into v_week from public.tour_schedule where tour_id = new.tour_id;
    if v_week is null then return new; end if;
    v_gw := (public.season_number_of(new.season_id) - 1) * 10 + v_week - 1;
    v_start := public.academy_week_start(v_gw);
    if new.registered_at >= v_start then return new; end if;         -- a started Tour can no longer be joined
    insert into public.academy_tour_entries (junior_id, registration_id, season_id, tour_id, game_week, kind, registered_at)
      select j.id, new.id, new.season_id, new.tour_id, v_gw, j.kind, new.registered_at
        from public.academy_riders j
       where j.manager_id = v_manager and j.status = 'active' and j.accepted_at <= new.registered_at
         and public.academy_age(j.joined_age, j.joined_season, v_start) <= (public.academy_cfg('max_age') ->> j.kind)::int
      on conflict (junior_id, season_id, tour_id) do nothing;
  exception when others then
    raise warning 'academy registration snapshot failed (registration kept): %', sqlerrm;
  end;
  return new;
end;
$$;
drop trigger if exists academy_registration_snapshot on public.tour_registrations;
create trigger academy_registration_snapshot after insert on public.tour_registrations for each row execute function public.academy_registration_snapshot();
revoke all on function public.academy_registration_snapshot() from public, anon, authenticated;

-- a registration of the main rider is a "parameter" too: the due weeks are processed BEFORE it is deleted (fail-closed), then the entries that are still
-- waiting for their Tour are cancelled. Cascades (account / rider deletion) are skipped: their waiting entries are cancelled when they are processed.
create or replace function public.academy_registration_delete_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_manager uuid;
begin
  if pg_trigger_depth() > 1 then return old; end if;
  select player_id into v_manager from public.riders where id = old.rider_id;
  if v_manager is not null and exists (select 1 from public.academy_riders where manager_id = v_manager and status = 'active') then
    perform public.academy_process_due(v_manager);
  end if;
  delete from public.academy_tour_entries where registration_id = old.id and status = 'registered';
  return old;
end;
$$;
drop trigger if exists academy_registration_delete_guard on public.tour_registrations;
create trigger academy_registration_delete_guard before delete on public.tour_registrations for each row execute function public.academy_registration_delete_guard();
revoke all on function public.academy_registration_delete_guard() from public, anon, authenticated;

-- a junior who leaves the academy (released, departed): a Tour that has NOT started yet is cancelled (he no longer starts); a Tour that has ALREADY started
-- (its game week is the current one or older) is raced NOW with what he has, so his result is kept and the group never waits for him. A result that
-- already exists is never touched.
create or replace function public.academy_junior_left_cancel_entries() returns trigger
language plpgsql security definer set search_path = public as $$
declare e record; v_gw int := public.game_week_index(clock_timestamp()); v_max int := (public.academy_cfg('max_age') ->> new.kind)::int;
begin
  for e in select id, game_week from public.academy_tour_entries where junior_id = new.id and status = 'registered' order by game_week loop
    if e.game_week > v_gw then
      delete from public.academy_tour_entries where id = e.id;
    else
      perform public.academy_after_training_week(new.id, e.game_week, public.academy_age(new.joined_age, new.joined_season, public.academy_week_start(e.game_week)) <= v_max);
    end if;
  end loop;
  return new;
end;
$$;
drop trigger if exists academy_junior_left_cancel_entries on public.academy_riders;
create trigger academy_junior_left_cancel_entries after update of status on public.academy_riders
  for each row when (old.status = 'active' and new.status <> 'active') execute function public.academy_junior_left_cancel_entries();
revoke all on function public.academy_junior_left_cancel_entries() from public, anon, authenticated;

-- 2. the step after one trained week: if the junior has an entry for the Tour of that game week, he races it now.
create or replace function public.academy_after_training_week(p_junior uuid, p_game_week int, p_may_race boolean)
returns void
language plpgsql
volatile security definer set search_path = public
as $$
declare
  e public.academy_tour_entries; v_attrs jsonb; v_exp int; v_gain int; v_ovr int; v_prof jsonb; i int;
begin
  select * into e from public.academy_tour_entries where junior_id = p_junior and game_week = p_game_week and status = 'registered' for update;
  if not found then return; end if;
  if not p_may_race or e.registration_id is null then delete from public.academy_tour_entries where id = e.id; return; end if;   -- over the age limit / registration gone
  select attributes into v_attrs from public.academy_rider_hidden where rider_id = p_junior for update;
  v_prof := public.academy_cfg('tour_stage_profiles') -> e.tour_id;
  for i in 0 .. coalesce(jsonb_array_length(v_prof), 0) - 1 loop
    insert into public.academy_tour_stage_scores (entry_id, stage_number, score) values (e.id, i + 1, public.academy_stage_score(v_attrs, v_prof ->> i, e.id, i + 1));
  end loop;
  v_gain := public.academy_experience_for('finished');            -- everybody who starts finishes (no withdrawal mechanism exists)
  v_exp := least(200, (v_attrs ->> 'experience')::int + v_gain);
  v_attrs := jsonb_set(v_attrs, '{experience}', to_jsonb(v_exp));
  v_ovr := public.rider_overall_rating(v_attrs);
  update public.academy_rider_hidden set attributes = v_attrs where rider_id = p_junior;
  update public.academy_riders set ovr = v_ovr where id = p_junior;
  update public.academy_tour_entries set status = 'finished', experience_gained = v_gain, ovr_at_race = v_ovr where id = e.id;
  insert into public.academy_ovr_history (rider_id, at, game_week, ovr, reason) values (p_junior, public.academy_week_start(p_game_week + 1), p_game_week, v_ovr, 'tour');
end;
$$;
revoke all on function public.academy_after_training_week(uuid, integer, boolean) from public, anon, authenticated;

-- safety net: an entry of a finished game week that is STILL waiting after the manager was processed can never be raced (e.g. the junior is over the age limit
-- of his category): it is cancelled, so a group can never wait for it forever.
create or replace function public.academy_cancel_stale_entries(p_manager uuid) returns int
language plpgsql volatile security definer set search_path = public as $$
declare n int;
begin
  delete from public.academy_tour_entries e using public.academy_riders j
   where j.id = e.junior_id and j.manager_id = p_manager and e.status = 'registered' and e.game_week < public.game_week_index(clock_timestamp());
  get diagnostics n = row_count;
  return n;
end;
$$;
revoke all on function public.academy_cancel_stale_entries(uuid) from public, anon, authenticated;

-- 3. bounded completion of a Tour: only the managers of the group that still wait, at most p_limit of them (the caller passes what is left of the budget of ONE
-- request), never in parallel for one group. A manager whose training is being processed by someone else RIGHT NOW is skipped (try-lock), never waited for:
-- two readers can therefore never wait for each other (no deadlock); the skipped manager is simply picked up by a later request.
drop function if exists public.academy_finalize_group(text, text, text);
create or replace function public.academy_finalize_group(p_season text, p_tour text, p_kind text, p_limit int default null) returns int
language plpgsql volatile security definer set search_path = public as $$
declare m uuid; n int := 0; v_gw int := public.game_week_index(clock_timestamp());
        v_limit int := least(coalesce(p_limit, 20), coalesce((public.academy_cfg('finalize_batch') ->> 'managers')::int, 20));
begin
  if v_limit <= 0 then return 0; end if;
  if not pg_try_advisory_xact_lock(hashtextextended('academy_finalize:' || p_season || ':' || p_tour || ':' || p_kind, 0)) then return 0; end if;
  for m in
    select j.manager_id from public.academy_tour_entries e join public.academy_riders j on j.id = e.junior_id
     where e.season_id = p_season and e.tour_id = p_tour and e.kind = p_kind and e.status = 'registered' and e.game_week < v_gw
     group by j.manager_id order by j.manager_id limit v_limit * 5          -- a bounded look-ahead: busy managers are skipped, not counted
  loop
    exit when n >= v_limit;
    if not pg_try_advisory_xact_lock(hashtextextended('academy_train:' || m::text, 0)) then continue; end if;
    perform public.academy_process_due(m); perform public.academy_cancel_stale_entries(m); n := n + 1;
  end loop;
  return n;
end;
$$;
revoke all on function public.academy_finalize_group(text, text, text, int) from public, anon, authenticated;
drop function if exists public.academy_process_all_due();       -- the unbounded version of the first draft

-- the page: upcoming Tours (snapshot of the juniors that will start) and the results of the manager's own juniors
create or replace function public.academy_my_races() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); v_up jsonb; v_res jsonb; v_gw int := public.game_week_index(clock_timestamp()); gr record;
        v_budget int := coalesce((public.academy_cfg('finalize_batch') ->> 'managers')::int, 20);       -- the TOTAL of other managers processed by this ONE request, over all groups
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then return jsonb_build_object('enabled', false); end if;
  perform public.academy_process_due(v_uid);                                       -- own juniors only
  perform public.academy_cancel_stale_entries(v_uid);
  for gr in select distinct e.season_id, e.tour_id, e.kind from public.academy_tour_entries e join public.academy_riders j on j.id = e.junior_id
            where j.manager_id = v_uid and e.status = 'finished'
              and exists (select 1 from public.academy_tour_entries x where x.season_id = e.season_id and x.tour_id = e.tour_id and x.kind = e.kind and x.status = 'registered')
            order by 1 desc, 2, 3 loop
    exit when v_budget <= 0;
    v_budget := v_budget - public.academy_finalize_group(gr.season_id, gr.tour_id, gr.kind, v_budget);   -- what is left of the budget, newest season first
  end loop;
  select coalesce(jsonb_agg(jsonb_build_object('tour_id', u.tour_id, 'week_number', u.game_week % 10 + 1, 'starts_at', public.academy_week_start(u.game_week), 'juniors', u.n) order by u.game_week), '[]'::jsonb) into v_up
    from (select e.tour_id, e.game_week, count(*) n from public.academy_tour_entries e join public.academy_riders j on j.id = e.junior_id
           where j.manager_id = v_uid and e.status = 'registered' and e.game_week >= v_gw group by e.tour_id, e.game_week) u;
  select coalesce(jsonb_agg(x order by (x ->> 'game_week')::int desc, x ->> 'last_name'), '[]'::jsonb) into v_res from (
    with mine as (
      select e.*, j.first_name, j.surname from public.academy_tour_entries e join public.academy_riders j on j.id = e.junior_id
       where j.manager_id = v_uid and e.status <> 'registered'),
    grp as (select distinct season_id, tour_id, kind from mine),
    pool as (select e.id, e.season_id, e.tour_id, e.kind from public.academy_tour_entries e join grp g using (season_id, tour_id, kind) where e.status = 'finished'),
    pending as (select g.season_id, g.tour_id, g.kind, count(*) n from grp g join public.academy_tour_entries x using (season_id, tour_id, kind) where x.status = 'registered' group by 1, 2, 3),
    tot as (select p.id, coalesce(sum(s.score), 0) total from pool p left join public.academy_tour_stage_scores s on s.entry_id = p.id group by p.id),
    overall as (select p.id, rank() over (partition by p.season_id, p.tour_id, p.kind order by t.total desc) pos, count(*) over (partition by p.season_id, p.tour_id, p.kind) n from pool p join tot t on t.id = p.id),
    srank as (select s.entry_id, s.stage_number, rank() over (partition by p.season_id, p.tour_id, p.kind, s.stage_number order by s.score desc) pos
                from public.academy_tour_stage_scores s join pool p on p.id = s.entry_id)
    select jsonb_build_object('junior_id', m.junior_id, 'first_name', m.first_name, 'last_name', m.surname, 'season_id', m.season_id, 'tour_id', m.tour_id, 'game_week', m.game_week,
             'status', m.status, 'experience_gained', m.experience_gained, 'ovr_at_race', m.ovr_at_race, 'kind', m.kind,
             'final', coalesce(pn.n, 0) = 0,
             'pending', coalesce(pn.n, 0),
             'position', case when coalesce(pn.n, 0) = 0 then o.pos end,
             'participants', case when coalesce(pn.n, 0) = 0 then o.n end,
             'stages', coalesce((select jsonb_agg(jsonb_build_object('n', st.stage_number, 'difficulty', (public.academy_cfg('tour_stage_profiles') -> m.tour_id) ->> (st.stage_number - 1),
                                'position', case when coalesce(pn.n, 0) = 0 then sr.pos end) order by st.stage_number)
                                from public.academy_tour_stage_scores st left join srank sr on sr.entry_id = st.entry_id and sr.stage_number = st.stage_number where st.entry_id = m.id), '[]'::jsonb)) as x
      from mine m left join overall o on o.id = m.id left join pending pn on pn.season_id = m.season_id and pn.tour_id = m.tour_id and pn.kind = m.kind) q;
  return jsonb_build_object('enabled', true, 'upcoming', v_up, 'results', v_res);
end;
$$;
revoke all on function public.academy_my_races() from public, anon;
grant execute on function public.academy_my_races() to authenticated;

commit;


-- ======== 20261130_05_academy_departure ========
-- ============================================================================
-- Youth academy, stage 6: mandatory age departure and the planned successor. Owner rules (2026-12-01):
--   * A U19 junior leaves the academy when he reaches age 20, a U23 junior when he reaches age 24 (age = academy_age(): joined age + seasons since he joined;
--     the transition is the START of that season).
--   * At most ONE planned successor per manager. He may stay one more year (age 20 in U19, 24 in U23), keeps training, keeps one of the three places, may race
--     only while he is inside the age limit of his category (stage 5). The manager can change or cancel the successor; an over-limit junior whose succession
--     is cancelled (or who is replaced) leaves the academy at once.
--   * The mandatory departure is meant for the transfer market, WITHOUT a penalty for an unsuccessful sale. The market and the economy do not exist yet, so the
--     SAFE TEMPORARY STATE is: status 'departed', left_reason 'age', left_at = the moment of the transition. The rider is NOT deleted (his record and hidden
--     data stay for the market stage), he does not train, does not race, and does NOT occupy a place. No price, fee or penalty exists in this migration.
--   * The automatic replacement of the main rider is NOT implemented (the contract system is not finished).
-- NOT RUN anywhere except the isolated test database. Rollback: supabase/diagnostics/academy/ROLLBACK_academy_departure.sql
-- ============================================================================
begin;

do $guard$ begin
  if to_regclass('public.academy_tour_entries') is null then raise exception 'run 20261130_04_academy_junior_races.sql first'; end if;
  if to_regprocedure('public.academy_after_due_junior(uuid)') is null then raise exception 'run 20261130_03_academy_training.sql first'; end if;
end $guard$;

alter table public.academy_riders add column if not exists left_reason text check (left_reason in ('released', 'age'));
alter table public.academy_riders add column if not exists successor_since timestamptz;
update public.academy_riders set left_reason = 'released' where status = 'released' and left_reason is null;
create unique index if not exists academy_one_successor on public.academy_riders (manager_id) where is_successor and status = 'active';

-- age limit of one junior (category limit, +extra years for the planned successor)
create or replace function public.academy_limit_of(p_kind text, p_successor boolean) returns int
language sql stable security definer set search_path = public as $$
  select (public.academy_cfg('max_age') ->> p_kind)::int + case when p_successor then (public.academy_cfg('successor_extra_years'))::int else 0 end $$;

-- the START of the first season in which the junior is older than the limit
create or replace function public.academy_over_limit_start(p_joined_age int, p_joined_season int, p_limit int) returns timestamptz
language sql stable security definer set search_path = public as $$
  select public.academy_week_start((p_limit - p_joined_age + p_joined_season) * 10) $$;

-- the safe temporary state of a departure (no deletion, no price, no penalty; the place is free again)
create or replace function public.academy_depart_junior(p_junior uuid, p_at timestamptz, p_reason text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare r public.academy_riders;
begin
  update public.academy_riders set status = 'departed', left_at = p_at, left_reason = p_reason, is_successor = false, successor_since = null
   where id = p_junior and status = 'active' returning * into r;
  if r.id is null then return; end if;
  insert into public.academy_events (manager_id, rider_id, kind) values (r.manager_id, r.id, 'junior_aged_out');
end;
$$;

-- hook of academy_process_due (migration 03): after the due weeks of a junior are trained, a junior who is over his limit departs
-- at the start of the season in which he passed it (all earlier weeks are already trained, so late catch-up is fair)
create or replace function public.academy_after_due_junior(p_junior uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare r public.academy_riders; v_limit int;
begin
  select * into r from public.academy_riders where id = p_junior and status = 'active' for update;
  if not found then return; end if;
  v_limit := public.academy_limit_of(r.kind, r.is_successor);
  if public.academy_age(r.joined_age, r.joined_season, clock_timestamp()) <= v_limit then return; end if;
  perform public.academy_depart_junior(r.id, public.academy_over_limit_start(r.joined_age, r.joined_season, v_limit), 'age');
end;
$$;
revoke all on function public.academy_limit_of(text, boolean), public.academy_over_limit_start(int, int, int), public.academy_depart_junior(uuid, timestamptz, text), public.academy_after_due_junior(uuid) from public, anon, authenticated;

-- plan / change the successor (one at a time; the previous one is replaced)
create or replace function public.academy_set_successor(p_rider_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); r public.academy_riders; prev public.academy_riders;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  perform public.academy_process_due(v_uid);                                       -- the due weeks and departures first          -- lock order everywhere: academy_train FIRST, then academy_cap
  perform pg_advisory_xact_lock(hashtextextended('academy_cap:' || v_uid::text, 0));
  select * into r from public.academy_riders where id = p_rider_id and manager_id = v_uid and status = 'active' for update;
  if not found then raise exception 'junior_not_found'; end if;
  if r.is_successor then return; end if;
  select * into prev from public.academy_riders where manager_id = v_uid and status = 'active' and is_successor for update;
  if found then
    update public.academy_riders set is_successor = false, successor_since = null where id = prev.id;
    if public.academy_age(prev.joined_age, prev.joined_season, v_now) > public.academy_limit_of(prev.kind, false) then
      perform public.academy_depart_junior(prev.id, v_now, 'age');                 -- he was over the category limit only as the successor
    end if;
    insert into public.academy_events (manager_id, rider_id, kind) values (v_uid, prev.id, 'successor_cleared');
  end if;
  update public.academy_riders set is_successor = true, successor_since = v_now where id = r.id;
  insert into public.academy_events (manager_id, rider_id, kind) values (v_uid, r.id, 'successor_set');
end;
$$;

create or replace function public.academy_clear_successor() returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); r public.academy_riders;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  perform public.academy_process_due(v_uid);          -- lock order everywhere: academy_train FIRST, then academy_cap
  perform pg_advisory_xact_lock(hashtextextended('academy_cap:' || v_uid::text, 0));
  select * into r from public.academy_riders where manager_id = v_uid and status = 'active' and is_successor for update;
  if not found then return; end if;
  update public.academy_riders set is_successor = false, successor_since = null where id = r.id;
  if public.academy_age(r.joined_age, r.joined_season, v_now) > public.academy_limit_of(r.kind, false) then
    perform public.academy_depart_junior(r.id, v_now, 'age');                      -- an over-limit junior must leave when the succession is cancelled
  end if;
  insert into public.academy_events (manager_id, rider_id, kind) values (v_uid, r.id, 'successor_cleared');
end;
$$;

-- the page: when each junior has to leave, the successor, and the juniors waiting for the (future) transfer market
create or replace function public.academy_my_departures() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); v_juniors jsonb; v_departed jsonb; v_succ uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then return jsonb_build_object('enabled', false); end if;
  perform public.academy_process_due(v_uid);
  select id into v_succ from public.academy_riders where manager_id = v_uid and status = 'active' and is_successor;
  select coalesce(jsonb_agg(jsonb_build_object(
           'junior_id', j.id, 'is_successor', j.is_successor,
           'leaves_at', public.academy_over_limit_start(j.joined_age, j.joined_season, public.academy_limit_of(j.kind, j.is_successor)),
           'leaves_age', public.academy_limit_of(j.kind, j.is_successor) + 1,
           'leaves_at_as_successor', public.academy_over_limit_start(j.joined_age, j.joined_season, public.academy_limit_of(j.kind, true)),
           'over_category_limit', public.academy_age(j.joined_age, j.joined_season, v_now) > public.academy_limit_of(j.kind, false)) order by j.accepted_at, j.id), '[]'::jsonb) into v_juniors
    from public.academy_riders j where j.manager_id = v_uid and j.status = 'active';
  select coalesce(jsonb_agg(jsonb_build_object(
           'junior_id', j.id, 'first_name', j.first_name, 'last_name', j.surname, 'country_iso2', j.country_iso2, 'country_name', j.country_name, 'kind', j.kind,
           'age', public.academy_age(j.joined_age, j.joined_season, j.left_at), 'ovr', j.ovr, 'left_at', j.left_at, 'reason', j.left_reason,
           'market_state', 'awaiting_market') order by j.left_at desc, j.id), '[]'::jsonb) into v_departed
    from public.academy_riders j where j.manager_id = v_uid and j.status = 'departed';
  return jsonb_build_object('enabled', true, 'successor_id', v_succ, 'juniors', v_juniors, 'departed', v_departed);
end;
$$;
revoke all on function public.academy_set_successor(uuid), public.academy_clear_successor(), public.academy_my_departures() from public, anon;
grant execute on function public.academy_set_successor(uuid), public.academy_clear_successor(), public.academy_my_departures() to authenticated;

commit;


-- ======== 20261201_06_academy_founding ========
-- ============================================================================
-- Youth academy: INDIVIDUAL state of a manager (owner brief "Prepínanie hlavného tímu a mládežníckej akadémie", 2026-12-01).
--   * The global feature flag (academy_settings.enabled) stays. On top of it every manager has his own state: has he FOUNDED the academy, did he postpone
--     the one-time unlock window ("Možno neskôr"), and which team did he use last (main / academy).
--   * Founding is VOLUNTARY, atomic and idempotent, allowed only in a league that has an academy (Amateur = U23; Continental, Pro, Elite = U19), the server checks
--     it. No financial condition, no price and no transaction exist yet. The academy starts at level 1 (the facility row is lazy, default 1) - founding never changes a level.
--   * Weekly candidates are created / accepted only after founding (academy_require_founded, the stub of migration 02 becomes real here).
--   * EXISTING DATA IS KEPT: every manager that already has juniors, offers or a built academy level above 1 is backfilled as FOUNDED (no data lost, nothing to
--     found again). Re-running this file repeats the backfill harmlessly.
--   * The team switch is visible only when the academy is accessible: flag ON, founded, and (the league has an academy OR the manager still has active juniors).
--     After a relegation to Rookie the juniors stay reachable; after the last one leaves the switch disappears; the built level is kept for a later promotion.
-- NOT RUN anywhere except the isolated test database. Rollback: supabase/diagnostics/academy/ROLLBACK_academy_founding.sql
-- ============================================================================
begin;

do $guard$ begin
  if to_regprocedure('public.academy_after_due_junior(uuid)') is null or to_regclass('public.academy_riders') is null then raise exception 'run migrations 20261130_02 .. _05 first'; end if;
  if to_regprocedure('public.academy_require_founded(uuid)') is null then raise exception 'run 20261130_02_academy_foundation.sql (new version) first'; end if;
end $guard$;

create table if not exists public.academy_manager_state (
  manager_id uuid primary key references auth.users (id) on delete cascade,
  founded_at timestamptz,
  prompt_dismissed_at timestamptz,
  last_team text check (last_team in ('main', 'academy')),
  updated_at timestamptz not null default now()
);
alter table public.academy_manager_state enable row level security;
revoke all on public.academy_manager_state from public, anon, authenticated;       -- no direct client access: the RPCs below are the only door

-- keep what already exists
insert into public.academy_manager_state (manager_id, founded_at)
  select m, now() from (
    select manager_id m from public.academy_riders
    union select manager_id from public.academy_offers
    union select player_id from public.player_facilities where academy_level > 1) s
  where m is not null and exists (select 1 from auth.users u where u.id = s.m)
on conflict (manager_id) do update set founded_at = coalesce(public.academy_manager_state.founded_at, excluded.founded_at);

create or replace function public.academy_is_founded(p_manager uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select founded_at is not null from public.academy_manager_state where manager_id = p_manager), false) $$;

-- the real check behind academy_claim_weekly_offer / academy_accept_offer
create or replace function public.academy_require_founded(p_manager uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.academy_is_founded(p_manager) then raise exception 'academy_not_founded'; end if;
end;
$$;

-- is the academy reachable for this manager (switch visible, /academy pages open)?
create or replace function public.academy_is_accessible(p_manager uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.academy_enabled() and public.academy_is_founded(p_manager)
     and (public.academy_kind_for_league((select league from public.profiles where id = p_manager)) is not null
          or exists (select 1 from public.academy_riders where manager_id = p_manager and status = 'active')) $$;
revoke all on function public.academy_is_founded(uuid), public.academy_require_founded(uuid), public.academy_is_accessible(uuid) from public, anon, authenticated;

-- everything the shell needs to know in ONE call
create or replace function public.academy_my_state() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_league text; v_kind text; v_on boolean; v_founded boolean; v_juniors int; v_st public.academy_manager_state; v_can boolean; v_access boolean;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  v_on := public.academy_enabled();
  select coalesce(league, 'rookie') into v_league from public.profiles where id = v_uid;
  v_kind := public.academy_kind_for_league(v_league);
  v_founded := public.academy_is_founded(v_uid);
  select count(*) into v_juniors from public.academy_riders where manager_id = v_uid and status = 'active';
  select * into v_st from public.academy_manager_state where manager_id = v_uid;
  v_can := v_on and v_kind is not null and not v_founded;
  v_access := v_on and v_founded and (v_kind is not null or v_juniors > 0);
  return jsonb_build_object('enabled', v_on, 'kind', v_kind, 'founded', v_founded, 'can_found', v_can,
    'prompt_pending', v_can and v_st.prompt_dismissed_at is null, 'accessible', v_access, 'active_juniors', v_juniors,
    'league_cap', public.facility_league_cap(v_league), 'last_team', case when v_access then coalesce(v_st.last_team, 'main') else 'main' end);
end;
$$;

-- founding: voluntary, atomic, idempotent; no price, no transaction
create or replace function public.academy_found() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_kind text; v_was boolean;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  v_kind := public.academy_kind_for_league((select league from public.profiles where id = v_uid));
  if v_kind is null then raise exception 'academy_not_available_in_league'; end if;
  perform pg_advisory_xact_lock(hashtextextended('academy_found:' || v_uid::text, 0));
  v_was := public.academy_is_founded(v_uid);
  if not v_was then
    insert into public.academy_manager_state (manager_id, founded_at) values (v_uid, clock_timestamp())
      on conflict (manager_id) do update set founded_at = clock_timestamp(), updated_at = now();
    insert into public.academy_events (manager_id, kind) values (v_uid, 'academy_founded');
  end if;
  return jsonb_build_object('founded', true, 'kind', v_kind, 'already_founded', v_was);
end;
$$;

-- "Možno neskôr": the unlock window is not shown again (founding stays possible through the facilities)
create or replace function public.academy_dismiss_prompt() returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  insert into public.academy_manager_state (manager_id, prompt_dismissed_at) values (v_uid, clock_timestamp())
    on conflict (manager_id) do update set prompt_dismissed_at = coalesce(public.academy_manager_state.prompt_dismissed_at, clock_timestamp()), updated_at = now();
end;
$$;

-- remember the last used team; 'academy' only while the academy is accessible (the server decides, not the menu)
create or replace function public.academy_set_team(p_team text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if p_team not in ('main', 'academy') then raise exception 'invalid_team'; end if;
  if p_team = 'academy' and not public.academy_is_accessible(v_uid) then raise exception 'academy_not_available'; end if;
  insert into public.academy_manager_state (manager_id, last_team) values (v_uid, p_team)
    on conflict (manager_id) do update set last_team = p_team, updated_at = now() where public.academy_manager_state.last_team is distinct from p_team;
end;
$$;
revoke all on function public.academy_my_state(), public.academy_found(), public.academy_dismiss_prompt(), public.academy_set_team(text) from public, anon;
grant execute on function public.academy_my_state(), public.academy_found(), public.academy_dismiss_prompt(), public.academy_set_team(text) to authenticated;

commit;


-- ======== 20261202_07_staff_foundation ========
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


-- ======== 20261202_08_staff_league_hook ========
-- Staff (Personál) V1, part 2: league changes (promotion unlocks professions, relegation ends careers at the GAME moment of the relegation).
-- NOT RUN anywhere except the isolated test database. Production is not touched.
--
-- WHY A TRIGGER AFTER THE LEAGUE CHANGE: a league change is applied by the system at the moment it happens (profiles.league is only ever written by
-- league_memberships_sync_profile), NOT when the manager next logs in. The academy trigger (BEFORE UPDATE) trains the weeks that are due under the OLD league;
-- this AFTER UPDATE trigger then ends the careers that the NEW league does not allow, at the moment of the change. Order in one transaction:
--   academy_profiles_league_guard (academy_train) -> staff_profiles_league_after (staff_manager)  = the project lock order, no cycle.
-- A FUTURE season-end job that applies a relegation late must call staff_apply_league_change(manager, new_league, <game moment of the relegation>) so the careers end
-- at the real game date and not at the date the job ran. The experience and salary of an ended career never change afterwards (they are computed up to ended_at).
--
-- Promotion again does NOT bring the old staff back: the careers ended for good, the manager must hire new people from new offers.
-- ROLLBACK: supabase/diagnostics/staff/ROLLBACK_staff_league_hook.sql

begin;

-- ends the careers the league does not allow, re-opens this period's offers of the professions that are unlocked again and (flag on) fills the missing offers.
-- Call it AFTER profiles.league holds the new league.
create or replace function public.staff_apply_league_change(p_manager uuid, p_new_league text, p_effective timestamptz) returns int
language plpgsql volatile security definer set search_path = public as $$
declare v_n int;
begin
  perform pg_advisory_xact_lock(hashtextextended('staff_manager:' || p_manager::text, 0));
  v_n := public.staff_end_locked(p_manager, p_new_league, p_effective);
  -- the same people stay on offer if the manager climbs back inside the same offer period (the rows are immutable, only their status returns)
  update public.staff_offers set status = 'open'
    where manager_id = p_manager and status = 'void' and period = public.sponsor_week_key(clock_timestamp()) and public.staff_profession_unlocked(profession, p_new_league);
  if public.staff_enabled() then perform public.staff_ensure_offers(p_manager, clock_timestamp()); end if;
  return v_n;
end $$;

create or replace function public.staff_profiles_league_after() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.league is distinct from old.league then
    perform public.staff_apply_league_change(new.id, new.league, clock_timestamp());
  end if;
  return new;
end $$;
drop trigger if exists staff_profiles_league_after on public.profiles;
create trigger staff_profiles_league_after after update of league on public.profiles for each row execute function public.staff_profiles_league_after();

do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('staff_apply_league_change', 'staff_profiles_league_after') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;

commit;

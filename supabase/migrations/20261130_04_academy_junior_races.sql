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

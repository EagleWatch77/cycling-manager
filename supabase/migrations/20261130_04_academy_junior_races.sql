-- ============================================================================
-- Youth academy, stage 5: junior races. Owner rules (2026-12-01): ONLY real juniors (no computer riders), automatic registration,
-- simple results, experience +2 for a finished Tour and +1 for an unfinished one (0 for did-not-start). TESTING values live in academy_config.
-- NOT RUN anywhere except the isolated test database. Rollback: supabase/diagnostics/academy/ROLLBACK_academy_junior_races.sql
--
-- Rules implemented here:
--   * A junior starts a Tour exactly when the manager's MAIN rider is registered for that Tour in that season (tour_registrations), the registration was made
--     BEFORE the Tour week began (same rule as the web: a started Tour can no longer be joined) and the junior was already in the academy before that week.
--     Nobody else starts: there are no AI / filler riders. The result lists only the real juniors who started.
--   * The Tour is "raced" when its game week is over, in chronological order together with the weekly training (academy_process_due, one transaction).
--   * Every junior who starts FINISHES (status 'finished', +2 experience). The statuses 'dnf' (+1) and 'dns' (0) are prepared in the data model and in the
--     configuration, but nothing produces them: no withdrawal mechanism is invented here.
--   * SIMPLE RESULT (TESTING, no race simulation): the order of the finishers of the same Tour, season and category is the junior's OVR right after that
--     week's training and experience (higher is better, equal OVR = equal place). It is computed when the results are read, never stored.
--   * A junior beyond the category limit and a designated successor (stage 6) do not race (they may still train: see migration 03).
--   * A registration of the main rider can no longer be deleted before the due weeks are processed (so cancelling after the Tour cannot erase a start).
-- ============================================================================
begin;

do $guard$ begin
  if to_regclass('public.academy_training_log') is null then raise exception 'run 20261130_03_academy_training.sql first'; end if;
  if to_regclass('public.tour_registrations') is null or to_regclass('public.tour_schedule') is null then raise exception 'tour_registrations / tour_schedule missing'; end if;
end $guard$;

insert into public.academy_config (key, value, note) values
  ('experience_per_tour', '{"finished":2,"dnf":1,"dns":0}', 'TESTING: experience per Tour of a junior (owner 2026-12-01: +2 finished, +1 unfinished)')
on conflict (key) do nothing;

create table if not exists public.academy_tour_entries (
  id          uuid primary key default gen_random_uuid(),
  junior_id   uuid not null references public.academy_riders (id) on delete cascade,
  season_id   text not null, tour_id text not null, game_week int not null,
  kind        text not null check (kind in ('u19', 'u23')),
  status      text not null check (status in ('finished', 'dnf', 'dns')),
  experience_gained int not null check (experience_gained >= 0),
  ovr_at_race int not null,
  registered_at timestamptz not null,        -- when the MAIN rider registered (the junior follows that registration)
  created_at  timestamptz not null default now(),
  unique (junior_id, season_id, tour_id)
);
create index if not exists academy_tour_entries_tour_idx on public.academy_tour_entries (season_id, tour_id, kind);
alter table public.academy_tour_entries enable row level security;
revoke all on public.academy_tour_entries from public, anon, authenticated;
grant select on public.academy_tour_entries to authenticated;
drop policy if exists academy_tour_entries_select_own on public.academy_tour_entries;
create policy academy_tour_entries_select_own on public.academy_tour_entries for select to authenticated
  using (exists (select 1 from public.academy_riders r where r.id = junior_id and r.manager_id = auth.uid()));

-- experience of a status (from the configuration)
create or replace function public.academy_experience_for(p_status text) returns int language sql stable security definer set search_path = public as $$
  select coalesce((public.academy_cfg('experience_per_tour') ->> p_status)::int, 0) $$;

-- the stage-5 step after one trained week: if that game week is the week of a Tour the manager's main rider is registered for, the junior starts and finishes.
create or replace function public.academy_after_training_week(p_junior uuid, p_game_week int, p_may_race boolean)
returns void
language plpgsql
volatile security definer set search_path = public
as $$
declare
  v_season text := 'season-' || (p_game_week / 10 + 1); v_week int := p_game_week % 10 + 1;
  v_start timestamptz := public.academy_week_start(p_game_week);
  r public.academy_riders; v_tour text; v_reg timestamptz; v_attrs jsonb; v_exp int; v_gain int; v_ovr int; v_entry uuid;
begin
  if not p_may_race then return; end if;
  select * into r from public.academy_riders where id = p_junior;
  -- the main rider's registration for the Tour of this week and season (the web allows at most one Tour per week: the Tours of a week never overlap)
  select tr.tour_id, tr.registered_at into v_tour, v_reg
    from public.tour_registrations tr
    join public.riders rd on rd.id = tr.rider_id
    join public.tour_schedule s on s.tour_id = tr.tour_id
   where rd.player_id = r.manager_id and tr.season_id = v_season and s.week_number = v_week and tr.registered_at < v_start
   order by tr.registered_at limit 1;
  if v_tour is null then return; end if;
  v_gain := public.academy_experience_for('finished');          -- everybody who starts finishes (no withdrawal mechanism exists)
  select attributes into v_attrs from public.academy_rider_hidden where rider_id = p_junior for update;
  v_exp := least(200, (v_attrs ->> 'experience')::int + v_gain);
  v_attrs := jsonb_set(v_attrs, '{experience}', to_jsonb(v_exp));
  v_ovr := public.rider_overall_rating(v_attrs);
  insert into public.academy_tour_entries (junior_id, season_id, tour_id, game_week, kind, status, experience_gained, ovr_at_race, registered_at)
    values (p_junior, v_season, v_tour, p_game_week, r.kind, 'finished', v_gain, v_ovr, v_reg)
    on conflict (junior_id, season_id, tour_id) do nothing returning id into v_entry;
  if v_entry is null then return; end if;                        -- already raced (idempotent)
  update public.academy_rider_hidden set attributes = v_attrs where rider_id = p_junior;
  update public.academy_riders set ovr = v_ovr where id = p_junior;
  insert into public.academy_ovr_history (rider_id, at, game_week, ovr, reason) values (p_junior, public.academy_week_start(p_game_week + 1), p_game_week, v_ovr, 'tour');
end;
$$;
revoke all on function public.academy_experience_for(text), public.academy_after_training_week(uuid, integer, boolean) from public, anon, authenticated;

-- everybody's due weeks (used before results are ranked, so the order never depends on who has opened the page yet)
create or replace function public.academy_process_all_due() returns int
language plpgsql volatile security definer set search_path = public as $$
declare m uuid; n int := 0;
begin
  for m in select distinct manager_id from public.academy_riders where status = 'active' loop n := n + public.academy_process_due(m); end loop;
  return n;
end;
$$;
revoke all on function public.academy_process_all_due() from public, anon, authenticated;

-- the page: upcoming Tours (main rider registered, still ahead) and the results of the manager's own juniors
create or replace function public.academy_my_races() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); v_season text; v_week int; v_up jsonb; v_res jsonb; v_active int; v_gw int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then return jsonb_build_object('enabled', false); end if;
  perform public.academy_process_all_due();
  v_season := public.season_id_at(v_now); v_week := public.season_week_at(v_now);
  select count(*) into v_active from public.academy_riders where manager_id = v_uid and status = 'active';
  v_gw := public.game_week_index(v_now);
  select coalesce(jsonb_agg(jsonb_build_object('tour_id', tr.tour_id, 'week_number', s.week_number,
           'starts_at', public.academy_week_start((public.season_number_of(tr.season_id) - 1) * 10 + s.week_number - 1), 'juniors', (
             select count(*) from public.academy_riders j where j.manager_id = v_uid and j.status = 'active'
               and public.academy_age(j.joined_age, j.joined_season, public.academy_week_start((public.season_number_of(tr.season_id) - 1) * 10 + s.week_number - 1)) <= (public.academy_cfg('max_age') ->> j.kind)::int
               and not j.is_successor and public.game_week_index(j.accepted_at) < (public.season_number_of(tr.season_id) - 1) * 10 + s.week_number - 1)
         ) order by s.week_number), '[]'::jsonb) into v_up
    from public.tour_registrations tr join public.riders rd on rd.id = tr.rider_id join public.tour_schedule s on s.tour_id = tr.tour_id
   where rd.player_id = v_uid and tr.season_id = v_season and s.week_number > v_week;
  select coalesce(jsonb_agg(x order by (x ->> 'game_week')::int desc, x ->> 'last_name'), '[]'::jsonb) into v_res from (
    select jsonb_build_object('junior_id', e.junior_id, 'first_name', j.first_name, 'last_name', j.surname, 'season_id', e.season_id, 'tour_id', e.tour_id, 'game_week', e.game_week,
             'status', e.status, 'experience_gained', e.experience_gained, 'ovr_at_race', e.ovr_at_race, 'kind', e.kind,
             'position', (select 1 + count(*) from public.academy_tour_entries o where o.season_id = e.season_id and o.tour_id = e.tour_id and o.kind = e.kind and o.status = 'finished' and o.ovr_at_race > e.ovr_at_race),
             'participants', (select count(*) from public.academy_tour_entries o where o.season_id = e.season_id and o.tour_id = e.tour_id and o.kind = e.kind and o.status = 'finished')) as x
      from public.academy_tour_entries e join public.academy_riders j on j.id = e.junior_id where j.manager_id = v_uid) q;
  return jsonb_build_object('enabled', true, 'upcoming', v_up, 'results', v_res);
end;
$$;
revoke all on function public.academy_my_races() from public, anon;
grant execute on function public.academy_my_races() to authenticated;

-- a registration of the main rider is a "parameter" too: the due weeks are processed BEFORE it is deleted (fail-closed). Cascades (account deletion) are skipped.
create or replace function public.academy_registration_delete_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_manager uuid;
begin
  if pg_trigger_depth() > 1 then return old; end if;
  select player_id into v_manager from public.riders where id = old.rider_id;
  if v_manager is not null and exists (select 1 from public.academy_riders where manager_id = v_manager and status = 'active') then
    perform public.academy_process_due(v_manager);
  end if;
  return old;
end;
$$;
drop trigger if exists academy_registration_delete_guard on public.tour_registrations;
create trigger academy_registration_delete_guard before delete on public.tour_registrations for each row execute function public.academy_registration_delete_guard();
revoke all on function public.academy_registration_delete_guard() from public, anon, authenticated;

commit;

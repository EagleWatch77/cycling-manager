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

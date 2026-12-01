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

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

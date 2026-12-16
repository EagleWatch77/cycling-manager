-- Rollback of migration 20261202_08_staff_league_hook. Run this FIRST, then ROLLBACK_staff_foundation.sql. Staff data is not touched here.
begin;
drop trigger if exists staff_profiles_league_after on public.profiles;
drop function if exists public.staff_profiles_league_after();
drop function if exists public.staff_apply_league_change(uuid, text, timestamptz);
commit;

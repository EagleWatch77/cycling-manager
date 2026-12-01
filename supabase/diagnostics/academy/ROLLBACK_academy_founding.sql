-- Rollback of 20261201_06_academy_founding.sql (test database or after a backup). Juniors, offers and levels are NOT touched.
-- The stub of migration 02 comes back (everybody may receive candidates again), the individual state table is dropped.
begin;
drop function if exists public.academy_set_team(text);
drop function if exists public.academy_dismiss_prompt();
drop function if exists public.academy_found();
drop function if exists public.academy_my_state();
drop function if exists public.academy_is_accessible(uuid);
create or replace function public.academy_require_founded(p_manager uuid) returns void
language plpgsql security definer set search_path = public as $$ begin return; end; $$;
revoke all on function public.academy_require_founded(uuid) from public, anon, authenticated;
drop function if exists public.academy_is_founded(uuid);
drop table if exists public.academy_manager_state;
commit;

-- Rollback of 20261130_05_academy_departure.sql (test database or after a backup).
-- Juniors that already DEPARTED are NOT deleted and NOT changed back: they stay with status 'departed' (the status exists since migration 02), so no rider is lost.
-- The successor flag stays on its column (migration 03), only the rule that uses it goes away.
begin;
drop function if exists public.academy_my_departures();
drop function if exists public.academy_clear_successor();
drop function if exists public.academy_set_successor(uuid);
create or replace function public.academy_after_due_junior(p_junior uuid) returns void
language plpgsql security definer set search_path = public as $$ begin return; end; $$;
revoke all on function public.academy_after_due_junior(uuid) from public, anon, authenticated;
drop function if exists public.academy_depart_junior(uuid, timestamptz, text);
drop function if exists public.academy_over_limit_start(int, int, int);
drop function if exists public.academy_limit_of(text, boolean);
drop index if exists public.academy_one_successor;
alter table public.academy_riders drop column if exists successor_since;
alter table public.academy_riders drop column if exists left_reason;
commit;

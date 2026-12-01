-- Rollback of 20261130_04_academy_junior_races.sql (run ONLY in a test database or after a backup; it deletes the Tour entries of the juniors).
-- Experience and OVR already gained from junior Tours STAY as they are (they are part of the junior's attributes). The stage-3 weekly training keeps working:
-- the hook academy_after_training_week() goes back to the empty stage-3 placeholder.
begin;
drop trigger if exists academy_registration_delete_guard on public.tour_registrations;
drop function if exists public.academy_registration_delete_guard();
drop function if exists public.academy_my_races();
drop function if exists public.academy_process_all_due();
create or replace function public.academy_after_training_week(p_junior uuid, p_game_week int, p_may_race boolean)
returns void language plpgsql security definer set search_path = public as $$ begin return; end; $$;
revoke all on function public.academy_after_training_week(uuid, integer, boolean) from public, anon, authenticated;
drop function if exists public.academy_experience_for(text);
drop table if exists public.academy_tour_entries;
delete from public.academy_config where key = 'experience_per_tour';
commit;

-- Rollback of 20261130_04_academy_junior_races.sql (run ONLY in a test database or after a backup; it deletes the Tour entries and results of the juniors).
-- Experience and OVR already gained from junior Tours STAY as they are (they are part of the junior's attributes). The stage-3 weekly training keeps working:
-- the hook academy_after_training_week() goes back to the empty stage-3 placeholder.
begin;
drop trigger if exists academy_registration_snapshot on public.tour_registrations;
drop trigger if exists academy_registration_delete_guard on public.tour_registrations;
drop trigger if exists academy_junior_left_cancel_entries on public.academy_riders;
drop function if exists public.academy_registration_snapshot();
drop function if exists public.academy_registration_delete_guard();
drop function if exists public.academy_junior_left_cancel_entries();
drop function if exists public.academy_my_races();
drop function if exists public.academy_finalize_group(text, text, text, integer);
drop function if exists public.academy_finalize_group(text, text, text);
drop function if exists public.academy_cancel_stale_entries(uuid);
drop function if exists public.academy_process_all_due();
create or replace function public.academy_after_training_week(p_junior uuid, p_game_week int, p_may_race boolean)
returns void language plpgsql security definer set search_path = public as $$ begin return; end; $$;
revoke all on function public.academy_after_training_week(uuid, integer, boolean) from public, anon, authenticated;
drop function if exists public.academy_stage_score(jsonb, text, uuid, int);
drop function if exists public.academy_race_noise(uuid, int);
drop function if exists public.academy_experience_for(text);
drop table if exists public.academy_tour_stage_scores;
drop table if exists public.academy_tour_entries;
delete from public.academy_config where key in ('experience_per_tour', 'race_weights', 'race_noise', 'tour_stage_profiles', 'finalize_batch');
commit;

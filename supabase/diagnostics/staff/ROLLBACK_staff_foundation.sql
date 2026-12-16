-- Rollback of migration 20261202_07_staff_foundation. Run ROLLBACK_staff_league_hook.sql FIRST.
-- WARNING: this DELETES every staff table (employees, offers, notices). Take a backup first if anything real was hired.
begin;
drop function if exists public.staff_my_state(), public.staff_hire(uuid, boolean), public.staff_dismiss(uuid), public.staff_ack_events();
drop function if exists public.staff_state_at(uuid, timestamptz), public.staff_hire_at(uuid, uuid, boolean, timestamptz), public.staff_dismiss_at(uuid, uuid, timestamptz);
drop function if exists public.staff_end_locked(uuid, text, timestamptz), public.staff_ensure_offers(uuid, timestamptz), public.staff_club_season(uuid, timestamptz), public.staff_club_full_weeks(timestamptz, timestamptz);
drop function if exists public.staff_draw_experience(int), public.staff_draw_identity(), public.staff_rand();
drop function if exists public.staff_bonus(uuid, text, timestamptz), public.staff_member_stats(text, int, timestamptz, timestamptz, timestamptz);
drop function if exists public.staff_salary(text, int, int), public.staff_salary_periods(int, int), public.staff_experience(int, int), public.staff_full_weeks(timestamptz, timestamptz, timestamptz);
drop function if exists public.staff_first_boundary(timestamptz), public.staff_week_start(int);
drop function if exists public.staff_profession_unlocked(text, text), public.staff_league_rank(text), public.staff_profession_ids();
drop table if exists public.staff_events, public.staff_members, public.staff_offers cascade;
drop function if exists public.staff_members_guard(), public.staff_offers_guard();
drop function if exists public.staff_cfg(text), public.staff_enabled();
drop table if exists public.staff_config, public.staff_settings cascade;
commit;

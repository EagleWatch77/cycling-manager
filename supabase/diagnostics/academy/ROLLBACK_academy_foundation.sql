-- Rollback of 20261130_02_academy_foundation.sql (run ONLY in a test database or after a backup). First run ROLLBACK_academy_training.sql.
-- It DELETES every junior, offer and academy setting. Refuses while juniors exist unless you set:  set academy.rollback_confirm = 'yes';
begin;
do $g$ begin
  if to_regclass('public.academy_training_log') is not null then raise exception 'run ROLLBACK_academy_training.sql first'; end if;
  if exists (select 1 from public.academy_riders) and coalesce(current_setting('academy.rollback_confirm', true), '') <> 'yes' then
    raise exception 'juniors exist: run  set academy.rollback_confirm = ''yes'';  in the same session to delete them';
  end if;
end $g$;
drop function if exists public.academy_my_overview(), public.academy_release_junior(uuid), public.academy_reject_offer(uuid), public.academy_accept_offer(uuid), public.academy_claim_weekly_offer();
drop table if exists public.academy_events, public.academy_ovr_history, public.academy_rider_hidden, public.academy_riders, public.academy_offer_hidden, public.academy_offers;
drop function if exists public.academy_reveal_stage(timestamptz, timestamptz), public.academy_training_bonus_pct(int), public.academy_age(int, int, timestamptz), public.academy_season_number(timestamptz),
  public.academy_effective_level(uuid), public.academy_kind_for_league(text), public.academy_generate_candidate(text), public.academy_potential(),
  public.academy_candidate_attrs(int, jsonb, float8, float8, float8, jsonb), public.academy_aptitude(int), public.academy_aptitude_group(int, float8[], float8, jsonb),
  public.academy_shape_weak(text), public.academy_shape_strong(text), public.academy_shape_name(int), public.academy_attr(float8), public.academy_round(float8),
  public.academy_normal(), public.academy_gauss(), public.academy_rand(), public.academy_enabled(), public.academy_cfg(text);
-- the placeholders created by migrations 02 / 03 (the gate of founding and the stage-6 step), left over when 05 / 06 were rolled back first
drop function if exists public.academy_require_founded(uuid);
drop function if exists public.academy_after_due_junior(uuid);
drop table if exists public.academy_surnames, public.academy_first_names, public.academy_countries, public.academy_settings, public.academy_config;
commit;

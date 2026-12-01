-- Rollback of 20261130_03_academy_training.sql (run ONLY in a test database or after a backup; it deletes the training history of the juniors).
-- It restores the stage-1 no-op hook, removes the league trigger and drops the objects created by stage 3. Junior attributes already trained STAY as they are.
begin;
drop trigger if exists academy_profiles_league_guard on public.profiles;
drop function if exists public.academy_profiles_league_guard();
create or replace function public.process_manager_events_before_change(p_manager uuid)
returns void language plpgsql security definer set search_path = public as $$ begin return; end; $$;
revoke all on function public.process_manager_events_before_change(uuid) from public, anon, authenticated;
drop function if exists public.academy_process_my_training();
drop function if exists public.academy_after_training_week(uuid, integer, boolean);   -- stage-5 hook (stub of this migration, or the real one if stage 5 was applied: roll stage 5 back first)
alter table public.academy_riders drop column if exists is_successor;
drop function if exists public.academy_process_due(uuid);
drop function if exists public.academy_train_week(uuid, int, int, float8);
drop function if exists public.academy_week_start(int);
-- academy_release_junior(): back to the stage-2 version (no catch-up before release)
create or replace function public.academy_release_junior(p_rider_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); n int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  perform pg_advisory_xact_lock(hashtextextended('academy_cap:' || v_uid::text, 0));
  update public.academy_riders set status = 'released', left_at = v_now where id = p_rider_id and manager_id = v_uid and status = 'active';
  get diagnostics n = row_count;
  if n = 0 then raise exception 'junior_not_found'; end if;
  insert into public.academy_events (manager_id, rider_id, kind) values (v_uid, p_rider_id, 'junior_released');
end $$;
revoke all on function public.academy_release_junior(uuid) from public, anon; grant execute on function public.academy_release_junior(uuid) to authenticated;
drop table if exists public.academy_training_log;
drop table if exists public.academy_training_progress;
commit;

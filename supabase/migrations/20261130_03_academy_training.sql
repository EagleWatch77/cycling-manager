-- ============================================================================
-- Youth academy, stage 3: automatic weekly training of the juniors (Development V2 core), OVR history, due-training catch-up, the real
-- "process due events BEFORE a parameter changes" hook. Owner decisions O-A8 (trainer coefficient 1.00) and O-A9 (readiness 100, no fatigue).
-- NOT RUN anywhere except the isolated test database. Rollback: supabase/diagnostics/academy/ROLLBACK_academy_training.sql
--
-- Training rule (brief sections 8-10, TESTING values in public.academy_config):
--   * every completed game week (race weeks too), basic capacity 75 %, readiness 100 (no fatigue / energy), no Training Center multiplier,
--   * the weekly budget of Development V2 is multiplied by (1 + academy bonus of the EFFECTIVE level) x trainer coefficient (1.00),
--   * all 13 trainable attributes (7 performance + 6 technique) are trained by the same V2 maths; the natural shape and the individual aptitude profile decide
--     the different speed; tactics and experience are not trained here; OVR is recalculated after each training (the one F4 formula),
--   * first trained week = the first game week that STARTS after the junior joined; a week is trained when it is over (Monday 00:00 UTC to Monday 00:00 UTC),
--   * a junior trains while his age (derived: joined age + seasons since joining) is not above the category limit.
-- Fairness: nothing stores the history of league or facility levels, so a late catch-up uses the CURRENT values. That is why the hook below runs
-- the due weeks BEFORE a league change or a facility change; a missed training can never earn a bonus from a later upgrade.
-- ============================================================================
begin;

do $guard$ begin
  if to_regclass('public.academy_riders') is null then raise exception 'run 20261130_02_academy_foundation.sql first'; end if;
end $guard$;

-- a designated successor (stage 6) may keep training and racing one year longer than the category limit (successor_extra_years) while the age limit allows; the flag is set by stage 6.
alter table public.academy_riders add column if not exists is_successor boolean not null default false;

create table if not exists public.academy_training_progress (
  rider_id uuid not null references public.academy_riders (id) on delete cascade,
  attribute text not null, progress float8 not null default 0, primary key (rider_id, attribute)
);
create table if not exists public.academy_training_log (
  rider_id uuid not null references public.academy_riders (id) on delete cascade,
  game_week int not null, season_id text not null, week_number int not null,
  applied_at timestamptz not null default now(),
  effective_level int not null, bonus_pct int not null, trainer_coefficient float8 not null,
  ovr_before int not null, ovr_after int not null,
  primary key (rider_id, game_week)                      -- one training per junior and game week: the catch-up is idempotent
);
alter table public.academy_training_progress enable row level security; alter table public.academy_training_log enable row level security;
revoke all on public.academy_training_progress, public.academy_training_log from public, anon, authenticated;
grant select on public.academy_training_log to authenticated;
drop policy if exists academy_training_log_select_own on public.academy_training_log;
create policy academy_training_log_select_own on public.academy_training_log for select to authenticated
  using (exists (select 1 from public.academy_riders r where r.id = rider_id and r.manager_id = auth.uid()));

-- start of a game week (Monday 00:00 UTC)
create or replace function public.academy_week_start(p_game_week int) returns timestamptz language sql stable as $$
  select ((public.game_season_one_start() + p_game_week * 7)::timestamp at time zone 'utc') $$;

-- ONE training week of one junior (the Development V2 step of apply_development_plan_v2, with the academy parameters).
-- Constants mirror DEV_CONFIG exactly like the V2 function does; parity with TypeScript weeklyTraining() is tested by supabase/tests/academy_training.test.sh.
create or replace function public.academy_train_week(p_rider uuid, p_game_week int, p_level int, p_trainer float8)
returns int
language plpgsql
volatile security definer set search_path = public
as $$
declare
  c_threshold constant float8 := 12;      c_max constant float8 := 200;
  c_budget constant float8 := 93.72;
  c_sh_main constant float8 := 0.58;      c_sh_supp constant float8 := 0.18;   c_sh_op constant float8 := 0.14;   c_sh_ot constant float8 := 0.10;
  c_ratio_main constant float8[] := array[1.15, 0.95, 0.75]; c_ratio_supp constant float8[] := array[0.85, 0.45];
  c_tech_all constant text[] := array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface'];
  c_tech_weekly_max constant int := 4;
  c_w_tr constant float8 := 0.30;         c_w_pr constant float8 := 0.15;      c_gmin constant float8 := 0.6; c_gmax constant float8 := 1.5;
  c_cap_base constant float8 := 80;       c_cap_slope constant float8 := 1.5; c_cap_exp constant float8 := 2;
  c_soft_off constant float8 := 10;       c_soft_w constant float8 := 7;
  c_room_tech_span constant float8 := 60; c_room_tech_min constant float8 := 0.1;
  c_apt_phys constant float8 := 30; c_tech_cap_base constant float8 := 160; c_tech_cap_spread constant float8 := 40;
  v_cfg jsonb := public.academy_cfg('training');
  v_at timestamptz := public.academy_week_start(p_game_week);
  v_joined_age int; v_joined_season int; v_age int; v_attrs jsonb; v_shape text; v_apt jsonb; v_po float8; v_tr float8; v_pr float8; v_plan int;
  v_bonus float8; v_budget float8; v_a float8; v_eff float8; v_g float8; v_al float8; v_alt float8; v_cap0 float8;
  v_phys text[]; v_tech text[]; v_attr text; v_i int; v_gap int; v_cur float8; v_room float8; v_raw float8; v_prog float8; v_total float8; v_gain int; v_new float8;
  v_share float8; v_rsum float8; v_aptv float8; v_techcap float8; v_before int; v_after int;
begin
  select r.joined_age, r.joined_season, h.attributes, h.shape, h.aptitude, h.potential, h.trainability, h.professionalism
    into v_joined_age, v_joined_season, v_attrs, v_shape, v_apt, v_po, v_tr, v_pr
    from public.academy_riders r join public.academy_rider_hidden h on h.rider_id = r.id where r.id = p_rider for update of h;
  if v_attrs is null then raise exception 'junior_not_found'; end if;
  v_age := public.academy_age(v_joined_age, v_joined_season, v_at);
  v_plan := public.dev_shape_plan(v_shape);
  v_before := public.rider_overall_rating(v_attrs);
  v_bonus := public.academy_training_bonus_pct(p_level) / 100.0;
  v_budget := c_budget * (1 + v_bonus) * p_trainer;
  v_a := (v_cfg ->> 'capacity')::float8;                                           -- basic mode capacity 75 %
  v_eff := public.dev_efficiency(((v_cfg ->> 'readiness')::numeric), true)::float8; -- readiness 100 -> 1.0
  v_g := greatest(c_gmin, least(c_gmax, 1 + c_w_tr * (v_tr - 50) / 50 + c_w_pr * (v_pr - 50) / 50));
  v_al := case when v_age <= 19 then 1.30 when v_age <= 22 then 1.20 when v_age <= 25 then 1.10 when v_age <= 28 then 1.00 when v_age <= 31 then 0.80 when v_age <= 34 then 0.55 else 0.30 end;
  v_alt := (1 + v_al) / 2;
  v_cap0 := c_cap_base + c_cap_slope * 100 * power(v_po / 100, c_cap_exp);
  v_phys := public.dev_plan_phys(v_plan); v_tech := public.dev_plan_tech(v_plan);

  foreach v_attr in array array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'] loop
    v_i := array_position(v_phys, v_attr);
    select sum(x) into v_rsum from unnest(c_ratio_main) x;
    v_share := case when v_i is null then c_sh_op / 4 else c_sh_main * c_ratio_main[v_i] / v_rsum end;
    v_gap := public.dev_attribute_gap(v_shape, v_attr);
    v_cur := (v_attrs ->> v_attr)::float8;
    v_aptv := coalesce((v_apt ->> v_attr)::float8, 0);
    v_room := public.dev_phys_room(v_cur, v_cap0 - v_gap + c_apt_phys * v_aptv, v_age);
    v_raw := v_budget * v_a * v_share * v_eff * v_g * v_al * v_room;                  -- no Training Center factor
    insert into public.academy_training_progress (rider_id, attribute, progress) values (p_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.academy_training_progress where rider_id = p_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int);
    v_new := v_cur + v_gain;
    update public.academy_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end
      where rider_id = p_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
  end loop;

  foreach v_attr in array c_tech_all loop
    v_i := array_position(v_tech, v_attr);
    select sum(x) into v_rsum from unnest(c_ratio_supp) x;
    v_share := case when v_i is null then c_sh_ot / 4 else c_sh_supp * c_ratio_supp[v_i] / v_rsum end;
    v_cur := (v_attrs ->> v_attr)::float8;
    v_room := greatest(c_room_tech_min, least(1, (c_max - v_cur) / c_room_tech_span));
    if v_apt ? v_attr then
      v_techcap := c_tech_cap_base + c_tech_cap_spread * (v_apt ->> v_attr)::float8;
      v_room := case when v_cur >= c_max then 0 else v_room / (1 + exp((v_cur - (v_techcap - c_soft_off)) / c_soft_w)) end;
    end if;
    v_raw := v_budget * v_a * v_share * v_eff * v_g * v_alt * v_room;
    insert into public.academy_training_progress (rider_id, attribute, progress) values (p_rider, v_attr, 0) on conflict (rider_id, attribute) do nothing;
    select progress into v_prog from public.academy_training_progress where rider_id = p_rider and attribute = v_attr for update;
    v_total := v_prog + v_raw;
    v_gain := least(floor((v_total + 1e-9) / c_threshold)::int, greatest(0, c_max - v_cur)::int, c_tech_weekly_max);
    v_new := v_cur + v_gain;
    update public.academy_training_progress set progress = case when v_new >= c_max then 0 else greatest(0, v_total - v_gain * c_threshold) end
      where rider_id = p_rider and attribute = v_attr;
    v_attrs := jsonb_set(v_attrs, array[v_attr], to_jsonb(v_new::int));
  end loop;

  v_after := public.rider_overall_rating(v_attrs);
  update public.academy_rider_hidden set attributes = v_attrs where rider_id = p_rider;
  update public.academy_riders set ovr = v_after where id = p_rider;
  insert into public.academy_training_log (rider_id, game_week, season_id, week_number, effective_level, bonus_pct, trainer_coefficient, ovr_before, ovr_after)
    values (p_rider, p_game_week, 'season-' || (p_game_week / 10 + 1), p_game_week % 10 + 1, p_level, public.academy_training_bonus_pct(p_level), p_trainer, v_before, v_after);
  insert into public.academy_ovr_history (rider_id, at, game_week, ovr, reason) values (p_rider, public.academy_week_start(p_game_week + 1), p_game_week, v_after, 'training');
  return v_after;
end;
$$;

-- hook point of stage 5: created here ONLY if missing (an empty placeholder); migration 04 replaces it. Re-running this file never overwrites the real one.
do $stub$ begin
  if to_regprocedure('public.academy_after_training_week(uuid,integer,boolean)') is null then
    execute $f$
      create function public.academy_after_training_week(p_junior uuid, p_game_week int, p_may_race boolean)
      returns void language plpgsql security definer set search_path = public as $b$
      begin
        return;
      end;
      $b$
    $f$;
    revoke all on function public.academy_after_training_week(uuid, integer, boolean) from public, anon, authenticated;
  end if;
end $stub$;

-- hook point of stage 6 (age departure): same placeholder rule as above, migration 05 replaces it.
do $stub2$ begin
  if to_regprocedure('public.academy_after_due_junior(uuid)') is null then
    execute $f$
      create function public.academy_after_due_junior(p_junior uuid)
      returns void language plpgsql security definer set search_path = public as $b$
      begin
        return;
      end;
      $b$
    $f$;
    revoke all on function public.academy_after_due_junior(uuid) from public, anon, authenticated;
  end if;
end $stub2$;

-- every due training of ONE manager, oldest first, idempotent (the log primary key) and serialised per manager.
create or replace function public.academy_process_due(p_manager uuid)
returns int
language plpgsql
volatile security definer set search_path = public
as $$
declare
  v_now timestamptz := clock_timestamp(); v_current int := public.game_week_index(clock_timestamp()); v_level int; v_trainer float8 := (public.academy_cfg('training') ->> 'trainerCoefficient')::float8;
  j record; w int; v_first int; v_last int; v_n int := 0; v_max int; v_extra int; v_age int;
begin
  perform pg_advisory_xact_lock(hashtextextended('academy_train:' || p_manager::text, 0));
  v_level := public.academy_effective_level(p_manager);
  for j in select * from public.academy_riders where manager_id = p_manager and status = 'active' order by accepted_at, id loop
    v_max := (public.academy_cfg('max_age') ->> j.kind)::int;
    v_extra := case when j.is_successor then (public.academy_cfg('successor_extra_years'))::int else 0 end;
    v_first := public.game_week_index(j.accepted_at) + 1;           -- the first game week that starts after he joined
    v_first := greatest(v_first, coalesce((select max(game_week) from public.academy_training_log where rider_id = j.id), -1) + 1);   -- weeks are trained in order, so never walk the whole history again
    v_last := v_current - 1;                                        -- the last COMPLETED game week
    for w in v_first .. v_last loop
      v_age := public.academy_age(j.joined_age, j.joined_season, public.academy_week_start(w));
      exit when v_age > v_max + v_extra;                                  -- the successor trains one year longer
      if exists (select 1 from public.academy_training_log where rider_id = j.id and game_week = w) then continue; end if;
      perform public.academy_train_week(j.id, w, v_level, v_trainer);
      v_n := v_n + 1;
      -- junior races of that game week (stage 5); only a junior inside the age limit of his category may race (a successor too, until he passes it)
      perform public.academy_after_training_week(j.id, w, v_age <= v_max);
    end loop;
    perform public.academy_after_due_junior(j.id);                      -- stage 6: the mandatory age departure
  end loop;
  return v_n;
end;
$$;

-- the REAL hook of stage 1: due weeks are trained before a league or facility change
create or replace function public.process_manager_events_before_change(p_manager uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.academy_process_due(p_manager);
end;
$$;
revoke all on function public.process_manager_events_before_change(uuid) from public, anon, authenticated;

-- a league change (promotion / relegation, admin update, anything) first trains what is due under the OLD league.
-- FAIL-CLOSED: if the due weeks cannot be processed, the league change is REFUSED (the whole statement rolls back). Swallowing the error would let the
-- missed weeks be trained later with the NEW league cap, i.e. a wrong retroactive bonus (or loss). Nothing is lost by refusing: repeat after the cause is fixed.
create or replace function public.academy_profiles_league_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.league is distinct from old.league then
    perform public.academy_process_due(old.id);
  end if;
  return new;
end;
$$;
drop trigger if exists academy_profiles_league_guard on public.profiles;
create trigger academy_profiles_league_guard before update of league on public.profiles for each row execute function public.academy_profiles_league_guard();

-- client call: the page trains what is due before it shows anything. Nothing about the result is trusted from the client (no arguments).
create or replace function public.academy_process_my_training() returns int
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  return public.academy_process_due(v_uid);
end;
$$;

-- releasing a junior must first train the weeks he really spent in the academy
create or replace function public.academy_release_junior(p_rider_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); n int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  perform public.academy_process_due(v_uid);
  perform pg_advisory_xact_lock(hashtextextended('academy_cap:' || v_uid::text, 0));
  update public.academy_riders set status = 'released', left_at = v_now where id = p_rider_id and manager_id = v_uid and status = 'active';
  get diagnostics n = row_count;
  if n = 0 then raise exception 'junior_not_found'; end if;
  insert into public.academy_events (manager_id, rider_id, kind) values (v_uid, p_rider_id, 'junior_released');
end;
$$;

revoke all on function public.academy_week_start(int), public.academy_train_week(uuid, int, int, float8), public.academy_process_due(uuid), public.academy_profiles_league_guard() from public, anon, authenticated;
revoke all on function public.academy_process_my_training(), public.academy_release_junior(uuid) from public, anon;
grant execute on function public.academy_process_my_training(), public.academy_release_junior(uuid) to authenticated;

commit;

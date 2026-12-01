-- ============================================================================
-- Zázemie 1–15 (Mládežnícka akadémia, etapa 1). NOT RUN on production. Whole file = ONE transaction, idempotent, additive.
--
--  1. SCALE: every building level moves from 1..5 to 1..15. Existing levels are multiplied by 3 EXACTLY ONCE (1->3, 2->6, 3->9, 4->12, 5->15);
--     a marker row (facility_scale_migration) makes a second run change nothing. A new manager starts at 1 (column default), as does the new academy.
--  2. LEAGUE CAPS: Rookie 3, Amateur 6, Continental 9, Pro 12, Elite 15 (facility_league_cap). Effective level = min(built, cap), as before.
--  3. TEAM CENTER RULE: the other buildings may be at most Team Center + 3 (the old "+1" on the old scale, owner O-A3).
--  4. EFFECTS ARE NOT MULTIPLIED (owner O-A1, temporary): every EXISTING effect (training / recovery / technical / scouting / team capacity) is read
--     through facility_effect_level(level) = max(1, level / 3 (integer division)), so at the migrated levels 3/6/9/12/15 each effect is EXACTLY what it
--     was at the old 1..5. The two live training functions are patched in place (see section 6). Final bonuses = a separate facility design.
--  5. UPGRADES ARE BLOCKED until the economy exists (owner O-A5): facility_settings.upgrades_enabled = false. Admin users are not blocked (testing).
--  6. ACADEMY: new building column player_facilities.academy_level (1..15, default 1). Not available in Rookie. It has NO influence on anything yet.
--  7. HOOK: upgrade_facility() first calls process_manager_events_before_change(manager). It is a no-op here; the academy migration replaces it, so
--     missed academy trainings are processed BEFORE a level changes and never earn a bonus from a later upgrade.
-- Nothing is deleted. No price, no money. Rollback: supabase/diagnostics/academy/ROLLBACK_facility_scale_15.sql
-- ============================================================================
begin;

do $guard$ begin
  if to_regclass('public.player_facilities') is null or to_regprocedure('public.upgrade_facility(text)') is null
     or to_regprocedure('public.apply_development_plan_v2(uuid)') is null or to_regprocedure('public.apply_training_plan_internal(uuid)') is null then
    raise exception 'Facilities / training functions are missing: run the earlier migrations first. Nothing was changed.';
  end if;
end $guard$;

lock table public.player_facilities in share row exclusive mode;

-- ---- 1. marker + settings ---------------------------------------------------------------------------------
create table if not exists public.facility_scale_migration (
  id         boolean primary key default true check (id),
  scale_from int  not null,
  scale_to   int  not null,
  applied_at timestamptz not null default now()
);
alter table public.facility_scale_migration enable row level security;
revoke all on public.facility_scale_migration from public, anon, authenticated;

create table if not exists public.facility_settings (
  id               boolean primary key default true check (id),
  upgrades_enabled boolean not null default false,
  changed_at       timestamptz not null default now()
);
insert into public.facility_settings (id) values (true) on conflict (id) do nothing;
alter table public.facility_settings enable row level security;
revoke all on public.facility_settings from public, anon, authenticated;

create or replace function public.facility_upgrades_enabled()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select upgrades_enabled from public.facility_settings where id), false);
$$;
revoke all on function public.facility_upgrades_enabled() from public, anon;
grant execute on function public.facility_upgrades_enabled() to authenticated;

-- ---- 2. pure helpers (mirrored by lib/leagues.ts maxFacilityLevel() and lib/facilities/config.ts effectLevelOf()) --
create or replace function public.facility_league_cap(p_league text)
returns int language sql immutable as $$
  select case coalesce(p_league, 'rookie')
    when 'rookie' then 3 when 'amateur' then 6 when 'continental' then 9 when 'pro' then 12 when 'elite' then 15 else 3 end;
$$;
grant execute on function public.facility_league_cap(text) to authenticated;

create or replace function public.facility_effect_level(p_level int)
returns int language sql immutable as $$
  select least(5, greatest(1, coalesce(p_level, 1) / 3));
$$;
grant execute on function public.facility_effect_level(int) to authenticated;

-- ---- 3. columns, constraints, the ONE-TIME multiplication ----------------------------------------------------------
alter table public.player_facilities add column if not exists academy_level int not null default 1;

do $c$ declare r record; begin
  for r in select conname from pg_constraint
            where conrelid = 'public.player_facilities'::regclass and contype = 'c' and pg_get_constraintdef(oid) ~ '_level <= 5\)'
  loop execute format('alter table public.player_facilities drop constraint %I', r.conname); end loop;
end $c$;

do $m$ begin
  if not exists (select 1 from public.facility_scale_migration) then
    update public.player_facilities set
      training_level = training_level * 3, recovery_level = recovery_level * 3, scouting_level = scouting_level * 3,
      technical_level = technical_level * 3, team_center_level = team_center_level * 3, updated_at = now();
    insert into public.facility_scale_migration (id, scale_from, scale_to) values (true, 5, 15);
  end if;
end $m$;

do $k$ begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.player_facilities'::regclass and conname = 'player_facilities_levels_1_15') then
    alter table public.player_facilities add constraint player_facilities_levels_1_15 check (
      training_level between 1 and 15 and recovery_level between 1 and 15 and scouting_level between 1 and 15
      and technical_level between 1 and 15 and team_center_level between 1 and 15 and academy_level between 1 and 15);
  end if;
end $k$;

-- ---- 4. the hook (a no-op placeholder; migration 20261130_03 replaces it with the real one) -----------------------------
-- It is created ONLY when it does not exist yet. Re-running this file after migration 03 must NEVER put the empty version back over the working one.
do $hook$ begin
  if to_regprocedure('public.process_manager_events_before_change(uuid)') is null then
    execute $f$
      create function public.process_manager_events_before_change(p_manager uuid)
      returns void language plpgsql security definer set search_path = public as $b$
      begin
        return;
      end;
      $b$
    $f$;
    revoke all on function public.process_manager_events_before_change(uuid) from public, anon, authenticated;
  end if;
end $hook$;

-- ---- 5. upgrade_facility(): new scale, new caps, +3 rule, blocked until the economy exists ---------------------------
create or replace function public.upgrade_facility(p_facility text)
returns public.player_facilities
language plpgsql
security definer set search_path = public
as $$
declare
  v_player_id  uuid := auth.uid();
  v_is_admin   boolean;
  v_league     text;
  v_league_cap int;
  v_row        public.player_facilities;
  v_current    int;
  v_cap        int;
  v_new_row    public.player_facilities;
begin
  if v_player_id is null then raise exception 'not_authenticated'; end if;
  if p_facility not in ('training', 'recovery', 'scouting', 'technical', 'team_center', 'academy') then raise exception 'invalid_facility'; end if;

  select exists(select 1 from public.admin_users a where a.user_id = v_player_id) into v_is_admin;
  if not v_is_admin and not public.facility_upgrades_enabled() then raise exception 'upgrades_disabled'; end if;

  select league into v_league from public.profiles where id = v_player_id;
  v_league := coalesce(v_league, 'rookie');
  v_league_cap := case when v_is_admin then 15 else public.facility_league_cap(v_league) end;

  insert into public.player_facilities (player_id) values (v_player_id) on conflict (player_id) do nothing;
  -- Missed academy trainings are processed BEFORE the level changes (no retroactive bonus).
  perform public.process_manager_events_before_change(v_player_id);
  select * into v_row from public.player_facilities where player_id = v_player_id for update;

  if p_facility = 'team_center' then
    v_current := v_row.team_center_level; v_cap := v_league_cap;
  elsif p_facility = 'academy' then
    v_current := v_row.academy_level;
    v_cap := case when v_league = 'rookie' and not v_is_admin then 0 else v_league_cap end;   -- Rookie has no academy
  else
    v_cap := least(v_league_cap, v_row.team_center_level + 3);
    v_current := case p_facility
      when 'training' then v_row.training_level when 'recovery' then v_row.recovery_level
      when 'scouting' then v_row.scouting_level when 'technical' then v_row.technical_level end;
  end if;

  if v_current >= 15 then raise exception 'facility_max_level'; end if;
  if v_current >= v_cap then raise exception 'facility_cap_reached'; end if;

  update public.player_facilities set
    training_level    = case when p_facility = 'training'    then v_current + 1 else training_level end,
    recovery_level    = case when p_facility = 'recovery'    then v_current + 1 else recovery_level end,
    scouting_level    = case when p_facility = 'scouting'    then v_current + 1 else scouting_level end,
    technical_level   = case when p_facility = 'technical'   then v_current + 1 else technical_level end,
    team_center_level = case when p_facility = 'team_center' then v_current + 1 else team_center_level end,
    academy_level     = case when p_facility = 'academy'     then v_current + 1 else academy_level end,
    updated_at = now()
  where player_id = v_player_id
  returning * into v_new_row;
  return v_new_row;
end;
$$;
grant execute on function public.upgrade_facility(text) to authenticated;

-- ---- 6. patch the two LIVE training functions in place (exact text checked; fails loudly instead of guessing) ------------
create or replace function pg_temp.patch_fn(p_sig regprocedure, p_from text[], p_to text[])
returns void language plpgsql as $$
declare v_def text := pg_get_functiondef(p_sig); v_new text; i int;
begin
  for i in 1 .. array_length(p_from, 1) loop
    v_new := replace(v_def, p_from[i], p_to[i]);
    if v_new = v_def then raise exception 'patch_fn: text not found in %: %', p_sig, p_from[i]; end if;
    if (length(v_def) - length(replace(v_def, p_from[i], ''))) <> length(p_from[i]) then
      raise exception 'patch_fn: text not unique in %: %', p_sig, p_from[i];
    end if;
    v_def := v_new;
  end loop;
  execute v_def;
end;
$$;

do $p$ declare v_def text; begin
  -- apply_development_plan_v2 (Development V2) — skip when already patched (re-run)
  select pg_get_functiondef('public.apply_development_plan_v2(uuid)'::regprocedure) into v_def;
  if position('facility_effect_level' in v_def) = 0 then
    perform pg_temp.patch_fn('public.apply_development_plan_v2(uuid)'::regprocedure,
      array[
        'v_league_cap := case coalesce(v_league, ''rookie'') when ''rookie'' then 1 when ''amateur'' then 2 when ''continental'' then 3 when ''pro'' then 4 when ''elite'' then 5 else 1 end;',
        'if v_is_admin then v_league_cap := 5; end if;',
        'v_team_cap := least(5, v_tcl + 1);',
        'v_etl := least(v_tl, v_cap); v_erl := least(v_rl, v_cap);'],
      array[
        'v_league_cap := public.facility_league_cap(coalesce(v_league, ''rookie''));',
        'if v_is_admin then v_league_cap := 15; end if;',
        'v_team_cap := least(15, v_tcl + 3);',
        'v_etl := public.facility_effect_level(least(v_tl, v_cap)); v_erl := public.facility_effect_level(least(v_rl, v_cap));']);
  end if;
  -- apply_training_plan_internal (the original single-focus path; reachable while the V2 switch is off)
  select pg_get_functiondef('public.apply_training_plan_internal(uuid)'::regprocedure) into v_def;
  if position('facility_effect_level' in v_def) = 0 then
    perform pg_temp.patch_fn('public.apply_training_plan_internal(uuid)'::regprocedure,
      array[
        E'v_league_cap := case v_league\n    when ''rookie'' then 1\n    when ''amateur'' then 2\n    when ''continental'' then 3\n    when ''pro'' then 4\n    when ''elite'' then 5\n    else 1\n  end;',
        E'if v_is_admin then\n    v_league_cap := 5;\n  end if;',
        'v_team_center_cap := least(5, v_team_center_level + 1);',
        'v_effective_training_level := least(v_training_level, v_training_cap);',
        'v_effective_recovery_level := least(v_recovery_level, v_training_cap);'],
      array[
        'v_league_cap := public.facility_league_cap(v_league);',
        E'if v_is_admin then\n    v_league_cap := 15;\n  end if;',
        'v_team_center_cap := least(15, v_team_center_level + 3);',
        'v_effective_training_level := public.facility_effect_level(least(v_training_level, v_training_cap));',
        'v_effective_recovery_level := public.facility_effect_level(least(v_recovery_level, v_training_cap));']);
  end if;
end $p$;

-- ---- 7. self-check ------------------------------------------------------------------------------------------------------
do $s$ begin
  if (select count(*) from public.facility_scale_migration) <> 1 then raise exception 'self-check: marker missing'; end if;
  if exists (select 1 from public.player_facilities where training_level not between 1 and 15 or academy_level not between 1 and 15) then
    raise exception 'self-check: level out of range'; end if;
  if position('facility_effect_level' in pg_get_functiondef('public.apply_development_plan_v2(uuid)'::regprocedure)) = 0
     or position('facility_effect_level' in pg_get_functiondef('public.apply_training_plan_internal(uuid)'::regprocedure)) = 0 then
    raise exception 'self-check: training functions not patched'; end if;
end $s$;

commit;

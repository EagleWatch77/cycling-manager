-- ============================================================================
-- ROLLBACK of 20261130_01_facility_scale_15.sql (manual, owner-only, NOT RUN). One transaction.
-- Safe ONLY while no building was upgraded on the 1–15 scale: every level must still be 1 or 3/6/9/12/15 (as the migration left it); otherwise it
-- refuses and changes nothing (dividing would destroy progress). Restores: levels /3, the 1..5 CHECKs, the old upgrade_facility(), the two
-- training functions (reverse text patch). The academy column, helper functions and settings are left in place (harmless, unused by the old code).
-- Take a backup first:  create table public.player_facilities_backup_rollback as select * from public.player_facilities;
-- ============================================================================
begin;

do $g$ begin
  if not exists (select 1 from public.facility_scale_migration) then raise exception 'The 1-15 migration is not applied (no marker). Nothing was changed.'; end if;
  -- allowed levels: 1 (a manager who started after the migration) and the migrated 3/6/9/12/15
  if exists (select 1 from public.player_facilities where training_level not in (1,3,6,9,12,15) or recovery_level not in (1,3,6,9,12,15)
             or scouting_level not in (1,3,6,9,12,15) or technical_level not in (1,3,6,9,12,15) or team_center_level not in (1,3,6,9,12,15)) then
    raise exception 'Some level is not 1/3/6/9/12/15 (a building was upgraded after the migration). Rolling back would lose progress. Nothing was changed.';
  end if;
end $g$;

lock table public.player_facilities in share row exclusive mode;
alter table public.player_facilities drop constraint if exists player_facilities_levels_1_15;
update public.player_facilities set
  training_level = greatest(1, training_level / 3), recovery_level = greatest(1, recovery_level / 3), scouting_level = greatest(1, scouting_level / 3),
  technical_level = greatest(1, technical_level / 3), team_center_level = greatest(1, team_center_level / 3), updated_at = now();
alter table public.player_facilities
  add constraint player_facilities_training_level_check check (training_level between 1 and 5),
  add constraint player_facilities_recovery_level_check check (recovery_level between 1 and 5),
  add constraint player_facilities_scouting_level_check check (scouting_level between 1 and 5),
  add constraint player_facilities_technical_level_check check (technical_level between 1 and 5),
  add constraint player_facilities_team_center_level_check check (team_center_level between 1 and 5);
delete from public.facility_scale_migration;

-- the original upgrade_facility() (text of supabase/schema.sql)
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
  if v_player_id is null then
    raise exception 'not_authenticated';
  end if;

  if p_facility not in ('training', 'recovery', 'scouting', 'technical', 'team_center') then
    raise exception 'invalid_facility';
  end if;

  select exists(select 1 from public.admin_users a where a.user_id = v_player_id) into v_is_admin;

  select league into v_league from public.profiles where id = v_player_id;
  v_league := coalesce(v_league, 'rookie');

  -- Rookie = 1 (upgrade disabled entirely — a stored level can never reach
  -- 2 while in Rookie, so an upgrade attempt always finds current >= cap and
  -- rejects). Mirrors lib/leagues.ts maxFacilityLevel() exactly — keep the
  -- two in sync by hand, same as before.
  v_league_cap := case v_league
    when 'rookie' then 1
    when 'amateur' then 2
    when 'continental' then 3
    when 'pro' then 4
    when 'elite' then 5
    else 1
  end;
  -- Dev/admin server-side override (item 2/18): only admin_users rows grant
  -- this, checked here inside the function — never passed in by the caller.
  if v_is_admin then
    v_league_cap := 5;
  end if;

  insert into public.player_facilities (player_id)
  values (v_player_id)
  on conflict (player_id) do nothing;

  -- Row lock: a second concurrent call for the same player (double-click)
  -- blocks here until the first call's UPDATE commits, then re-reads the
  -- already-incremented row and correctly re-evaluates the cap — never two
  -- +1s landing on a stale read.
  select * into v_row from public.player_facilities where player_id = v_player_id for update;

  if p_facility = 'team_center' then
    v_current := v_row.team_center_level;
    v_cap := v_league_cap;
  else
    -- Other facilities may be at most one level above Team Center, and
    -- never above the league cap either — always the lower of the two.
    v_cap := least(v_league_cap, v_row.team_center_level + 1);
    v_current := case p_facility
      when 'training' then v_row.training_level
      when 'recovery' then v_row.recovery_level
      when 'scouting' then v_row.scouting_level
      when 'technical' then v_row.technical_level
    end;
  end if;

  if v_current >= 5 then
    raise exception 'facility_max_level';
  end if;
  if v_current >= v_cap then
    raise exception 'facility_cap_reached';
  end if;

  update public.player_facilities set
    training_level    = case when p_facility = 'training'    then v_current + 1 else training_level end,
    recovery_level    = case when p_facility = 'recovery'    then v_current + 1 else recovery_level end,
    scouting_level    = case when p_facility = 'scouting'    then v_current + 1 else scouting_level end,
    technical_level   = case when p_facility = 'technical'   then v_current + 1 else technical_level end,
    team_center_level = case when p_facility = 'team_center' then v_current + 1 else team_center_level end,
    updated_at = now()
  where player_id = v_player_id
  returning * into v_new_row;

  return v_new_row;
end;
$$;

grant execute on function public.upgrade_facility(text) to authenticated;

-- the two training functions: reverse of the in-place patch
create or replace function pg_temp.unpatch_fn(p_sig regprocedure, p_from text[], p_to text[])
returns void language plpgsql as $$
declare v_def text := pg_get_functiondef(p_sig); v_new text; i int;
begin
  for i in 1 .. array_length(p_from, 1) loop
    v_new := replace(v_def, p_from[i], p_to[i]);
    if v_new = v_def then raise exception 'unpatch_fn: text not found in %: %', p_sig, p_from[i]; end if;
    v_def := v_new;
  end loop;
  execute v_def;
end;
$$;
select pg_temp.unpatch_fn('public.apply_development_plan_v2(uuid)'::regprocedure,
  array[
    'v_league_cap := public.facility_league_cap(coalesce(v_league, ''rookie''));',
    'if v_is_admin then v_league_cap := 15; end if;',
    'v_team_cap := least(15, v_tcl + 3);',
    'v_etl := public.facility_effect_level(least(v_tl, v_cap)); v_erl := public.facility_effect_level(least(v_rl, v_cap));'],
  array[
    'v_league_cap := case coalesce(v_league, ''rookie'') when ''rookie'' then 1 when ''amateur'' then 2 when ''continental'' then 3 when ''pro'' then 4 when ''elite'' then 5 else 1 end;',
    'if v_is_admin then v_league_cap := 5; end if;',
    'v_team_cap := least(5, v_tcl + 1);',
    'v_etl := least(v_tl, v_cap); v_erl := least(v_rl, v_cap);']);
select pg_temp.unpatch_fn('public.apply_training_plan_internal(uuid)'::regprocedure,
  array[
    'v_league_cap := public.facility_league_cap(v_league);',
    E'if v_is_admin then\n    v_league_cap := 15;\n  end if;',
    'v_team_center_cap := least(15, v_team_center_level + 3);',
    'v_effective_training_level := public.facility_effect_level(least(v_training_level, v_training_cap));',
    'v_effective_recovery_level := public.facility_effect_level(least(v_recovery_level, v_training_cap));'],
  array[
    E'v_league_cap := case v_league\n    when ''rookie'' then 1\n    when ''amateur'' then 2\n    when ''continental'' then 3\n    when ''pro'' then 4\n    when ''elite'' then 5\n    else 1\n  end;',
    E'if v_is_admin then\n    v_league_cap := 5;\n  end if;',
    'v_team_center_cap := least(5, v_team_center_level + 1);',
    'v_effective_training_level := least(v_training_level, v_training_cap);',
    'v_effective_recovery_level := least(v_recovery_level, v_training_cap);']);

commit;

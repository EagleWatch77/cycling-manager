#!/usr/bin/env bash
# Zázemie 1–15 (migration 20261130_01) against a REAL local Postgres 16. Never touches a real database.
#   PGBIN=/usr/lib/postgresql/16/bin bash supabase/tests/facility_scale_15.test.sh   (run as a non-root OS user, e.g. postgres)
# Core proof: the SAME riders trained BEFORE the migration (old levels L) and AFTER it (levels 3L) get IDENTICAL results, for both training paths
# (Development V2 and the original single-focus path), every old level 1..5 and every age band.
set -u
PGBIN=${PGBIN:-/usr/lib/postgresql/16/bin}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR=${PGTEST_DIR:-$(mktemp -d)}; PORT=${PGTEST_PORT:-5497}
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  PASS  $1"; }
bad() { fail=$((fail+1)); echo "  FAIL  $1  ($2)"; }
eq()  { [ "$2" = "$3" ] && ok "$1" || bad "$1" "got '$2', want '$3'"; }
has() { echo "$2" | grep -qi -- "$3" && ok "$1" || bad "$1" "$(echo "$2" | tr '\n' ' ' | cut -c1-200)"; }
psqlc() { psql -h "$DIR" -p $PORT -U postgres -d "$1" -qtA -v ON_ERROR_STOP=1 "${@:2}" 2>&1; }
q()  { psqlc t -c "$1"; }
as() { printf "set role authenticated;\nselect set_config('request.jwt.claim.sub','%s',false);\n%s\n" "$1" "$2" | psqlc t | tail -n +2; }
cleanup() { "$PGBIN/pg_ctl" -D "$DIR/data" -m immediate stop >/dev/null 2>&1; }
trap cleanup EXIT
"$PGBIN/initdb" -D "$DIR/data" -A trust >/dev/null
"$PGBIN/pg_ctl" -D "$DIR/data" -o "-p $PORT -k $DIR" -l "$DIR/log" -w start >/dev/null
cat > "$DIR/stub.sql" <<'SQL'
do $x$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if;
end $x$;
create schema auth;
create table auth.users (id uuid primary key default gen_random_uuid(), raw_user_meta_data jsonb);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
grant usage on schema auth to authenticated;
alter default privileges in schema public grant all on tables to anon, authenticated;
alter default privileges in schema public grant all on functions to anon, authenticated;
SQL
psqlc postgres -c "create database t" >/dev/null; psqlc t -f "$DIR/stub.sql" >/dev/null || { echo "stub failed"; exit 1; }
sed '/^-- >>>>>>>> /,$d' "$ROOT/schema.sql" > "$DIR/base.sql"
psqlc t -f "$DIR/base.sql" >/dev/null 2>&1 || { echo "base schema failed"; exit 1; }
for m in $(ls "$ROOT"/migrations/*.sql | sort | grep -v -e '/20261130_' -e '/20261201_' -e '/20261202_'); do
  psqlc t -f "$m" >/dev/null 2>"$DIR/m.err" || { echo "migration $(basename $m) failed: $(tail -2 $DIR/m.err)"; exit 1; }
done
MIG="$ROOT/migrations/20261130_01_facility_scale_15.sql"

mkplayer() { q "insert into auth.users default values returning id" | head -1; }
ATTRS() { python3 -c "
import json
keys='climbing hills flat sprint timeTrial endurance acceleration positioning attackTiming reaction energyManagement breakawaySkill descending bikeHandling cornering packRiding roughSurface wetHandling experience'.split()
print(json.dumps({k:$1 for k in keys}))"; }
COND='{"energy":70,"fatigue":30,"form":50,"fitness":60,"morale":70}'
mkrider() { # player age
  q "insert into public.riders (player_id, first_name, surname, country_name, country_iso2, age, attributes, condition, condition_previous, inferred_archetype, potential, trainability, professionalism, recovery, vitality, aptitude_profile, created_at) values ('$1','T','R','Slovakia','SK',$2,'$(ATTRS 125)','$COND','$COND','climber',80,70,60,60,60,'{}', now() - interval '400 days') returning id" | head -1; }

echo "== BEFORE: old riders with old levels 1..5 (set O trains now, set N is identical and trains after the migration)"
q "update public.development_model_settings set enabled = true" >/dev/null
declare -A PL RD
for path in v2 leg; do for set in O N; do for L in 1 2 3 4 5; do for age in 20 25 29 33; do
  k="$path.$set.$L.$age"; P=$(mkplayer); R=$(mkrider $P $age); PL[$k]=$P; RD[$k]=$R
  q "update public.profiles set league='elite' where id='$P'" >/dev/null
  q "insert into public.player_facilities (player_id, training_level, recovery_level, team_center_level) values ('$P',$L,$L,$L) on conflict (player_id) do update set training_level=$L, recovery_level=$L, team_center_level=$L" >/dev/null
  if [ $path = v2 ]; then
    q "insert into public.training_plans (rider_id, season_id, week_number, week_type, focus, intensity, plan_id, mode) values ('$R','season-1',2,'performance','climbing','hard',0,'full')" >/dev/null
  else
    q "insert into public.training_plans (rider_id, season_id, week_number, week_type, focus, intensity) values ('$R','season-1',2,'performance','climbing','hard')" >/dev/null
  fi
done; done; done; done
eq "old scale: a level 5 row exists" "$(q "select count(*) from public.player_facilities where training_level=5")" "16"
has "old scale rejects 6" "$(q "update public.player_facilities set training_level=6 where training_level=5")" "violates check"

run_set() { # set
  q "update public.development_model_settings set enabled = true" >/dev/null
  for L in 1 2 3 4 5; do for age in 20 25 29 33; do as "${PL[v2.$1.$L.$age]}" "select public.process_my_due_training();" >/dev/null; done; done
  q "update public.development_model_settings set enabled = false" >/dev/null
  for L in 1 2 3 4 5; do for age in 20 25 29 33; do as "${PL[leg.$1.$L.$age]}" "select public.process_my_due_training();" >/dev/null; done; done
  q "update public.development_model_settings set enabled = true" >/dev/null
}
run_set O
eq "set O: V2 plans applied" "$(q "select count(*) from public.training_plans where applied_at is not null and plan_id is not null")" "20"
eq "set O: original-path plans applied" "$(q "select count(*) from public.training_plans where applied_at is not null and plan_id is null")" "20"
q "create table public.snap_o as select r.id, r.attributes::text a, (r.condition - 'morale' - 'fitness')::text c, (select coalesce(string_agg(attribute||'='||round(progress::numeric,6), ',' order by attribute),'') from public.rider_training_progress p where p.rider_id=r.id) pr from public.riders r" >/dev/null
BEFORE_ROWS=$(q "select count(*) from public.player_facilities")

echo "== MIGRATION"
psqlc t -f "$MIG" >"$DIR/m1.out" 2>&1 && ok "migration applies on the production schema" || { bad "migration applies" "$(tail -3 $DIR/m1.out)"; exit 1; }
eq "levels multiplied x3 (old 5 -> 15)" "$(q "select count(*) from public.player_facilities where training_level=15 and team_center_level=15")" "16"
eq "levels multiplied x3 (old 1 -> 3)" "$(q "select count(*) from public.player_facilities where training_level=3")" "16"
eq "scouting/technical (old 1) -> 3" "$(q "select count(*) from public.player_facilities where scouting_level=3 and technical_level=3")" "$BEFORE_ROWS"
eq "academy_level defaults to 1" "$(q "select count(*) from public.player_facilities where academy_level=1")" "$BEFORE_ROWS"
SUM1=$(q "select sum(training_level+recovery_level+scouting_level+technical_level+team_center_level) from public.player_facilities")
psqlc t -f "$MIG" >/dev/null 2>&1 && ok "migration is idempotent (second run applies)" || bad "second run" "$(psqlc t -f $MIG | tail -2)"
eq "second run does NOT multiply again" "$(q "select sum(training_level+recovery_level+scouting_level+technical_level+team_center_level) from public.player_facilities")" "$SUM1"
eq "exactly one marker row" "$(q "select count(*) from public.facility_scale_migration")" "1"
has "new scale rejects 16" "$(q "update public.player_facilities set training_level=16 where training_level=15")" "violates check"
eq "upgrades are blocked by default" "$(q "select public.facility_upgrades_enabled()")" "f"

echo "== training parity: same riders, old levels (before) vs x3 levels (after)"
run_set N
for path in v2 leg; do for L in 1 2 3 4 5; do for age in 20 25 29 33; do
  O=${RD[$path.O.$L.$age]}; N=${RD[$path.N.$L.$age]}
  SO=$(q "select a||c||pr from public.snap_o where id='$O'")
  SN=$(q "select r.attributes::text||(r.condition - 'morale' - 'fitness')::text||(select coalesce(string_agg(attribute||'='||round(progress::numeric,6), ',' order by attribute),'') from public.rider_training_progress p where p.rider_id=r.id) from public.riders r where r.id='$N'")
  [ "$SO" = "$SN" ] && ok "$path old L$L age $age: result identical after x3" || bad "$path L$L age $age" "$(python3 -c "
import sys,difflib
a,b=sys.argv[1],sys.argv[2]
i=next((k for k in range(min(len(a),len(b))) if a[k]!=b[k]),min(len(a),len(b)))
print('first difference at',i,'O:',a[max(0,i-40):i+60],'| N:',b[max(0,i-40):i+60])" "$SO" "$SN")"
done; done; done
# (morale and fitness are random in the existing training code, so it is excluded from the comparison)
# the bonus really is in play (otherwise the parity above could be trivially true): L1 vs L5 differ for a 20-year-old
D1=$(q "select attributes->>'climbing' from public.riders where id='${RD[v2.N.1.20]}'"); D5=$(q "select (select progress from public.rider_training_progress where rider_id=r.id and attribute='climbing') from public.riders r where r.id='${RD[v2.N.5.20]}'"); D1P=$(q "select (select progress from public.rider_training_progress where rider_id=r.id and attribute='climbing') from public.riders r where r.id='${RD[v2.N.1.20]}'")
[ "$D5" != "$D1P" ] && ok "bonus is active: level 5 progress differs from level 1" || bad "bonus active" "$D5 vs $D1P"

echo "== helper functions"
eq "effect level 3,6,9,12,15 -> 1..5" "$(q "select string_agg(public.facility_effect_level(x)::text, ',' order by x) from unnest(array[3,6,9,12,15]) x")" "1,2,3,4,5"
eq "effect level of 1,2 stays 1; 4,5 -> 1; 7..8 -> 2" "$(q "select string_agg(public.facility_effect_level(x)::text, ',' order by x) from unnest(array[1,2,4,5,7,8]) x")" "1,1,1,1,2,2"
eq "league caps" "$(q "select string_agg(public.facility_league_cap(l)::text, ',' order by public.facility_league_cap(l)) from unnest(array['rookie','amateur','continental','pro','elite']) l")" "3,6,9,12,15"

echo "== upgrade_facility rules"
M1=$(mkplayer); q "update public.profiles set league='amateur' where id='$M1'" >/dev/null
has "unauthenticated is rejected" "$(printf "set role authenticated;\nselect public.upgrade_facility('training');\n" | psqlc t)" "not_authenticated"
has "blocked while upgrades are disabled" "$(as $M1 "select public.upgrade_facility('training');")" "upgrades_disabled"
has "client cannot flip the switch" "$(as $M1 "update public.facility_settings set upgrades_enabled=true;")" "permission denied"
q "update public.facility_settings set upgrades_enabled=true" >/dev/null
has "invalid facility" "$(as $M1 "select public.upgrade_facility('bogus');")" "invalid_facility"
eq "new manager starts at 1" "$(as $M1 "select training_level||':'||academy_level||':'||team_center_level from public.upgrade_facility('team_center');" | sed 's/^1:1://;s/^/x/')" "x2"
# amateur cap 6: team center 2 -> up to 6
for i in 1 2 3 4; do as $M1 "select public.upgrade_facility('team_center');" >/dev/null; done
eq "team center reaches the Amateur cap 6" "$(q "select team_center_level from public.player_facilities where player_id='$M1'")" "6"
has "team center cannot pass the league cap" "$(as $M1 "select public.upgrade_facility('team_center');")" "facility_cap_reached"
for i in 1 2 3 4 5; do as $M1 "select public.upgrade_facility('training');" >/dev/null; done
eq "other building reaches min(league cap 6, team center 6 + 3)" "$(q "select training_level from public.player_facilities where player_id='$M1'")" "6"
M2=$(mkplayer); q "update public.profiles set league='elite' where id='$M2'" >/dev/null
for i in 1 2 3 4; do as $M2 "select public.upgrade_facility('team_center');" >/dev/null; done      # team center 5
for i in 1 2 3 4 5 6 7; do as $M2 "select public.upgrade_facility('recovery');" >/dev/null; done    # recovery 8 = TC 5 + 3
eq "Team Center +3 rule: recovery stops at 8" "$(q "select recovery_level from public.player_facilities where player_id='$M2'")" "8"
has "Team Center +3 rule rejects the 9th level" "$(as $M2 "select public.upgrade_facility('recovery');")" "facility_cap_reached"
M3=$(mkplayer); q "update public.profiles set league='rookie' where id='$M3'" >/dev/null
has "Rookie has no academy" "$(as $M3 "select public.upgrade_facility('academy');")" "facility_cap_reached"
as $M3 "select public.upgrade_facility('team_center');" >/dev/null; as $M3 "select public.upgrade_facility('team_center');" >/dev/null
has "Rookie cap is 3" "$(as $M3 "select public.upgrade_facility('team_center');")" "facility_cap_reached"
M4=$(mkplayer); q "update public.profiles set league='pro' where id='$M4'" >/dev/null
for i in 1 2 3; do as $M4 "select public.upgrade_facility('academy');" >/dev/null; done
eq "academy upgrades by league cap (not by Team Center)" "$(q "select academy_level from public.player_facilities where player_id='$M4'")" "4"
q "update public.player_facilities set academy_level=12 where player_id='$M4'" >/dev/null
has "Pro academy cap 12" "$(as $M4 "select public.upgrade_facility('academy');")" "facility_cap_reached"
ADM=$(mkplayer); q "insert into public.admin_users (user_id) values ('$ADM')" >/dev/null; q "update public.facility_settings set upgrades_enabled=false" >/dev/null
as $ADM "select public.upgrade_facility('team_center');" >/dev/null && ok "admin is not blocked by the switch" || bad "admin bypass" ""
eq "admin cap is 15" "$(q "select count(*) from pg_proc where proname='upgrade_facility' and prosrc like '%then 15 else%'")" "1"
LV_BEFORE=$(q "select sum(training_level) from public.player_facilities")
as $M1 "update public.player_facilities set training_level=15; insert into public.player_facilities (player_id, training_level) values (gen_random_uuid(), 15);" >/dev/null
eq "players cannot write facility levels directly (RLS: no UPDATE/INSERT policy)" "$(q "select sum(training_level) from public.player_facilities")" "$LV_BEFORE"

echo "== hook: events are processed BEFORE the level changes"
q "create table public.hook_log (at timestamptz default clock_timestamp(), manager uuid, level_at_call int)" >/dev/null
q "create or replace function public.process_manager_events_before_change(p_manager uuid) returns void language plpgsql security definer set search_path=public as \$f\$ begin insert into public.hook_log (manager, level_at_call) select p_manager, team_center_level from public.player_facilities where player_id=p_manager; end; \$f\$" >/dev/null
q "update public.facility_settings set upgrades_enabled=true" >/dev/null
BEFORE_LVL=$(q "select team_center_level from public.player_facilities where player_id='$M2'")
as $M2 "select public.upgrade_facility('team_center');" >/dev/null
eq "hook ran before the update (saw the old level)" "$(q "select level_at_call from public.hook_log where manager='$M2'")" "$BEFORE_LVL"

echo "== training functions are patched and no old scale remains"
eq "no hard-coded 'then 5 else 1' league map left in the two training functions" "$(q "select count(*) from pg_proc where proname in ('apply_development_plan_v2','apply_training_plan_internal') and (prosrc like '%when ''elite'' then 5%')")" "0"
echo "== rollback"
RB="$ROOT/diagnostics/academy/ROLLBACK_facility_scale_15.sql"
has "rollback refuses after real upgrades (levels not 1/3/6/9/12/15)" "$(psqlc t -f $RB | tail -2)" "Rolling back would lose progress"
eq "refused rollback changed nothing (marker still there)" "$(q "select count(*) from public.facility_scale_migration")" "1"
q "update public.player_facilities set training_level=15, recovery_level=12, scouting_level=9, technical_level=6, team_center_level=3 where player_id='${PL[v2.N.5.20]}'" >/dev/null
q "update public.player_facilities set training_level=case when training_level in (1,3,6,9,12,15) then training_level else 3 end, recovery_level=case when recovery_level in (1,3,6,9,12,15) then recovery_level else 3 end, scouting_level=case when scouting_level in (1,3,6,9,12,15) then scouting_level else 3 end, technical_level=case when technical_level in (1,3,6,9,12,15) then technical_level else 3 end, team_center_level=case when team_center_level in (1,3,6,9,12,15) then team_center_level else 3 end" >/dev/null
psqlc t -f "$RB" >/dev/null 2>"$DIR/rb.err" && ok "rollback applies when levels are 1/3/6/9/12/15" || bad "rollback applies" "$(tail -2 $DIR/rb.err)"
eq "rollback: levels divided by 3" "$(q "select training_level||','||recovery_level||','||scouting_level||','||technical_level||','||team_center_level from public.player_facilities where player_id='${PL[v2.N.5.20]}'")" "5,4,3,2,1"
has "rollback: old CHECK is back (6 rejected)" "$(q "update public.player_facilities set training_level=6 where player_id='${PL[v2.N.5.20]}'")" "violates check"
eq "rollback: training functions have no new mapping left" "$(q "select count(*) from pg_proc where proname in ('apply_development_plan_v2','apply_training_plan_internal') and prosrc like '%facility_effect_level%'")" "0"
psqlc t -f "$MIG" >/dev/null 2>&1 && ok "migration can be applied again after a rollback" || bad "re-apply" ""
eq "re-applied: x3 again" "$(q "select training_level from public.player_facilities where player_id='${PL[v2.N.5.20]}'")" "15"

echo; echo "passed $pass, failed $fail"; [ $fail -eq 0 ]

#!/usr/bin/env bash
# Youth academy founding and team state (migration 20261201_06) against a REAL local Postgres 16. Never touches a real database.
#   PGBIN=/usr/lib/postgresql/16/bin bash supabase/tests/academy_founding.test.sh   (run as a non-root OS user, e.g. postgres)
set -u
PGBIN=${PGBIN:-/usr/lib/postgresql/16/bin}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR=${PGTEST_DIR:-$(mktemp -d)}; PORT=${PGTEST_PORT:-5502}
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
for m in $(ls "$ROOT"/migrations/*.sql | sort ); do
  psqlc t -f "$m" >/dev/null 2>"$DIR/m.err" || { echo "migration $(basename $m) failed: $(tail -2 $DIR/m.err)"; exit 1; }
done
mkplayer() { q "insert into auth.users default values returning id" | head -1; }
mkmgr() { local P; P=$(mkplayer); q "update public.profiles set league='$1' where id='$P'" >/dev/null; q "insert into public.player_facilities (player_id, academy_level) values ('$P', $2) on conflict (player_id) do update set academy_level = $2" >/dev/null; q "insert into public.academy_manager_state (manager_id, founded_at) values ('$P', now()) on conflict (manager_id) do update set founded_at = now()" >/dev/null; echo $P; }
q "update public.academy_settings set enabled = true" >/dev/null
CUR=$(q "select public.game_week_index(now())")               # the current game week; weeks < CUR are complete
echo "current game week = $CUR"
# a junior with a FIXED, identical start state (so two juniors can be compared); joined at the start of game week $2 minus 1 hour
mkjunior() { # manager joined_week [kind] [joined_age]
  local kind=${3:-u19} age=${4:-17}
  q "with r as (insert into public.academy_offers (manager_id, week_key, kind, first_name, surname, country_iso2, country_name, age, ovr, valid_until)
        values ('$1', date '2026-01-04' + (random()*1000)::int*7, '$kind', 'T', 'Junior', 'SK', 'Slovakia', $age, 50, now()) returning id),
     j as (insert into public.academy_riders (manager_id, offer_id, kind, first_name, surname, country_iso2, country_name, joined_age, joined_season, ovr, accepted_at)
        select '$1', r.id, '$kind', 'T', 'Junior', 'SK', 'Slovakia', $age, public.academy_season_number(public.academy_week_start($2) - interval '1 hour'), 50, public.academy_week_start($2) - interval '1 hour' from r returning id)
     insert into public.academy_rider_hidden (rider_id, attributes, shape, aptitude, potential, trainability, professionalism, recovery, vitality)
        select j.id, '{\"climbing\":45,\"hills\":44,\"flat\":46,\"sprint\":40,\"timeTrial\":43,\"endurance\":47,\"acceleration\":42,\"descending\":38,\"bikeHandling\":36,\"cornering\":37,\"packRiding\":35,\"wetHandling\":34,\"roughSurface\":33,\"positioning\":30,\"attackTiming\":28,\"reaction\":29,\"energyManagement\":27,\"breakawaySkill\":26,\"experience\":8}'::jsonb,
               'climber', '{\"climbing\":0.4,\"hills\":0.2,\"flat\":-0.3,\"sprint\":-0.2,\"timeTrial\":0.0,\"endurance\":0.1,\"acceleration\":0.1,\"descending\":0.3,\"bikeHandling\":0.0,\"cornering\":0.1,\"packRiding\":-0.2,\"wetHandling\":0.0,\"roughSurface\":-0.1}'::jsonb, 70, 60, 55, 50, 50 from j
     returning (select id from j)" | head -1; }
ATTRS() { python3 -c "
import json
keys='climbing hills flat sprint timeTrial endurance acceleration positioning attackTiming reaction energyManagement breakawaySkill descending bikeHandling cornering packRiding roughSurface wetHandling experience'.split()
print(json.dumps({k:$1 for k in keys}))"; }
COND='{"energy":70,"fatigue":30,"form":50,"fitness":60,"morale":70}'
mkrider() { q "insert into public.riders (player_id, first_name, surname, country_name, country_iso2, age, attributes, condition, condition_previous, inferred_archetype, potential, trainability, professionalism, recovery, vitality, aptitude_profile, created_at) values ('$1','T','R','Slovakia','SK',25,'$(ATTRS 125)','$COND','$COND','climber',80,70,60,60,60,'{}', now() - interval '400 days') returning id" | head -1; }
# a manager with a main rider; prints "manager rider"
mkteam() { local m r; m=$(mkmgr elite 1); r=$(mkrider $m); echo "$m $r"; }
# registration of the main rider (owner insert, so the season and the time can be chosen): rider tour season registered_at_sql
reg() { q "insert into public.tour_registrations (rider_id, tour_id, season_id, registered_at) values ('$1','$2','$3',$4) returning id" | head -1; }
WS() { q "select public.academy_week_start($1)"; }                        # start of a game week
before() { echo "public.academy_week_start($1) - interval '2 days'"; }    # a registration time before the week
q "select public.activate_game_calendar_v2(true)" >/dev/null
eq "calendar V2 is active in the test database (Tours in weeks 2, 4, 6, 8, 10)" "$(q "select string_agg(week_number::text, ',' order by week_number) from public.tour_schedule")" "2,4,6,8,10"
# season-2 Tours: highlands = game week 11, danube = 13, coastal = 15 (current, not over), northern = 17, silver = 19
GW_H=11; GW_D=13; GW_C=15
entries() { q "select count(*) from public.academy_tour_entries where junior_id='$1'"; }
expattr() { q "select attributes ->> 'experience' from public.academy_rider_hidden where rider_id='$1'"; }

jq() { python3 -c "import sys,json; d=json.loads(sys.stdin.read()); print($1)"; }
st() { as "$1" "select public.academy_my_state()"; }
fld() { st "$1" | jq "d['$2']"; }
nf() { local P; P=$(mkplayer); q "update public.profiles set league='$1' where id='$P'" >/dev/null; echo $P; }          # a manager that has NOT founded the academy
lg() { q "update public.profiles set league='$2' where id='$1'" >/dev/null; }
newweek() { q "update public.academy_offers set week_key = week_key - 7 where manager_id='$1'" >/dev/null; }             # pretend the next week has come
CAP=$(q "select (public.academy_cfg('capacity'))::int")

echo "== 1. Rookie without an academy"
M=$(nf rookie)
eq "state: nothing to found, nothing accessible, no unlock window, no type" "$(fld $M can_found) $(fld $M accessible) $(fld $M prompt_pending) $(fld $M kind) $(fld $M founded)" "False False False None False"
has "founding is refused in Rookie (server rule)" "$(as $M "select public.academy_found()")" "academy_not_available_in_league"
has "no candidates in Rookie" "$(as $M "select public.academy_claim_weekly_offer()")" "academy_not_available_in_league"
has "the academy team cannot be selected" "$(as $M "select public.academy_set_team('academy')")" "academy_not_available"
eq "the main team can always be selected" "$(as $M "select public.academy_set_team('main')" >/dev/null; fld $M last_team)" "main"

echo "== 2. first promotion to Amateur: unlock window, nothing happens by itself"
lg $M amateur
eq "can found U23, the unlock window is pending, still not accessible, switch hidden" "$(fld $M can_found) $(fld $M kind) $(fld $M prompt_pending) $(fld $M accessible)" "True u23 True False"
has "no weekly candidate before founding" "$(as $M "select public.academy_claim_weekly_offer()")" "academy_not_founded"
eq "no offer was created" "$(q "select count(*) from public.academy_offers where manager_id='$M'")" "0"

echo "== 3. 'Možno neskôr': the window does not come back, founding stays possible"
as $M "select public.academy_dismiss_prompt()" >/dev/null
T1=$(q "select prompt_dismissed_at from public.academy_manager_state where manager_id='$M'")
eq "prompt gone, founding still possible" "$(fld $M prompt_pending) $(fld $M can_found)" "False True"
as $M "select public.academy_dismiss_prompt()" >/dev/null
eq "dismissing again changes nothing (idempotent, the first time stays)" "$(q "select prompt_dismissed_at from public.academy_manager_state where manager_id='$M'")" "$T1"

echo "== 4. founding later (through the facilities)"
R=$(as $M "select public.academy_found()")
eq "founded U23, not already founded" "$(echo "$R" | jq "d['founded'], d['kind'], d['already_founded']")" "True u23 False"
eq "now accessible, nothing left to found" "$(fld $M accessible) $(fld $M founded) $(fld $M can_found) $(fld $M prompt_pending)" "True True False False"
eq "the academy starts at level 1 (founding changes no level)" "$(q "select public.academy_effective_level('$M')")" "1"
eq "weekly candidates start: a U23 offer" "$(as $M "select public.academy_claim_weekly_offer() ->> 'kind'")" "u23"
eq "one state row, one founding event" "$(q "select count(*) from public.academy_manager_state where manager_id='$M'")/$(q "select count(*) from public.academy_events where manager_id='$M' and kind='academy_founded'")" "1/1"

echo "== 5. repeated clicks on founding"
eq "founding again is harmless and says so" "$(as $M "select public.academy_found() ->> 'already_founded'")" "true"
N=$(nf amateur)
for i in 1 2 3 4 5 6; do ( as $N "select public.academy_found()" > "$DIR/f.$i" 2>&1 ) & done; wait
eq "6 parallel founding calls: exactly one founding event and one state row" "$(q "select count(*) from public.academy_events where manager_id='$N' and kind='academy_founded'")/$(q "select count(*) from public.academy_manager_state where manager_id='$N'")" "1/1"
eq "...and exactly one of the calls reported 'not already founded'" "$(cat $DIR/f.* | grep -c '"already_founded": false')" "1"

echo "== 6. remembering the team"
eq "default is the main team" "$(fld $M last_team)" "main"
as $M "select public.academy_set_team('academy')" >/dev/null
eq "academy remembered" "$(fld $M last_team)" "academy"
has "an unknown team is refused" "$(as $M "select public.academy_set_team('x')")" "invalid_team"
as $M "select public.academy_set_team('main')" >/dev/null
eq "main remembered" "$(fld $M last_team)" "main"

echo "== 7. Amateur -> Continental: new candidates U19, the U23 junior stays, level kept"
q "insert into public.player_facilities (player_id, academy_level) values ('$M', 5) on conflict (player_id) do update set academy_level = 5" >/dev/null
O=$(as $M "select public.academy_claim_weekly_offer() ->> 'id'")
as $M "select public.academy_accept_offer('$O')" >/dev/null
lg $M continental; newweek $M
eq "switch type is now U19" "$(fld $M kind)" "u19"
eq "the next candidate is U19" "$(as $M "select public.academy_claim_weekly_offer() ->> 'kind'")" "u19"
eq "the U23 junior stays and is active" "$(q "select kind || '/' || status from public.academy_riders where manager_id='$M'")" "u23/active"
O2=$(q "select id from public.academy_offers where manager_id='$M' and status='open'")
as $M "select public.academy_accept_offer('$O2')" >/dev/null
eq "capacity is still $CAP places: 2 juniors (U23 + U19) use 2" "$(q "select count(*) from public.academy_riders where manager_id='$M' and status='active'")" "2"
eq "the built level of the academy is kept" "$(q "select academy_level from public.player_facilities where player_id='$M'")" "5"

echo "== 8. Continental -> Amateur"
lg $M amateur; newweek $M
eq "type back to U23, new candidate U23, the U19 junior stays" "$(fld $M kind) $(as $M "select public.academy_claim_weekly_offer() ->> 'kind'") $(q "select count(*) from public.academy_riders where manager_id='$M' and kind='u19' and status='active'")" "u23 u23 1"
has "a U19 offer can no longer be accepted in Amateur" "$(q "insert into public.academy_offers (manager_id, week_key, kind, first_name, surname, country_iso2, country_name, age, ovr, valid_until) values ('$M', date '2020-01-05', 'u19', 'A','B','SK','Slovakia',17,50, now() + interval '1 day') returning id" | head -1 > $DIR/oid; as $M "select public.academy_accept_offer('$(head -1 $DIR/oid)')")" "academy_not_available_in_league"

echo "== 9. relegation to Rookie with juniors: they stay, no candidates"
lg $M rookie; newweek $M
eq "still accessible (2 juniors), no type, nothing to found" "$(fld $M accessible) $(fld $M kind) $(fld $M can_found) $(fld $M active_juniors)" "True None False 2"
has "no new candidates in Rookie" "$(as $M "select public.academy_claim_weekly_offer()")" "academy_not_available_in_league"
eq "the academy team can still be selected" "$(as $M "select public.academy_set_team('academy')" >/dev/null; fld $M last_team)" "academy"
eq "the juniors are listed by the overview" "$(as $M "select jsonb_array_length(public.academy_my_overview() -> 'juniors')")" "2"

echo "== 10. the last junior leaves in Rookie: the switch disappears"
for J in $(q "select id from public.academy_riders where manager_id='$M' and status='active'"); do as $M "select public.academy_release_junior('$J')" >/dev/null; done
eq "not accessible any more, and the remembered team falls back to main" "$(fld $M accessible) $(fld $M last_team)" "False main"
has "the academy team is refused now" "$(as $M "select public.academy_set_team('academy')")" "academy_not_available"
eq "the built level is kept for the next promotion" "$(q "select academy_level from public.player_facilities where player_id='$M'")" "5"

echo "== 11. promotion again: no new founding"
lg $M amateur
eq "accessible at once, no window, nothing to found" "$(fld $M accessible) $(fld $M can_found) $(fld $M prompt_pending)" "True False False"
eq "founding again only says it already exists; still ONE founding event" "$(as $M "select public.academy_found() ->> 'already_founded'")/$(q "select count(*) from public.academy_events where manager_id='$M' and kind='academy_founded'")" "true/1"

echo "== 12. the global feature flag and unauthorised access"
q "update public.academy_settings set enabled = false" >/dev/null
eq "flag OFF: nothing is accessible or foundable" "$(fld $M enabled) $(fld $M accessible) $(fld $N can_found)" "False False False"
has "flag OFF: founding refused" "$(as $N "select public.academy_found()")" "academy_disabled"
has "flag OFF: the academy team is refused" "$(as $M "select public.academy_set_team('academy')")" "academy_not_available"
q "update public.academy_settings set enabled = true" >/dev/null
has "not logged in: state" "$(as '' "select public.academy_my_state()")" "not_authenticated"
has "not logged in: founding" "$(as '' "select public.academy_found()")" "not_authenticated"
has "a client cannot read the individual state table" "$(as $M "select * from public.academy_manager_state" 2>&1)" "permission denied"
has "a client cannot write it" "$(as $M "update public.academy_manager_state set founded_at = now()" 2>&1)" "permission denied"
has "a client cannot call the internal checks" "$(as $M "select public.academy_is_accessible('$M')")" "permission denied"
has "a manager of ANOTHER league cannot found for himself by guessing: Rookie again" "$(R2=$(nf rookie); as $R2 "select public.academy_found()")" "academy_not_available_in_league"

echo "== 13. existing data is kept (backfill of migration 06)"
B1=$(mkmgr amateur 1); B2=$(mkmgr amateur 1); B3=$(mkmgr elite 5); B4=$(nf rookie)
JB=$(mkjunior $B1 8)
q "insert into public.academy_offers (manager_id, week_key, kind, first_name, surname, country_iso2, country_name, age, ovr, valid_until) values ('$B2', date '2026-01-04', 'u23', 'A','B','SK','Slovakia',20,50, now() + interval '1 day')" >/dev/null
q "delete from public.academy_manager_state where manager_id in ('$B1','$B2','$B3','$B4')" >/dev/null      # the state of a database from before this migration
eq "before the backfill nobody is founded" "$(fld $B1 founded) $(fld $B2 founded) $(fld $B3 founded)" "False False False"
psqlc t -f "$ROOT/migrations/20261201_06_academy_founding.sql" >/dev/null 2>&1
eq "junior only / offer only / built level above 1: founded, nothing to found again" "$(fld $B1 founded) $(fld $B2 founded) $(fld $B3 founded)" "True True True"
eq "a manager with nothing (Rookie) is not founded" "$(fld $B4 founded)" "False"
eq "the junior of B1 is still there and the manager reaches the academy" "$(q "select status from public.academy_riders where id='$JB'") $(fld $B1 accessible)" "active True"
eq "re-running the migration changes no founding time" "$(q "select count(*) from public.academy_manager_state where manager_id in ('$B1','$B2','$B3')")" "3"

echo "== 14. rollback and re-apply"
NJ=$(q "select count(*) from public.academy_riders"); NO=$(q "select count(*) from public.academy_offers")
psqlc t -f "$ROOT/diagnostics/academy/ROLLBACK_academy_founding.sql" >/dev/null 2>&1
eq "after the rollback: state table and RPCs are gone, juniors and offers untouched" "$(q "select (to_regclass('public.academy_manager_state') is null)::text || ',' || (to_regprocedure('public.academy_my_state()') is null)::text || ',' || (select count(*) from public.academy_riders) || ',' || (select count(*) from public.academy_offers)")" "true,true,$NJ,$NO"
eq "the gate is the empty stub again: a not-founded manager receives candidates (old behaviour)" "$(R3=$(nf amateur); as $R3 "select public.academy_claim_weekly_offer() ->> 'kind'")" "u23"
psqlc t -f "$ROOT/migrations/20261201_06_academy_founding.sql" >/dev/null 2>&1
eq "migration 06 can be applied again after the rollback" "$(q "select (to_regprocedure('public.academy_my_state()') is not null)::text")" "true"
eq "re-running migration 02 keeps the real gate" "$(psqlc t -f "$ROOT/migrations/20261130_02_academy_foundation.sql" >/dev/null 2>&1; q "select (position('academy_not_founded' in pg_get_functiondef('public.academy_require_founded(uuid)'::regprocedure)) > 0)::text")" "true"

echo
echo "PASS: $pass  FAIL: $fail"
[ $fail -eq 0 ]

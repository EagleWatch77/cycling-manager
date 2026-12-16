#!/usr/bin/env bash
# Youth academy departure and successor (migration 20261130_05) against a REAL local Postgres 16. Never touches a real database.
#   PGBIN=/usr/lib/postgresql/16/bin bash supabase/tests/academy_departure.test.sh   (run as a non-root OS user, e.g. postgres)
set -u
PGBIN=${PGBIN:-/usr/lib/postgresql/16/bin}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR=${PGTEST_DIR:-$(mktemp -d)}; PORT=${PGTEST_PORT:-5501}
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
. "$(dirname "$0")/fixed_clock.sh"; fixed_clock_start "$PGBIN" "$DIR" "$PORT"   # controlled clock (see fixed_clock.sh)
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

WS10=$(q "select public.academy_week_start(10)")                      # start of season 2 = the transition of every age
dep() { as "$1" "select public.academy_my_departures()"; }
jq() { python3 -c "import sys,json; d=json.loads(sys.stdin.read()); print($1)"; }
status() { q "select status || '/' || coalesce(left_reason,'-') from public.academy_riders where id='$1'"; }

echo "== 1. mandatory departure at the age transition (safe temporary state: not deleted, no place, no price)"
read M1 R1 <<< "$(mkteam)"
JU19=$(mkjunior $M1 7 u19 19)          # age 19 in season 1 -> 20 in season 2: must leave at the start of season 2
JU23=$(mkjunior $M1 7 u23 23)          # 23 -> 24
JU19b=$(mkjunior $M1 7 u19 18)         # 18 -> 19 in season 2: stays
as $M1 "select public.academy_my_departures()" >/dev/null
eq "U19 aged 19 departs at 20" "$(status $JU19)" "departed/age"
eq "U23 aged 23 departs at 24" "$(status $JU23)" "departed/age"
eq "U19 aged 18 is still active in season 2 (age 19)" "$(status $JU19b)" "active/-"
eq "left_at is the START of season 2 (the transition), not the time of processing" "$(q "select (left_at = public.academy_week_start(10))::text from public.academy_riders where id='$JU19'")" "true"
eq "trained exactly the weeks before the transition (7, 8, 9)" "$(q "select string_agg(game_week::text, ',' order by game_week) from public.academy_training_log where rider_id='$JU19'")" "7,8,9"
eq "the departed junior is NOT deleted: record and hidden data stay for the market stage" "$(q "select count(*) from public.academy_riders r join public.academy_rider_hidden h on h.rider_id = r.id where r.id in ('$JU19','$JU23')")" "2"
eq "the departed junior does not occupy a place (occupancy 1 of 3)" "$(as $M1 "select public.academy_my_overview() ->> 'occupied'")" "1"
eq "a departure event was recorded" "$(q "select count(*) from public.academy_events where kind='junior_aged_out' and manager_id='$M1'")" "2"
eq "the main rider is untouched (no automatic replacement)" "$(q "select count(*) from public.riders where player_id='$M1'")" "1"
D=$(dep $M1)
eq "page data: 2 departed, awaiting the market, age at leaving 20 / 24" "$(echo "$D" | jq "len(d['departed']), sorted(x['age'] for x in d['departed']), set(x['market_state'] for x in d['departed']), set(x['reason'] for x in d['departed'])")" "2 [20, 24] {'awaiting_market'} {'age'}"
eq "no price, fee, penalty or hidden value in the departure JSON" "$(echo "$D" | jq "sorted(set(k for x in d['departed'] for k in x))")" "['age', 'country_iso2', 'country_name', 'first_name', 'junior_id', 'kind', 'last_name', 'left_at', 'market_state', 'ovr', 'reason']"
eq "released juniors are not listed as departed" "$(as $M1 "select public.academy_release_junior('$JU19b')" >/dev/null; echo "$(dep $M1)" | jq "len(d['departed'])")" "2"
has "a departed junior cannot be released again" "$(as $M1 "select public.academy_release_junior('$JU19')")" "junior_not_found"
eq "departed juniors are never trained again" "$(as $M1 "select public.academy_process_my_training()" >/dev/null; q "select count(*) from public.academy_training_log where rider_id='$JU19' and game_week >= 10")" "0"

echo "== 2. when must a junior leave (page data)"
read M2 R2 <<< "$(mkteam)"
JA=$(mkjunior $M2 7 u19 18); JB=$(mkjunior $M2 7 u23 22)
D=$(dep $M2)
eq "U19 aged 19 now leaves at 20 at the start of season 3; U23 aged 23 leaves at 24 then too" "$(echo "$D" | jq "sorted((x['leaves_age'], x['leaves_at'][:10]) for x in d['juniors']) == sorted([(20, '$(q "select to_char(public.academy_week_start(20) at time zone 'UTC','YYYY-MM-DD')")'), (24, '$(q "select to_char(public.academy_week_start(20) at time zone 'UTC','YYYY-MM-DD')")')])")" "True"
eq "both are still active and trained weeks 7..14" "$(q "select count(*) from public.academy_training_log where rider_id in ('$JA','$JB')")" "16"
eq "as a successor each would be allowed one more year (leaves a year later)" "$(echo "$D" | jq "all(x['leaves_at_as_successor'] > x['leaves_at'] for x in d['juniors'])")" "True"

echo "== 3. successor: one at a time, change, cancel"
read M3 R3 <<< "$(mkteam)"
S1=$(mkjunior $M3 8 u19 17); S2=$(mkjunior $M3 8 u19 17); S3=$(mkjunior $M3 8 u19 17)
as $M3 "select public.academy_set_successor('$S1')" >/dev/null
eq "S1 is the successor, page data agrees" "$(echo "$(dep $M3)" | jq "d['successor_id'] == '$S1'")" "True"
as $M3 "select public.academy_set_successor('$S1')" >/dev/null
eq "setting the same junior again changes nothing (idempotent)" "$(q "select count(*) from public.academy_riders where manager_id='$M3' and is_successor")" "1"
as $M3 "select public.academy_set_successor('$S2')" >/dev/null
eq "changing the successor replaces the previous one: still exactly ONE" "$(q "select string_agg(id::text, ',') from public.academy_riders where manager_id='$M3' and is_successor")" "$S2"
eq "the replaced young junior simply stays (inside the limit)" "$(status $S1)" "active/-"
eq "the successor keeps one of the three places (occupancy 3)" "$(as $M3 "select public.academy_my_overview() ->> 'occupied'")" "3"
has "the database refuses a second successor (unique index)" "$(q "update public.academy_riders set is_successor = true where id='$S3'" 2>&1)" "duplicate key"
as $M3 "select public.academy_clear_successor()" >/dev/null
eq "cancelling removes the successor" "$(q "select count(*) from public.academy_riders where manager_id='$M3' and is_successor")" "0"
eq "cancelling when there is none is harmless" "$(as $M3 "select public.academy_clear_successor()" >/dev/null; echo ok)" "ok"
has "somebody else's junior cannot be made a successor" "$(as $M3 "select public.academy_set_successor('$JA')")" "junior_not_found"
has "an unknown junior cannot be made a successor" "$(as $M3 "select public.academy_set_successor('00000000-0000-0000-0000-000000000000')")" "junior_not_found"
has "a client cannot write the flag directly" "$(as $M3 "update public.academy_riders set is_successor = true where id='$S3'" 2>&1)" "permission denied"
has "a client cannot call the internal departure functions" "$(as $M3 "select public.academy_depart_junior('$S3', now(), 'age')")" "permission denied"
q "update public.academy_settings set enabled = false" >/dev/null
has "the flag OFF: set refused" "$(as $M3 "select public.academy_set_successor('$S3')")" "academy_disabled"
q "update public.academy_settings set enabled = true" >/dev/null

echo "== 4. an over-limit successor: allowed one more year, then he leaves; cancelling / replacing sends him away at once"
read M4 R4 <<< "$(mkteam)"
O=$(mkjunior $M4 7 u19 19); Y=$(mkjunior $M4 7 u19 17)
q "update public.academy_riders set is_successor = true where id='$O'" >/dev/null
as $M4 "select public.academy_my_departures()" >/dev/null
eq "successor aged 20 (limit 19 + 1) stays active in season 2" "$(status $O)" "active/-"
eq "he keeps training in season 2 (weeks 7..14) but does not race (no entry possible: age 20 > 19)" "$(q "select count(*) from public.academy_training_log where rider_id='$O'")/$(q "select count(*) from public.academy_tour_entries where junior_id='$O'")" "8/0"
eq "page data: over the category limit, leaves at age 21 at the start of season 3" "$(echo "$(dep $M4)" | jq "[x for x in d['juniors'] if x['junior_id']=='$O'][0]['over_category_limit'], [x for x in d['juniors'] if x['junior_id']=='$O'][0]['leaves_age']")" "True 21"
as $M4 "select public.academy_clear_successor()" >/dev/null
eq "cancelling the succession: the over-limit junior leaves at once" "$(status $O)" "departed/age"
eq "...left_at is now, not in the past" "$(q "select (left_at > now() - interval '1 minute')::text from public.academy_riders where id='$O'")" "true"
eq "the young junior is untouched" "$(status $Y)" "active/-"
read M5 R5 <<< "$(mkteam)"
O2=$(mkjunior $M5 7 u19 19); Y2=$(mkjunior $M5 7 u19 17)
q "update public.academy_riders set is_successor = true where id='$O2'" >/dev/null
as $M5 "select public.academy_set_successor('$Y2')" >/dev/null
eq "replacing an over-limit successor sends him away; the new one is the successor" "$(status $O2) $(q "select is_successor::text from public.academy_riders where id='$Y2'")" "departed/age true"
echo "-- a successor who reaches limit + 1 leaves at the start of that season (late processing is fair)"
read M6 R6 <<< "$(mkteam)"
O3=$(mkjunior $M6 7 u19 19); q "update public.academy_riders set is_successor = true, joined_season = 0 where id='$O3'" >/dev/null      # 20 in season 1, 21 in season 2
as $M6 "select public.academy_my_departures()" >/dev/null
eq "he leaves at the start of season 2 (age 21 > 20)" "$(status $O3) $(q "select (left_at = public.academy_week_start(10))::text from public.academy_riders where id='$O3'")" "departed/age true"
eq "trained only up to the transition (weeks 7..9)" "$(q "select max(game_week) from public.academy_training_log where rider_id='$O3'")" "9"

echo "== 5. departure cancels the waiting Tour entries, a Rookie manager still sees and manages his juniors"
read M7 R7 <<< "$(mkteam)"; J7=$(mkjunior $M7 8)
reg $R7 silver-horizon-tour season-2 "now()" >/dev/null
eq "a waiting entry exists" "$(entries $J7)" "1"
q "select public.academy_depart_junior('$J7', now(), 'age')" >/dev/null
eq "the departure cancels it" "$(entries $J7)" "0"
M8=$(mkmgr rookie 1); q "insert into public.riders (player_id, first_name, surname, country_name, country_iso2, age, attributes, condition, condition_previous, inferred_archetype, potential, trainability, professionalism, recovery, vitality, aptitude_profile, created_at) values ('$M8','T','R','Slovakia','SK',25,'$(ATTRS 125)','$COND','$COND','climber',80,70,60,60,60,'{}', now() - interval '400 days')" >/dev/null 2>&1
J8=$(mkjunior $M8 8 u19 17)
eq "Rookie: set successor works and is shown (juniors stay manageable)" "$(as $M8 "select public.academy_set_successor('$J8')" >/dev/null; echo "$(dep $M8)" | jq "d['enabled'], d['successor_id'] == '$J8'")" "True True"

echo "== 6. re-running and rollback"
eq "migration 05 can be applied again" "$(psqlc t -f "$ROOT/migrations/20261130_05_academy_departure.sql" >/dev/null 2>&1; q "select (to_regprocedure('public.academy_set_successor(uuid)') is not null)::text")" "true"
eq "re-running migrations 03 and 05 keeps the real departure step" "$(psqlc t -f "$ROOT/migrations/20261130_03_academy_training.sql" >/dev/null; psqlc t -f "$ROOT/migrations/20261130_05_academy_departure.sql" >/dev/null; q "select (position('academy_over_limit_start' in pg_get_functiondef('public.academy_after_due_junior(uuid)'::regprocedure)) > 0)::text")" "true"
N_DEP=$(q "select count(*) from public.academy_riders where status='departed'")
psqlc t -f "$ROOT/diagnostics/academy/ROLLBACK_academy_departure.sql" >/dev/null 2>&1
eq "rollback: RPCs and the index are gone, hook is the empty stub" "$(q "select (to_regprocedure('public.academy_set_successor(uuid)') is null)::text || ',' || (to_regprocedure('public.academy_my_departures()') is null)::text || ',' || (to_regclass('public.academy_one_successor') is null)::text || ',' || (position('academy_over_limit_start' in pg_get_functiondef('public.academy_after_due_junior(uuid)'::regprocedure)) = 0)::text")" "true,true,true,true"
eq "rollback does NOT delete or revert the departed riders" "$(q "select count(*) from public.academy_riders where status='departed'")" "$N_DEP"
read M9 R9 <<< "$(mkteam)"; J9=$(mkjunior $M9 8); as $M9 "select public.academy_process_my_training()" >/dev/null
eq "weekly training still works after the rollback" "$(q "select (count(*) > 0)::text from public.academy_training_log where rider_id='$J9'")" "true"
psqlc t -f "$ROOT/migrations/20261130_05_academy_departure.sql" >/dev/null 2>&1
eq "migration 05 can be applied again after the rollback" "$(q "select (to_regprocedure('public.academy_set_successor(uuid)') is not null)::text")" "true"

echo
echo "PASS: $pass  FAIL: $fail"
[ $fail -eq 0 ]

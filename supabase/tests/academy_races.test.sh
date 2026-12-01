#!/usr/bin/env bash
# Youth academy junior races (migration 20261130_04) against a REAL local Postgres 16. Never touches a real database.
#   PGBIN=/usr/lib/postgresql/16/bin bash supabase/tests/academy_races.test.sh   (run as a non-root OS user, e.g. postgres)
set -u
PGBIN=${PGBIN:-/usr/lib/postgresql/16/bin}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR=${PGTEST_DIR:-$(mktemp -d)}; PORT=${PGTEST_PORT:-5500}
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
mkmgr() { local P; P=$(mkplayer); q "update public.profiles set league='$1' where id='$P'" >/dev/null; q "insert into public.player_facilities (player_id, academy_level) values ('$P', $2) on conflict (player_id) do update set academy_level = $2" >/dev/null; echo $P; }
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

echo "== 1. a junior starts the Tours his manager's MAIN rider is registered for, and only those that are over"
read M R <<< "$(mkteam)"; J=$(mkjunior $M 8)
reg $R highlands-tour season-2 "$(before $GW_H)" >/dev/null; reg $R danube-tour season-2 "$(before $GW_D)" >/dev/null; reg $R coastal-tour season-2 "$(before $GW_C)" >/dev/null
as $M "select public.academy_process_my_training()" >/dev/null
eq "2 finished Tours (Highlands, Danube); Coastal is not over yet" "$(entries $J)" "2"
eq "status finished, +2 experience each" "$(q "select string_agg(tour_id || ':' || status || ':' || experience_gained, ',' order by game_week) from public.academy_tour_entries where junior_id='$J'")" "highlands-tour:finished:2,danube-tour:finished:2"
eq "experience attribute 8 + 4 = 12" "$(expattr $J)" "12"
eq "stored OVR = the F4 formula after the experience" "$(q "select (r.ovr = public.rider_overall_rating(h.attributes))::text from public.academy_riders r join public.academy_rider_hidden h on h.rider_id = r.id where r.id='$J'")" "true"
eq "OVR history has 2 'tour' rows" "$(q "select count(*) from public.academy_ovr_history where rider_id='$J' and reason='tour'")" "2"
as $M "select public.academy_process_my_training()" >/dev/null
eq "idempotent: still 2 entries and experience 12" "$(entries $J)/$(expattr $J)" "2/12"

echo "== 2. who does NOT start"
read M2 R2 <<< "$(mkteam)"; J2=$(mkjunior $M2 8)                                  # main rider not registered anywhere
as $M2 "select public.academy_process_my_training()" >/dev/null
eq "no registration -> no start (no AI, no automatic entry without the main rider)" "$(entries $J2)" "0"
read M3 R3 <<< "$(mkteam)"; J3=$(mkjunior $M3 8)
reg $R3 highlands-tour season-2 "public.academy_week_start($GW_H) + interval '1 hour'" >/dev/null   # registered AFTER the Tour week began
as $M3 "select public.academy_process_my_training()" >/dev/null
eq "registration after the Tour week began -> no start" "$(entries $J3)" "0"
read M4 R4 <<< "$(mkteam)"; J4=$(mkjunior $M4 12)                                 # joined after Highlands (game week 11)
reg $R4 highlands-tour season-2 "$(before $GW_H)" >/dev/null; reg $R4 danube-tour season-2 "$(before $GW_D)" >/dev/null
as $M4 "select public.academy_process_my_training()" >/dev/null
eq "joined after Highlands: starts only Danube" "$(q "select string_agg(tour_id, ',') from public.academy_tour_entries where junior_id='$J4'")" "danube-tour"
read M5 R5 <<< "$(mkteam)"; J5=$(mkjunior $M5 8)
reg $R5 highlands-tour season-1 "public.academy_week_start(0)" >/dev/null           # a Tour of an OLDER season before he joined
as $M5 "select public.academy_process_my_training()" >/dev/null
eq "an older season's registration before he joined -> no start" "$(entries $J5)" "0"
has "client cannot create or change entries" "$(as $M "insert into public.academy_tour_entries (junior_id, season_id, tour_id, game_week, kind, status, experience_gained, ovr_at_race, registered_at) values ('$J','s','t',1,'u19','finished',2,50,now())" 2>&1)" "permission denied"
has "client cannot call the internal race step" "$(as $M "select public.academy_after_training_week('$J', 11, true)")" "permission denied"
has "client cannot call process_all_due" "$(as $M "select public.academy_process_all_due()")" "permission denied"

echo "== 3. successor and age limit: a successor trains longer but does not race"
read M6 R6 <<< "$(mkteam)"; read M7 R7 <<< "$(mkteam)"
J6=$(mkjunior $M6 7 u19 19); J7=$(mkjunior $M7 7 u19 19)
q "update public.academy_riders set joined_season = 1 where id in ('$J6','$J7')" >/dev/null
q "update public.academy_riders set is_successor = true where id='$J7'" >/dev/null
for r in $R6 $R7; do reg $r northern-crown-tour season-1 "public.academy_week_start(0) + interval '1 day'" >/dev/null; reg $r danube-tour season-2 "$(before $GW_D)" >/dev/null; done
as $M6 "select public.academy_process_my_training()" >/dev/null; as $M7 "select public.academy_process_my_training()" >/dev/null
eq "regular junior: trained weeks 7..9 (age 19) only" "$(q "select count(*) from public.academy_training_log where rider_id='$J6'")" "3"
eq "regular junior raced Northern Crown (season 1, age 19) and not Danube (age 20)" "$(q "select string_agg(season_id || '/' || tour_id, ',') from public.academy_tour_entries where junior_id='$J6'")" "season-1/northern-crown-tour"
eq "successor: trains weeks 7..14 (one year longer)" "$(q "select count(*) from public.academy_training_log where rider_id='$J7'")" "8"
eq "successor never races (no entry, experience unchanged)" "$(entries $J7)/$(expattr $J7)" "0/8"
eq "successor beyond the extra year stops training (age 21 > 20): none in this season" "$(q "select count(*) from public.academy_training_log where rider_id='$J7' and game_week >= 20")" "0"

echo "== 4. simple results: order by OVR after the week, ties share the place, only real juniors, no foreign data"
read MA RA <<< "$(mkteam)"; read MB RB <<< "$(mkteam)"; read MC RC <<< "$(mkteam)"
JA=$(mkjunior $MA 8); JB=$(mkjunior $MB 8); JC=$(mkjunior $MC 8)
q "update public.academy_rider_hidden set attributes = (select jsonb_object_agg(key, case when key in ('climbing','hills','flat','sprint','timeTrial','endurance','acceleration') then (value::int + 25) else value::int end) from jsonb_each_text(attributes)) where rider_id='$JB'" >/dev/null
for r in $RA $RB $RC; do reg $r highlands-tour season-2 "$(before $GW_H)" >/dev/null; done
OUT=$(as $MA "select public.academy_my_races()")
eq "results contain only MY junior" "$(echo "$OUT" | python3 -c "import sys,json; d=json.loads(sys.stdin.read()); print(len(d['results']), set(r['junior_id'] for r in d['results'])=={'$JA'})")" "1 True"
POS=$(as $MA "select (e ->> 'position') || '/' || (e ->> 'participants') from jsonb_array_elements(public.academy_my_races() -> 'results') e where e ->> 'tour_id' = 'highlands-tour'")
eq "A ties with the section-1 junior behind B: position 2 of 4 starters (the ranking is per Tour, season and category)" "$POS" "2/4"
eq "B is first of 4" "$(as $MB "select (e ->> 'position') || '/' || (e ->> 'participants') from jsonb_array_elements(public.academy_my_races() -> 'results') e where e ->> 'tour_id' = 'highlands-tour'")" "1/4"
eq "tied juniors share the place (C is 2 as well)" "$(as $MC "select (e ->> 'position') from jsonb_array_elements(public.academy_my_races() -> 'results') e where e ->> 'tour_id' = 'highlands-tour'")" "2"
KEYS=$(as $MA "select string_agg(distinct k, ',' order by k) from jsonb_array_elements(public.academy_my_races() -> 'results') e, jsonb_object_keys(e) k")
eq "result JSON exposes no attributes or hidden values" "$KEYS" "experience_gained,first_name,game_week,junior_id,kind,last_name,ovr_at_race,participants,position,season_id,status,tour_id"
eq "participants = real juniors that started (no filler riders: count equals entries)" "$(q "select count(*) from public.academy_tour_entries where tour_id='highlands-tour' and season_id='season-2'")" "4"
eq "a client reads only its own entries" "$(as $MA "select count(*) from public.academy_tour_entries")" "1"

echo "== 5. upcoming Tours (my main rider registered, still ahead) and the number of juniors that will start"
read MU RU <<< "$(mkteam)"; JU1=$(mkjunior $MU 8); JU2=$(mkjunior $MU 9)
reg $RU northern-crown-tour season-2 "now()" >/dev/null
UP=$(as $MU "select (u ->> 'tour_id') || ':' || (u ->> 'juniors') from jsonb_array_elements(public.academy_my_races() -> 'upcoming') u")
eq "Northern Crown (week 8) is upcoming for 2 juniors" "$UP" "northern-crown-tour:2"

echo "== 6. cancelling the registration cannot erase a start that is already due (delete guard, fail-closed)"
read MD RD <<< "$(mkteam)"; JD=$(mkjunior $MD 8)
RGD=$(reg $RD highlands-tour season-2 "$(before $GW_H)")
eq "nothing processed yet" "$(entries $JD)" "0"
as $MD "delete from public.tour_registrations where id='$RGD'" >/dev/null
eq "the Highlands start was recorded BEFORE the registration was deleted" "$(entries $JD)" "1"
eq "registration is gone" "$(q "select count(*) from public.tour_registrations where id='$RGD'")" "0"
read MCa RCa <<< "$(mkteam)"; JCa=$(mkjunior $MCa 8); reg $RCa highlands-tour season-2 "$(before $GW_H)" >/dev/null
eq "deleting a rider (cascade) is not blocked by the guard" "$(q "delete from public.riders where id='$RCa'; select 'ok'" | tail -1)" "ok"

echo "== 7. statuses prepared but never produced, experience cap, configuration"
eq "experience values from the configuration: finished 2, dnf 1, dns 0" "$(q "select public.academy_experience_for('finished') || ',' || public.academy_experience_for('dnf') || ',' || public.academy_experience_for('dns')")" "2,1,0"
read MX RX <<< "$(mkteam)"; JX=$(mkjunior $MX 8)
q "update public.academy_rider_hidden set attributes = jsonb_set(attributes, '{experience}', '199') where rider_id='$JX'" >/dev/null
reg $RX highlands-tour season-2 "$(before $GW_H)" >/dev/null; as $MX "select public.academy_process_my_training()" >/dev/null
eq "experience is capped at 200" "$(expattr $JX)" "200"
eq "no entry has a status other than finished (nothing produces dnf / dns)" "$(q "select count(*) from public.academy_tour_entries where status <> 'finished'")" "0"
has "the data model accepts dnf and dns (prepared)" "$(q "insert into public.academy_tour_entries (junior_id, season_id, tour_id, game_week, kind, status, experience_gained, ovr_at_race, registered_at) values ('$JX','season-9','x',90,'u19','dnf',1,50,now()), ('$JX','season-9','y',91,'u19','dns',0,50,now()) returning status" | tr '\n' ' ')" "dnf dns"
has "an unknown status is refused" "$(q "insert into public.academy_tour_entries (junior_id, season_id, tour_id, game_week, kind, status, experience_gained, ovr_at_race, registered_at) values ('$JX','s','z',1,'u19','won',0,50,now())")" "violates check"

echo "== 8. concurrency: 6 parallel catch-ups give exactly one start and +2 once"
read MP RP <<< "$(mkteam)"; JP=$(mkjunior $MP 8); reg $RP highlands-tour season-2 "$(before $GW_H)" >/dev/null
for i in 1 2 3 4 5 6; do ( as $MP "select public.academy_process_my_training()" > "$DIR/rp.$i" 2>&1 ) & done; wait
eq "one entry, experience 8 + 2" "$(entries $JP)/$(expattr $JP)" "1/10"
eq "re-running migrations 03 and 04 keeps the real stage-5 step" "$(psqlc t -f "$ROOT/migrations/20261130_03_academy_training.sql" >/dev/null; psqlc t -f "$ROOT/migrations/20261130_04_academy_junior_races.sql" >/dev/null; q "select position('tour_registrations' in pg_get_functiondef('public.academy_after_training_week(uuid,integer,boolean)'::regprocedure)) > 0")" "t"

echo "== 9. rollback of migration 04 leaves the weekly training working; applying it again restores the races"
psqlc t -f "$ROOT/diagnostics/academy/ROLLBACK_academy_junior_races.sql" >/dev/null 2>&1
eq "after the rollback: no races table, no races RPC, hook is the empty stub" "$(q "select (to_regclass('public.academy_tour_entries') is null)::text || ',' || (to_regprocedure('public.academy_my_races()') is null)::text || ',' || (position('tour_registrations' in pg_get_functiondef('public.academy_after_training_week(uuid,integer,boolean)'::regprocedure)) = 0)::text")" "true,true,true"
read MR RR <<< "$(mkteam)"; JR=$(mkjunior $MR 8)
as $MR "select public.academy_process_my_training()" >/dev/null
eq "training still runs after the rollback (weekly log exists)" "$(q "select (count(*) > 0)::text from public.academy_training_log where rider_id='$JR'")" "true"
psqlc t -f "$ROOT/migrations/20261130_04_academy_junior_races.sql" >/dev/null 2>&1
eq "migration 04 can be applied again" "$(q "select (to_regclass('public.academy_tour_entries') is not null)::text")" "true"

echo
echo "PASS: $pass  FAIL: $fail"
[ $fail -eq 0 ]

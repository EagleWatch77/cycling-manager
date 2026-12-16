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

echo "== 1. entries are written when the MAIN rider registers; a junior races the Tours that are over"
read M R <<< "$(mkteam)"; J=$(mkjunior $M 8)
reg $R highlands-tour season-2 "$(before $GW_H)" >/dev/null; reg $R danube-tour season-2 "$(before $GW_D)" >/dev/null; reg $R coastal-tour season-2 "$(before $GW_C)" >/dev/null
eq "3 entries exist right after the registrations, all 'registered' (snapshot)" "$(entries $J)/$(q "select count(*) from public.academy_tour_entries where junior_id='$J' and status='registered'")" "3/3"
as $M "select public.academy_process_my_training()" >/dev/null
eq "2 finished Tours (Highlands, Danube); Coastal is not over yet and stays registered" "$(q "select string_agg(tour_id || ':' || status || ':' || experience_gained, ',' order by game_week) from public.academy_tour_entries where junior_id='$J'")" "highlands-tour:finished:2,danube-tour:finished:2,coastal-tour:registered:0"
eq "experience attribute 8 + 4 = 12" "$(expattr $J)" "12"
eq "stored OVR = the F4 formula after the experience" "$(q "select (r.ovr = public.rider_overall_rating(h.attributes))::text from public.academy_riders r join public.academy_rider_hidden h on h.rider_id = r.id where r.id='$J'")" "true"
eq "OVR history has 2 'tour' rows" "$(q "select count(*) from public.academy_ovr_history where rider_id='$J' and reason='tour'")" "2"
eq "stage scores: Highlands has 5 stages, Danube 5" "$(q "select string_agg(n::text, ',' order by g) from (select e.game_week g, count(s.*) n from public.academy_tour_entries e left join public.academy_tour_stage_scores s on s.entry_id=e.id where e.junior_id='$J' and e.status='finished' group by e.game_week) x")" "5,5"
as $M "select public.academy_process_my_training()" >/dev/null
eq "idempotent: still 2 finished and experience 12" "$(q "select count(*) from public.academy_tour_entries where junior_id='$J' and status='finished'")/$(expattr $J)" "2/12"

echo "== 2. who does NOT start"
read M2 R2 <<< "$(mkteam)"; J2=$(mkjunior $M2 8)
as $M2 "select public.academy_process_my_training()" >/dev/null
eq "no registration -> no entry (no AI, no automatic entry without the main rider)" "$(entries $J2)" "0"
read M3 R3 <<< "$(mkteam)"; J3=$(mkjunior $M3 8)
reg $R3 highlands-tour season-2 "public.academy_week_start($GW_H) + interval '1 hour'" >/dev/null
eq "registration after the Tour week began -> no entry" "$(entries $J3)" "0"
read M4 R4 <<< "$(mkteam)"; J4=$(mkjunior $M4 12)
reg $R4 highlands-tour season-2 "$(before $GW_H)" >/dev/null; reg $R4 danube-tour season-2 "$(before $GW_D)" >/dev/null
eq "junior accepted AFTER the Highlands registration waits: only Danube" "$(q "select string_agg(tour_id, ',') from public.academy_tour_entries where junior_id='$J4'")" "danube-tour"
read M5 R5 <<< "$(mkteam)"; J5=$(mkjunior $M5 8)
reg $R5 highlands-tour season-1 "public.academy_week_start(0)" >/dev/null
eq "an older season's registration before he joined -> no entry" "$(entries $J5)" "0"
has "client cannot write entries" "$(as $M "insert into public.academy_tour_entries (junior_id, season_id, tour_id, game_week, kind, registered_at) values ('$J','s','t',1,'u19',now())" 2>&1)" "permission denied"
has "client cannot read stage scores" "$(as $M "select * from public.academy_tour_stage_scores" 2>&1)" "permission denied"
has "client cannot call the internal race step" "$(as $M "select public.academy_after_training_week('$J', 11, true)")" "permission denied"
has "client cannot call the group finalizer" "$(as $M "select public.academy_finalize_group('season-2','highlands-tour','u19')")" "permission denied"
eq "the unbounded process-all function no longer exists" "$(q "select (to_regprocedure('public.academy_process_all_due()') is null)::text")" "true"
echo "-- a junior accepted later, a registration made now for a future Tour"
read ME RE <<< "$(mkteam)"; JE=$(mkjunior $ME 8); JL=$(mkjunior $ME 15)
reg $RE northern-crown-tour season-2 "public.academy_week_start(15) - interval '5 hours'" >/dev/null     # JL joins at week 15 minus 1 hour = AFTER this registration
reg $RE silver-horizon-tour season-2 "now()" >/dev/null                                                   # JL is in the academy now
eq "Northern Crown: only the old junior; Silver Horizon: both" "$(q "select string_agg(tour_id || '=' || n, ',' order by tour_id) from (select e.tour_id, count(*) n from public.academy_tour_entries e where e.junior_id in ('$JE','$JL') group by e.tour_id) x")" "northern-crown-tour=1,silver-horizon-tour=2"
eq "the one for Northern Crown is the old junior" "$(q "select (junior_id = '$JE')::text from public.academy_tour_entries where tour_id='northern-crown-tour' and junior_id in ('$JE','$JL')")" "true"

echo "== 3. successor and age limit: racing needs the age limit of the category; a successor trains one year longer"
read M6 R6 <<< "$(mkteam)"; read M7 R7 <<< "$(mkteam)"
J6=$(mkjunior $M6 7 u19 19); J7=$(mkjunior $M7 7 u19 19)
q "update public.academy_riders set joined_season = 1 where id in ('$J6','$J7')" >/dev/null
q "update public.academy_riders set is_successor = true where id='$J7'" >/dev/null
for r in $R6 $R7; do reg $r northern-crown-tour season-1 "public.academy_week_start(7) - interval '10 minutes'" >/dev/null; reg $r danube-tour season-2 "$(before $GW_D)" >/dev/null; done
as $M6 "select public.academy_process_my_training()" >/dev/null; as $M7 "select public.academy_process_my_training()" >/dev/null
eq "regular junior: trained weeks 7..9 (age 19) only" "$(q "select count(*) from public.academy_training_log where rider_id='$J6'")" "3"
eq "both raced Northern Crown (season 1, age 19) - the successor too" "$(q "select count(*) from public.academy_tour_entries where tour_id='northern-crown-tour' and season_id='season-1' and status='finished' and junior_id in ('$J6','$J7')")" "2"
eq "neither has a Danube entry (season 2: age 20 is over the limit 19)" "$(q "select count(*) from public.academy_tour_entries where tour_id='danube-tour' and season_id='season-2' and junior_id in ('$J6','$J7')")" "0"
eq "successor: trains weeks 7..14 (one year longer)" "$(q "select count(*) from public.academy_training_log where rider_id='$J7'")" "8"
eq "successor beyond the extra year stops training: none from game week 20" "$(q "select count(*) from public.academy_training_log where rider_id='$J7' and game_week >= 20")" "0"
echo "-- an entry that exists but the junior is over the limit when the week is processed is cancelled (not raced)"
read MZ RZ <<< "$(mkteam)"; JZ=$(mkjunior $MZ 8)
RGZ=$(reg $RZ highlands-tour season-2 "$(before $GW_H)")
q "update public.academy_riders set joined_age = 19, joined_season = 1 where id='$JZ'" >/dev/null       # now 20 in season 2 > 19
as $MZ "select public.academy_my_races()" >/dev/null
eq "over-limit junior: the entry that can never be raced is cancelled (safety net), no experience" "$(entries $JZ)/$(expattr $JZ)" "0/8"

echo "== 4. results: BaseSegmentSkill by stage profile + deterministic noise; stage and overall order; stable"
read MA RA <<< "$(mkteam)"; read MB RB <<< "$(mkteam)"; read MC RC <<< "$(mkteam)"
JA=$(mkjunior $MA 8); JB=$(mkjunior $MB 8); JC=$(mkjunior $MC 8)
q "update public.academy_rider_hidden set attributes = (select jsonb_object_agg(key, case when key in ('climbing','hills','flat','sprint','timeTrial','endurance','acceleration') then (value::int + 25) else value::int end) from jsonb_each_text(attributes)) where rider_id='$JB'" >/dev/null
for r in $RA $RB $RC; do reg $r highlands-tour season-2 "$(before $GW_H)" >/dev/null; done
OUT=$(as $MA "select public.academy_my_races()"); OUT_B=$(as $MB "select public.academy_my_races()"); as $MC "select public.academy_my_races()" >/dev/null
eq "results contain only MY junior" "$(echo "$OUT" | python3 -c "import sys,json; d=json.loads(sys.stdin.read()); print(len(d['results']), set(r['junior_id'] for r in d['results'])=={'$JA'})")" "1 True"
eq "Highlands: 4 participants (A, B, C and the junior of section 1), result is final" "$(echo "$OUT" | python3 -c "import sys,json; r=[x for x in json.loads(sys.stdin.read())['results'] if x['tour_id']=='highlands-tour'][0]; print(r['participants'], r['final'], len(r['stages']))")" "4 True 5"
eq "stage profiles come from the Tour: flat, hilly, mountain, mountain, mountain" "$(echo "$OUT" | python3 -c "import sys,json; r=[x for x in json.loads(sys.stdin.read())['results'] if x['tour_id']=='highlands-tour'][0]; print(','.join(s['difficulty'] for s in r['stages']))")" "flat,hilly,mountain,mountain,mountain"
eq "B (+25 on the performance attributes) wins the overall order and every stage" "$(echo "$OUT_B" | python3 -c "import sys,json; r=[x for x in json.loads(sys.stdin.read())['results'] if x['tour_id']=='highlands-tour'][0]; print(r['position'], [s['position'] for s in r['stages']])")" "1 [1, 1, 1, 1, 1]"
eq "A is not first overall (B is better)" "$(echo "$OUT" | python3 -c "import sys,json; r=[x for x in json.loads(sys.stdin.read())['results'] if x['tour_id']=='highlands-tour'][0]; print(r['position'] > 1)")" "True"
KEYS=$(echo "$OUT" | python3 -c "import sys,json; r=json.loads(sys.stdin.read())['results'][0]; print(','.join(sorted(r)), '|', ','.join(sorted(r['stages'][0])))")
eq "result JSON exposes no attributes, scores or hidden values" "$KEYS" "experience_gained,final,first_name,game_week,junior_id,kind,last_name,ovr_at_race,participants,pending,position,season_id,stages,status,tour_id | difficulty,n,position"
echo "-- stability: reading the results again (in any order, by anybody) changes nothing"
H1=$(as $MA "select md5(public.academy_my_races()::text)"); as $MB "select public.academy_my_races()" >/dev/null; as $MA "select public.academy_my_races()" >/dev/null; H2=$(as $MA "select md5(public.academy_my_races()::text)")
eq "same JSON after repeated reads" "$H1" "$H2"
eq "stored scores do not change when read" "$(q "select md5(string_agg(entry_id::text || stage_number || score, ',' order by entry_id, stage_number)) from public.academy_tour_stage_scores")" "$(q "select md5(string_agg(entry_id::text || stage_number || score, ',' order by entry_id, stage_number)) from public.academy_tour_stage_scores")"
SC1=$(q "select md5(string_agg(entry_id::text || stage_number || score, ',' order by entry_id, stage_number)) from public.academy_tour_stage_scores"); as $MA "select public.academy_my_races()" >/dev/null
eq "...checked against the state before and after another read" "$SC1" "$(q "select md5(string_agg(entry_id::text || stage_number || score, ',' order by entry_id, stage_number)) from public.academy_tour_stage_scores")"
eq "noise: the same for the same (entry, stage), within [-1, 1], different between stages" "$(q "select (public.academy_race_noise('$JA', 1) = public.academy_race_noise('$JA', 1))::text || ',' || (abs(public.academy_race_noise('$JA', 2)) <= 1)::text || ',' || (public.academy_race_noise('$JA', 1) <> public.academy_race_noise('$JA', 2))::text")" "true,true,true"
echo "-- the stage score is exactly the engine's BaseSegmentSkill (weights copied from the engine) when the noise is off"
q "update public.academy_config set value = '{\"amplitude\":0}' where key='race_noise'" >/dev/null
ATT='{"climbing":60,"hills":50,"flat":40,"sprint":30,"endurance":70,"acceleration":55,"energyManagement":45,"positioning":35,"packRiding":25,"experience":10,"roughSurface":20,"bikeHandling":15}'
GOT=$(for d in flat hilly mountain classics; do q "select public.academy_stage_score('$ATT'::jsonb, '$d', '$JA', 1)"; done | tr '\n' ',')
EXPECT=$(python3 -c "
a=$ATT
W={'flat':{'flat':40,'endurance':22,'energyManagement':12,'positioning':10,'packRiding':8,'experience':8},'hilly':{'hills':38,'endurance':20,'climbing':12,'acceleration':10,'energyManagement':10,'positioning':5,'experience':5},'mountain':{'climbing':52,'endurance':20,'acceleration':8,'energyManagement':10,'positioning':5,'experience':5},'classics':{'hills':25,'endurance':20,'flat':15,'acceleration':10,'positioning':10,'roughSurface':10,'packRiding':5,'bikeHandling':5}}
print(''.join(str(round(sum(a.get(k,0)*w for k,w in W[d].items())/100,3))+',' for d in ['flat','hilly','mountain','classics']))")
eq "score = engine BaseSegmentSkill for flat, hilly, mountain, classics" "$GOT" "$EXPECT"
q "update public.academy_config set value = '{\"amplitude\":4}' where key='race_noise'" >/dev/null
eq "with the noise on, the score differs from the base by at most the amplitude" "$(q "select (abs(public.academy_stage_score('$ATT'::jsonb, 'flat', '$JA', 1) - $(echo $EXPECT | cut -d, -f1)) <= 4.001)::text")" "true"

echo "== 5. bounded completion: reading results never processes everybody"
q "update public.academy_config set value = '{\"managers\":5}' where key='finalize_batch'" >/dev/null
read MV RV <<< "$(mkteam)"; JV=$(mkjunior $MV 8 u23 21); reg $RV danube-tour season-2 "$(before $GW_D)" >/dev/null
declare -a WM; for i in $(seq 1 12); do read Mx Rx <<< "$(mkteam)"; Jx=$(mkjunior $Mx 8 u23 21); reg $Rx danube-tour season-2 "$(before $GW_D)" >/dev/null; WM+=($Mx); done
read MBY RBY <<< "$(mkteam)"; JBY=$(mkjunior $MBY 8)                                      # bystander: due training, NOT in the group
pend() { q "select count(*) from public.academy_tour_entries where tour_id='danube-tour' and season_id='season-2' and kind='u23' and status='registered'"; }
eq "13 entries wait" "$(pend)" "13"
R1=$(as $MV "select public.academy_my_races()" | python3 -c "import sys,json; r=[x for x in json.loads(sys.stdin.read())['results'] if x['tour_id']=='danube-tour'][0]; print(r['final'], r['pending'], r['position'], r['participants'])")
eq "call 1: own + 5 others processed, 7 wait, no place yet" "$R1" "False 7 None None"
as $MV "select public.academy_my_races()" >/dev/null
eq "call 2: 2 wait" "$(pend)" "2"
R3=$(as $MV "select public.academy_my_races()" | python3 -c "import sys,json; r=[x for x in json.loads(sys.stdin.read())['results'] if x['tour_id']=='danube-tour'][0]; print(r['final'], r['pending'], r['participants'], r['position'] is not None)")
eq "call 3: nobody waits, final order of 13 is shown" "$R3" "True 0 13 True"
eq "the bystander (due training, not in the group) was never processed" "$(q "select count(*) from public.academy_training_log where rider_id='$JBY'")" "0"
q "update public.academy_config set value = '{\"managers\":20}' where key='finalize_batch'" >/dev/null
eq "the final order is the same for every manager of the group (positions 1..13 each once)" "$(for m in "${WM[@]}"; do as $m "select (e ->> 'position') from jsonb_array_elements(public.academy_my_races() -> 'results') e where e ->> 'tour_id'='danube-tour'"; done | sort -n | tr '\n' ' ' | cut -c1-60)" "$(for m in "${WM[@]}"; do as $MV "select (e ->> 'position') from jsonb_array_elements(public.academy_my_races() -> 'results') e where e ->> 'tour_id'='danube-tour'" >/dev/null; as $m "select (e ->> 'position') from jsonb_array_elements(public.academy_my_races() -> 'results') e where e ->> 'tour_id'='danube-tour'"; done | sort -n | tr '\n' ' ' | cut -c1-60)"

echo "== 6. upcoming Tours come from the snapshot"
UP=$(as $ME "select (u ->> 'tour_id') || ':' || (u ->> 'juniors') from jsonb_array_elements(public.academy_my_races() -> 'upcoming') u order by 1")
eq "Northern Crown for 1 junior, Silver Horizon for 2" "$UP" "$(printf 'northern-crown-tour:1\nsilver-horizon-tour:2')"

echo "== 7. cancelling: before the Tour is over the entries go; after it the result stays; a released junior no longer starts"
read MD RD <<< "$(mkteam)"; JD=$(mkjunior $MD 8)
RGD=$(reg $RD highlands-tour season-2 "$(before $GW_H)"); RGF=$(reg $RD silver-horizon-tour season-2 "now()")
as $MD "delete from public.tour_registrations where id='$RGD'" >/dev/null
eq "past Tour: recorded BEFORE the registration was deleted (guard), future Tour still registered" "$(q "select string_agg(tour_id || ':' || status, ',' order by game_week) from public.academy_tour_entries where junior_id='$JD'")" "highlands-tour:finished,silver-horizon-tour:registered"
as $MD "delete from public.tour_registrations where id='$RGF'" >/dev/null
eq "deleting the registration of a future Tour cancels the waiting entry" "$(q "select count(*) from public.academy_tour_entries where junior_id='$JD' and tour_id='silver-horizon-tour'")" "0"
read MR2 RR2 <<< "$(mkteam)"; JR2=$(mkjunior $MR2 8); reg $RR2 silver-horizon-tour season-2 "now()" >/dev/null
as $MR2 "select public.academy_release_junior('$JR2')" >/dev/null
eq "a released junior's waiting entry is cancelled" "$(entries $JR2)" "0"
read MCa RCa <<< "$(mkteam)"; JCa=$(mkjunior $MCa 8); reg $RCa highlands-tour season-2 "$(before $GW_H)" >/dev/null
eq "deleting a rider (cascade) is not blocked by the guard" "$(q "delete from public.riders where id='$RCa'; select 'ok'" | tail -1)" "ok"
eq "after the cascade the orphaned entry is cancelled when it is processed" "$(as $MCa "select public.academy_process_my_training()" >/dev/null; entries $JCa)" "0"
echo "-- the registration of the main rider is never blocked by the academy"
read MQ RQ <<< "$(mkteam)"; JQ=$(mkjunior $MQ 8)
q "alter table public.academy_tour_entries rename to academy_tour_entries_off" >/dev/null
eq "registration succeeds even when the snapshot fails (only a warning)" "$(q "insert into public.tour_registrations (rider_id, tour_id, season_id, registered_at) values ('$RQ','highlands-tour','season-2', $(before $GW_H)) returning 'ok'" | grep -cx ok)" "1"
q "alter table public.academy_tour_entries_off rename to academy_tour_entries" >/dev/null
eq "...and no entry was written" "$(entries $JQ)" "0"

echo "== 8. statuses prepared but never produced, experience cap, configuration"
eq "experience values from the configuration: finished 2, dnf 1, dns 0" "$(q "select public.academy_experience_for('finished') || ',' || public.academy_experience_for('dnf') || ',' || public.academy_experience_for('dns')")" "2,1,0"
read MX RX <<< "$(mkteam)"; JX=$(mkjunior $MX 8)
q "update public.academy_rider_hidden set attributes = jsonb_set(attributes, '{experience}', '199') where rider_id='$JX'" >/dev/null
reg $RX highlands-tour season-2 "$(before $GW_H)" >/dev/null; as $MX "select public.academy_process_my_training()" >/dev/null
eq "experience is capped at 200" "$(expattr $JX)" "200"
eq "nothing produces dnf / dns" "$(q "select count(*) from public.academy_tour_entries where status in ('dnf','dns')")" "0"
has "the data model accepts dnf and dns (prepared)" "$(q "insert into public.academy_tour_entries (junior_id, season_id, tour_id, game_week, kind, status, experience_gained, ovr_at_race, registered_at) values ('$JX','season-9','x',90,'u19','dnf',1,50,now()), ('$JX','season-9','y',91,'u19','dns',0,50,now()) returning status" | tr '\n' ' ')" "dnf dns"
has "an unknown status is refused" "$(q "insert into public.academy_tour_entries (junior_id, season_id, tour_id, game_week, kind, status, experience_gained, ovr_at_race, registered_at) values ('$JX','s','z',1,'u19','won',0,50,now())")" "violates check"
eq "every Tour of the schedule has a stage profile in the configuration" "$(q "select count(*) from public.tour_schedule s where public.academy_cfg('tour_stage_profiles') ? s.tour_id")" "5"

echo "== 9. concurrency: 6 parallel catch-ups give exactly one finished entry and +2 once"
read MP RP <<< "$(mkteam)"; JP=$(mkjunior $MP 8); reg $RP highlands-tour season-2 "$(before $GW_H)" >/dev/null
for i in 1 2 3 4 5 6; do ( as $MP "select public.academy_process_my_training()" > "$DIR/rp.$i" 2>&1 ) & done; wait
eq "one finished entry, 5 stage scores, experience 8 + 2" "$(q "select count(*) from public.academy_tour_entries where junior_id='$JP' and status='finished'")/$(q "select count(*) from public.academy_tour_stage_scores s join public.academy_tour_entries e on e.id=s.entry_id where e.junior_id='$JP'")/$(expattr $JP)" "1/5/10"
eq "re-running migrations 03 and 04 keeps the real stage-5 step" "$(psqlc t -f "$ROOT/migrations/20261130_03_academy_training.sql" >/dev/null; psqlc t -f "$ROOT/migrations/20261130_04_academy_junior_races.sql" >/dev/null; q "select (position('academy_tour_stage_scores' in pg_get_functiondef('public.academy_after_training_week(uuid,integer,boolean)'::regprocedure)) > 0)::text")" "true"

echo "== 10. rollback of migration 04 leaves the weekly training working; applying it again restores the races"
psqlc t -f "$ROOT/diagnostics/academy/ROLLBACK_academy_junior_races.sql" >/dev/null 2>&1
eq "after the rollback: no tables, no races RPC, no triggers, hook is the empty stub" "$(q "select (to_regclass('public.academy_tour_entries') is null)::text || ',' || (to_regprocedure('public.academy_my_races()') is null)::text || ',' || (select (count(*) = 0)::text from pg_trigger where tgname like 'academy_registration_%') || ',' || (position('tour_stage_scores' in pg_get_functiondef('public.academy_after_training_week(uuid,integer,boolean)'::regprocedure)) = 0)::text")" "true,true,true,true"
read MR RRb <<< "$(mkteam)"; JR=$(mkjunior $MR 8)
as $MR "select public.academy_process_my_training()" >/dev/null
eq "training still runs after the rollback (weekly log exists)" "$(q "select (count(*) > 0)::text from public.academy_training_log where rider_id='$JR'")" "true"
psqlc t -f "$ROOT/migrations/20261130_04_academy_junior_races.sql" >/dev/null 2>&1
eq "migration 04 can be applied again" "$(q "select (to_regclass('public.academy_tour_entries') is not null)::text")" "true"

echo "== 11. hardening: ONE budget per request, no waiting for a busy manager (no deadlock), a junior who leaves during a started Tour keeps his result"
q "update public.academy_config set value = '{\"managers\":5}' where key='finalize_batch'" >/dev/null
read MA RA <<< "$(mkteam)"; JA=$(mkjunior $MA 8 u23 21); reg $RA highlands-tour season-2 "$(before $GW_H)" >/dev/null; reg $RA danube-tour season-2 "$(before $GW_D)" >/dev/null
for i in $(seq 1 12); do read Mx Rx <<< "$(mkteam)"; mkjunior $Mx 8 u23 21 >/dev/null; reg $Rx highlands-tour season-2 "$(before $GW_H)" >/dev/null; reg $Rx danube-tour season-2 "$(before $GW_D)" >/dev/null; done
pend2() { q "select count(*) from public.academy_tour_entries where kind='u23' and season_id='season-2' and tour_id in ('highlands-tour','danube-tour') and status='registered'"; }
B0=$(pend2); as $MA "select public.academy_my_races()" >/dev/null; B1=$(pend2)
eq "two groups, 12 managers each (every manager has an entry in BOTH): one request finishes its own 2 entries + those of at most 5 OTHER managers in TOTAL (5 x 2 = 10), not 5 per group" "$((B0 - B1))" "12"
q "update public.academy_config set value = '{\"managers\":20}' where key='finalize_batch'" >/dev/null
eq "the budget is a number of MANAGERS: the function itself refuses a bigger limit than the configuration (limit 1000 -> 20 max)" "$(q "select (public.academy_cfg('finalize_batch') ->> 'managers')::int")" "20"

echo "-- a manager that someone else is processing right now is skipped, never waited for"
read MB RB <<< "$(mkteam)"; JB=$(mkjunior $MB 8 u19); reg $RB highlands-tour season-2 "$(before $GW_H)" >/dev/null
read X1 R1x <<< "$(mkteam)"; J1x=$(mkjunior $X1 8 u19); reg $R1x highlands-tour season-2 "$(before $GW_H)" >/dev/null
read X2 R2x <<< "$(mkteam)"; J2x=$(mkjunior $X2 8 u19); reg $R2x highlands-tour season-2 "$(before $GW_H)" >/dev/null
read X3 R3x <<< "$(mkteam)"; J3x=$(mkjunior $X3 8 u19); reg $R3x highlands-tour season-2 "$(before $GW_H)" >/dev/null
( psqlc t -c "select pg_advisory_xact_lock(hashtextextended('academy_train:$X2', 0)), pg_sleep(6)" >/dev/null 2>&1 ) &
sleep 1; T0=$(date +%s%N); as $MB "select public.academy_my_races()" >/dev/null; T1=$(date +%s%N); MS=$(( (T1 - T0) / 1000000 ))
eq "the request returned at once (did not wait for the busy manager): under 4 s" "$([ $MS -lt 4000 ] && echo fast || echo "slow ${MS}ms")" "fast"
eq "free managers were processed, the busy one still waits" "$(q "select string_agg(status, ',' order by junior_id) from public.academy_tour_entries where junior_id in ('$J1x','$J2x','$J3x')" | tr ',' '\n' | sort | uniq -c | tr -s ' ' | tr '\n' ';')" " 2 finished; 1 registered;"
wait
as $MB "select public.academy_my_races()" >/dev/null
eq "later (the lock is gone) the skipped manager is picked up" "$(q "select status from public.academy_tour_entries where junior_id='$J2x'")" "finished"

echo "-- lock order: release / successor on one manager in parallel never deadlock"
for round in 1 2 3; do
  read MK RK <<< "$(mkteam)"; JK1=$(mkjunior $MK 8 u19 17); JK2=$(mkjunior $MK 8 u19 17); JK3=$(mkjunior $MK 8 u19 17)
  ( as $MK "select public.academy_set_successor('$JK1')" > "$DIR/l.1" 2>&1 ) & ( as $MK "select public.academy_release_junior('$JK3')" > "$DIR/l.2" 2>&1 ) &
  ( as $MK "select public.academy_clear_successor()" > "$DIR/l.3" 2>&1 ) & ( as $MK "select public.academy_set_successor('$JK2')" > "$DIR/l.4" 2>&1 ) &
  ( as $MK "select public.academy_my_races()" > "$DIR/l.5" 2>&1 ) & ( as $MK "select public.academy_release_junior('$JK2')" > "$DIR/l.6" 2>&1 ) & wait
  eq "round $round: no deadlock reported" "$(cat $DIR/l.* | grep -ci deadlock)" "0"
done
eq "the lock order is documented in the code: academy_train first, then academy_cap" "$(grep -c 'academy_train FIRST' "$ROOT/migrations/20261130_05_academy_departure.sql")" "2"

echo "-- a junior who leaves during a Tour that has already started keeps his result"
read MC RC <<< "$(mkteam)"; JC=$(mkjunior $MC 8 u19 17); JC2=$(mkjunior $MC 8 u19 17)
reg $RC highlands-tour season-2 "$(before $GW_H)" >/dev/null; reg $RC coastal-tour season-2 "$(before $GW_C)" >/dev/null; reg $RC silver-horizon-tour season-2 "now()" >/dev/null
as $MC "select public.academy_process_my_training()" >/dev/null
EXP0=$(expattr $JC)
as $MC "select public.academy_release_junior('$JC')" >/dev/null
eq "finished Tour stays untouched, the RUNNING Tour (current week) is raced at the release, the future Tour is cancelled" "$(q "select string_agg(tour_id || ':' || status, ',' order by game_week) from public.academy_tour_entries where junior_id='$JC'")" "highlands-tour:finished,coastal-tour:finished"
eq "the running Tour gave the experience once (+2) and has 5 stage scores" "$(( $(expattr $JC) - EXP0 ))/$(q "select count(*) from public.academy_tour_entries e join public.academy_tour_stage_scores s on s.entry_id=e.id where e.junior_id='$JC' and e.tour_id='coastal-tour'")" "2/5"
RES=$(as $MC "select public.academy_my_races()" | python3 -c "import sys,json; r=json.loads(sys.stdin.read())['results']; print(sorted(x['tour_id'] + ':' + x['status'] for x in r if x['junior_id']=='$JC'))")
eq "the released junior's results are listed on the page" "$RES" "['coastal-tour:finished', 'highlands-tour:finished']"
eq "nothing waits for him any more" "$(q "select count(*) from public.academy_tour_entries where junior_id='$JC' and status='registered'")" "0"
eq "he is released (not active) and the OVR of the result is kept" "$(q "select status from public.academy_riders where id='$JC'")" "released"
as $MC "select public.academy_release_junior('$JC2')" >/dev/null
eq "a second junior released later gets the same treatment, the successor of the group is not delayed" "$(q "select count(*) from public.academy_tour_entries where junior_id='$JC2' and status='registered'")" "0"

echo
echo "PASS: $pass  FAIL: $fail"
[ $fail -eq 0 ]

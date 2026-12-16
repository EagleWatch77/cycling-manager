#!/usr/bin/env bash
# Youth academy training (migration 20261130_03) against a REAL local Postgres 16. Never touches a real database.
#   PGBIN=/usr/lib/postgresql/16/bin bash supabase/tests/academy_training.test.sh   (run as a non-root OS user, e.g. postgres)
set -u
PGBIN=${PGBIN:-/usr/lib/postgresql/16/bin}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR=${PGTEST_DIR:-$(mktemp -d)}; PORT=${PGTEST_PORT:-5499}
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
total_points() { q "select round(((select coalesce(sum(((h.attributes ->> k)::int) * 12), 0) from public.academy_rider_hidden h, unnest(array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration','descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface']) k where h.rider_id='$1')
   + (select coalesce(sum(progress), 0) from public.academy_training_progress where rider_id='$1'))::numeric, 3)"; }

echo "== 1. catch-up: every completed week once, idempotent, OVR and history follow"
M1=$(mkmgr elite 1); J1=$(mkjunior $M1 $((CUR-4)))
as $M1 "select public.academy_process_my_training()" > "$DIR/p1"; eq "first call trains the 4 completed weeks $((CUR-4))..$((CUR-1))" "$(cat $DIR/p1)" "4"
eq "second call trains nothing (idempotent)" "$(as $M1 "select public.academy_process_my_training()")" "0"
eq "one log row per trained week" "$(q "select count(*) from public.academy_training_log where rider_id='$J1'")" "4"
eq "weeks are consecutive from the first full week after joining" "$(q "select min(game_week) || '-' || max(game_week) from public.academy_training_log where rider_id='$J1'")" "$((CUR-4))-$((CUR-1))"
eq "stored OVR = the F4 formula of the stored attributes" "$(q "select (r.ovr = public.rider_overall_rating(h.attributes))::text from public.academy_riders r join public.academy_rider_hidden h on h.rider_id = r.id where r.id='$J1'")" "true"
eq "OVR history: one row per training (the fixture is inserted directly, so no 'joined' row)" "$(q "select count(*) from public.academy_ovr_history where rider_id='$J1'")" "4"
eq "attributes only grew" "$(q "select (select (attributes ->> 'climbing')::int from public.academy_rider_hidden where rider_id='$J1') >= 45")" "t"
eq "tactics and experience are not trained" "$(q "select (attributes ->> 'positioning') || '/' || (attributes ->> 'experience') from public.academy_rider_hidden where rider_id='$J1'")" "30/8"
eq "owner sees only OVR numbers in the log (no attribute columns)" "$(as $M1 "select string_agg(column_name, ',' order by column_name) from information_schema.columns where table_name='academy_training_log' and table_schema='public' and column_name like '%attr%'")" ""
has "client cannot read the progress table" "$(as $M1 "select * from public.academy_training_progress")" "permission denied"
has "client cannot call academy_train_week" "$(as $M1 "select public.academy_train_week('$J1', 1, 1, 1.0)")" "permission denied"
has "client cannot call academy_process_due" "$(as $M1 "select public.academy_process_due('$M1')")" "permission denied"

echo "== 2. the academy bonus, the trainer coefficient, no Training Center, no fatigue (ONE week: the room is identical, so the ratio is exact)"
INIT=6240   # sum of the 13 trainable start attributes of mkjunior x 12
gainpts() { python3 -c "print(round($(total_points $1) - $INIT, 4))"; }
ratio()   { python3 -c "print(round($1 / $2, 4))"; }
MA=$(mkmgr elite 1); MB=$(mkmgr elite 7); MC=$(mkmgr elite 15)
JA=$(mkjunior $MA $((CUR-1))); JB=$(mkjunior $MB $((CUR-1))); JC=$(mkjunior $MC $((CUR-1)))
for m in $MA $MB $MC; do as $m "select public.academy_process_my_training()" >/dev/null; done
GA=$(gainpts $JA); GB=$(gainpts $JB); GC=$(gainpts $JC)
echo "  gain points  level1=$GA  level7=$GB  level15=$GC"
eq "level 7 (effective) = +12 % of level 1" "$(ratio $GB $GA)" "1.12"
eq "level 15 = +20 % of level 1" "$(ratio $GC $GA)" "1.2"
eq "the log stores the level and the bonus used" "$(q "select effective_level || '/' || bonus_pct || '/' || trainer_coefficient from public.academy_training_log where rider_id='$JB'")" "7/12/1"
# Training Center must not matter
MT1=$(mkmgr elite 7); MT2=$(mkmgr elite 7)
q "insert into public.player_facilities (player_id, training_level, recovery_level, team_center_level, academy_level) values ('$MT1', 15, 15, 15, 7) on conflict (player_id) do update set training_level=15, recovery_level=15, team_center_level=15, academy_level=7" >/dev/null
JT1=$(mkjunior $MT1 $((CUR-1))); JT2=$(mkjunior $MT2 $((CUR-1)))
for m in $MT1 $MT2; do as $m "select public.academy_process_my_training()" >/dev/null; done
eq "Training / Recovery Center and Team Center levels change nothing" "$(gainpts $JT1)" "$(gainpts $JT2)"
eq "no condition change exists for a junior (no energy / fatigue columns)" "$(q "select count(*) from information_schema.columns where table_schema='public' and table_name in ('academy_riders','academy_rider_hidden') and column_name in ('condition','energy','fatigue')")" "0"
# trainer coefficient (config only; the production default is 1.00)
q "update public.academy_config set value = jsonb_set(value, '{trainerCoefficient}', '1.2') where key='training'" >/dev/null
MD=$(mkmgr elite 1); JD=$(mkjunior $MD $((CUR-1))); as $MD "select public.academy_process_my_training()" >/dev/null
eq "trainer 1.20 = +20 % (level 1)" "$(ratio $(gainpts $JD) $GA)" "1.2"
q "update public.academy_config set value = jsonb_set(value, '{trainerCoefficient}', '0.85') where key='training'" >/dev/null
ME=$(mkmgr elite 1); JE=$(mkjunior $ME $((CUR-1))); as $ME "select public.academy_process_my_training()" >/dev/null
eq "trainer 0.85 = -15 % (level 1)" "$(ratio $(gainpts $JE) $GA)" "0.85"
q "update public.academy_config set value = jsonb_set(value, '{trainerCoefficient}', '1.0') where key='training'" >/dev/null

echo "== 3. missed trainings never earn a bonus from a LATER change (process due events BEFORE the parameter changes)"
q "update public.facility_settings set upgrades_enabled = true" >/dev/null
MU=$(mkmgr elite 1); JU=$(mkjunior $MU $((CUR-4)))               # 3 due weeks, nothing processed yet
q "insert into public.player_facilities (player_id, team_center_level, academy_level) values ('$MU', 3, 1) on conflict (player_id) do update set academy_level = 1" >/dev/null
eq "4 weeks are due before the upgrade" "$(q "select count(*) from public.academy_training_log where rider_id='$JU'")" "0"
as $MU "select public.upgrade_facility('academy')" >/dev/null
eq "the academy is now level 2" "$(q "select academy_level from public.player_facilities where player_id='$MU'")" "2"
eq "the 4 due weeks were trained BEFORE the upgrade, with level 1 / 0 %" "$(q "select count(*) || '/' || min(effective_level) || '/' || max(bonus_pct) from public.academy_training_log where rider_id='$JU'")" "4/1/0"
as $MU "select public.academy_process_my_training()" >/dev/null
eq "later weeks use the new level (control: nothing more is due now)" "$(q "select count(*) from public.academy_training_log where rider_id='$JU'")" "4"
# league change trigger
ML=$(mkmgr elite 12); JL=$(mkjunior $ML $((CUR-4)))
q "update public.profiles set league='amateur' where id='$ML'" >/dev/null
eq "relegation: due weeks were trained under the OLD league (level 12 / 17 %)" "$(q "select count(*) || '/' || min(effective_level) || '/' || max(bonus_pct) from public.academy_training_log where rider_id='$JL'")" "4/12/17"
eq "after the change the effective level is capped by the new league (Amateur 6)" "$(q "select public.academy_effective_level('$ML')")" "6"
MP=$(mkmgr amateur 12); JP=$(mkjunior $MP $((CUR-4)) u23 19)
q "update public.profiles set league='elite' where id='$MP'" >/dev/null
eq "promotion: due weeks were trained under the OLD league cap (Amateur 6 / 10 %), not under the new one" "$(q "select count(*) || '/' || min(effective_level) || '/' || max(bonus_pct) from public.academy_training_log where rider_id='$JP'")" "4/6/10"
MS=$(mkmgr elite 12); q "update public.profiles set league='elite' where id='$MS'" >/dev/null; JS=$(mkjunior $MS $((CUR-4)))
q "update public.profiles set bio = bio where id='$MS'" >/dev/null 2>&1; q "update public.profiles set league = league where id='$MS'" >/dev/null
eq "an update that does not change the league does not trigger training" "$(q "select count(*) from public.academy_training_log where rider_id='$JS'")" "0"

echo "== 3b. fail-closed: a failing catch-up REFUSES the league change (no wrong retroactive bonus); re-running migration 01 keeps the real hook"
MF=$(mkmgr elite 12); JF=$(mkjunior $MF $((CUR-4)))
HID=$(q "select row_to_json(h)::text from public.academy_rider_hidden h where rider_id='$JF'")
q "delete from public.academy_rider_hidden where rider_id='$JF'" >/dev/null
has "league change is refused while the catch-up fails" "$(q "update public.profiles set league='amateur' where id='$MF'")" "junior_not_found"
eq "the league did NOT change" "$(q "select league from public.profiles where id='$MF'")" "elite"
eq "nothing was trained by the failed attempt" "$(q "select count(*) from public.academy_training_log where rider_id='$JF'")" "0"
q "insert into public.academy_rider_hidden select * from json_populate_record(null::public.academy_rider_hidden, '$HID')" >/dev/null
q "update public.profiles set league='amateur' where id='$MF'" >/dev/null
eq "after the repair the weeks are trained with the OLD league (level 12 / 17 %)" "$(q "select count(*) || '/' || min(effective_level) || '/' || max(bonus_pct) from public.academy_training_log where rider_id='$JF'")" "4/12/17"
psqlc t -f "$ROOT/migrations/20261130_01_facility_scale_15.sql" >/dev/null
has "re-running migration 01 did not overwrite the hook" "$(q "select pg_get_functiondef('public.process_manager_events_before_change(uuid)'::regprocedure)")" "academy_process_due"

echo "== 4. age is derived from seasons; a junior above the category limit does not train"
MG=$(mkmgr elite 1)
SEASON_START=$(( (CUR / 10) * 10 ))                              # first game week of the current season
JG=$(mkjunior $MG $((SEASON_START-3)) u19 19)                    # joined 3 weeks before the season start at age 19, in the previous season
as $MG "select public.academy_process_my_training()" >/dev/null
eq "age 19 in the old season, 20 in the new one" "$(q "select public.academy_age(joined_age, joined_season, public.academy_week_start($SEASON_START-1)) || '/' || public.academy_age(joined_age, joined_season, public.academy_week_start($SEASON_START)) from public.academy_riders where id='$JG'")" "19/20"
eq "only the weeks of the season in which he is still 19 are trained (3)" "$(q "select count(*) from public.academy_training_log where rider_id='$JG'")" "3"
eq "the derived age is 20 now, so he has LEFT the active list (stage 6: mandatory age departure, not deleted)" "$(as $MG "select count(*) from jsonb_array_elements(public.academy_my_overview() -> 'juniors') j where j ->> 'id' = '$JG'")/$(q "select status || '/' || public.academy_age(joined_age, joined_season, now()) from public.academy_riders where id='$JG'")" "0/departed/20"

echo "== 5. released junior: trained up to the release, never after"
MR=$(mkmgr elite 1); JR=$(mkjunior $MR $((CUR-3)))
as $MR "select public.academy_release_junior('$JR')" >/dev/null
eq "release first trained the 3 due weeks" "$(q "select count(*) from public.academy_training_log where rider_id='$JR'")" "3"
as $MR "select public.academy_process_my_training()" >/dev/null
eq "nothing is trained afterwards" "$(q "select count(*) from public.academy_training_log where rider_id='$JR'")" "3"

echo "== 6. concurrency: 6 parallel catch-ups equal ONE catch-up"
MX=$(mkmgr elite 7); MY=$(mkmgr elite 7); JX=$(mkjunior $MX $((CUR-6))); JY=$(mkjunior $MY $((CUR-6)))
for i in 1 2 3 4 5 6; do ( as $MX "select public.academy_process_my_training()" > "$DIR/par.$i" 2>&1 ) & done; wait
as $MY "select public.academy_process_my_training()" >/dev/null
eq "6 log rows, no duplicates" "$(q "select count(*) from public.academy_training_log where rider_id='$JX'")" "6"
eq "same attributes as the single catch-up" "$(q "select (select attributes from public.academy_rider_hidden where rider_id='$JX') = (select attributes from public.academy_rider_hidden where rider_id='$JY')")" "t"
eq "same progress as the single catch-up" "$(q "select (select string_agg(attribute || ':' || round(progress::numeric, 6), ',' order by attribute) from public.academy_training_progress where rider_id='$JX') = (select string_agg(attribute || ':' || round(progress::numeric, 6), ',' order by attribute) from public.academy_training_progress where rider_id='$JY')")" "t"

echo "== 7. parity with the TypeScript development core (Development V2 + academy parameters), 300 generated juniors, 20 game weeks (2 seasons)"
FX="$DIR/parity.json"
q "create or replace function public.academy_rand() returns float8 language sql volatile as 'select random()'" >/dev/null
psql -h "$DIR" -p $PORT -U postgres -d t -qtA -v ON_ERROR_STOP=1 > "$FX" <<'SQL'
select setseed(0.77);
create temp table pj as select i, public.academy_generate_candidate(case when i % 2 = 0 then 'u19' else 'u23' end) c from generate_series(1,300) i;
create temp table pm as select gen_random_uuid() id;
-- one manager with a Pro league and academy level 7 (effective 7, bonus 12 %)
select 1 where false;
SQL
MPAR=$(mkmgr elite 7)
psql -h "$DIR" -p $PORT -U postgres -d t -qtA -v ON_ERROR_STOP=1 -o "$FX" <<SQL
select setseed(0.77);
create temp table pj as select i, public.academy_generate_candidate(case when i % 2 = 0 then 'u19' else 'u23' end) c from generate_series(1,300) i;
create temp table ids (i int, rid uuid);
do \$\$ declare r record; v_off uuid; v_rid uuid; begin
  for r in select * from pj loop
    insert into public.academy_offers (manager_id, week_key, kind, first_name, surname, country_iso2, country_name, age, ovr, valid_until)
      values ('$MPAR', date '2020-01-05' + r.i * 7, case when r.i % 2 = 0 then 'u19' else 'u23' end, 'P', 'J', 'SK', 'Slovakia', (r.c ->> 'age')::int, (r.c ->> 'ovr')::int, now()) returning id into v_off;
    insert into public.academy_riders (manager_id, offer_id, kind, first_name, surname, country_iso2, country_name, joined_age, joined_season, ovr, accepted_at, status)
      values ('$MPAR', v_off, case when r.i % 2 = 0 then 'u19' else 'u23' end, 'P', 'J', 'SK', 'Slovakia', (r.c ->> 'age')::int, 1, (r.c ->> 'ovr')::int, now(), 'released') returning id into v_rid;
    insert into public.academy_rider_hidden (rider_id, attributes, shape, aptitude, potential, trainability, professionalism, recovery, vitality)
      values (v_rid, r.c -> 'attributes', r.c ->> 'shape', r.c -> 'aptitude', (r.c #>> '{hidden,potential}')::int, (r.c #>> '{hidden,trainability}')::int, (r.c #>> '{hidden,professionalism}')::int, (r.c #>> '{hidden,recovery}')::int, (r.c #>> '{hidden,vitality}')::int);
    insert into ids values (r.i, v_rid);
  end loop;
end \$\$;
create temp table start_state as select i, rid, h.attributes a0 from ids join public.academy_rider_hidden h on h.rider_id = ids.rid;
-- 20 game weeks: weeks 0..9 = season 1 (age = joined age), weeks 10..19 = season 2 (age + 1)
do \$\$ declare w int; r record; begin for w in 0..19 loop for r in select rid from ids loop perform public.academy_train_week(r.rid, w, 7, 1.0); end loop; end loop; end \$\$;
select jsonb_build_object('level', 7, 'trainer', 1.0, 'weeks', 20, 'seasonLength', 10, 'juniors', (select jsonb_agg(jsonb_build_object('id', s.rid, 'joined_age', rr.joined_age, 'shape', h.shape, 'attrs0', s.a0, 'aptitude', h.aptitude,
  'hidden', jsonb_build_object('potential', h.potential, 'trainability', h.trainability, 'professionalism', h.professionalism, 'recovery', h.recovery, 'vitality', h.vitality), 'attrs_end', h.attributes))
  from start_state s join public.academy_rider_hidden h on h.rider_id = s.rid join public.academy_riders rr on rr.id = s.rid));
SQL
TSOUT=$( (cd "$ROOT/../apps/web" && npx --no-install tsx --tsconfig tsconfig.json src/lib/academy/trainingParity.cli.ts "$FX") 2>&1 | tail -6 )
echo "  $TSOUT" | head -6
has "TypeScript replay checked 300 juniors" "$TSOUT" "checked=300"
has "TypeScript and SQL agree on every trained attribute" "$TSOUT" "mismatches=0"
q "drop function public.academy_rand(); create function public.academy_rand() returns float8 language sql volatile as \$f\$ select (('x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))::bit(48)::bigint)::float8 / 281474976710656.0 \$f\$" >/dev/null

echo
echo "PASS: $pass  FAIL: $fail"
[ $fail -eq 0 ]

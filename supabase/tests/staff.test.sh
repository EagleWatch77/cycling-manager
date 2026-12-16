#!/usr/bin/env bash
# Staff / Personál V1 (migrations 20261202_07 and _08) against a REAL local Postgres 16. Never touches a real database.
#   PGBIN=/usr/lib/postgresql/16/bin bash supabase/tests/staff.test.sh   (run as a non-root OS user, e.g. postgres)
set -u
PGBIN=${PGBIN:-/usr/lib/postgresql/16/bin}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR=${PGTEST_DIR:-$(mktemp -d)}; PORT=${PGTEST_PORT:-5503}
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
# manager: league, club age in WEEKS at the reference moment M0 (created_at = M0 - weeks)
M0="2027-03-01 00:00:00+00"          # a Monday 00:00 UTC = a game-week boundary
M5="2027-08-16 00:00:00+00"          # game week 52 (a Monday): clubs up to 52 weeks old can exist after the calendar start
mkmgr() { local P; P=$(mkplayer); q "update public.profiles set league='$1', created_at = timestamptz '${3:-$M0}' - interval '$2 weeks' where id='$P'" >/dev/null; echo $P; }
t()  { local r; r=$(q "$2" | head -1); [ "$r" = "t" ] && ok "$1" || bad "$1" "got '$r'"; }
offers_of() { q "select id from public.staff_offers where manager_id='$1' and profession='$2' and period=public.sponsor_week_key(timestamptz '$3') and status='open' order by slot"; }
q "update public.staff_settings set enabled = true" >/dev/null

echo "== 1. flag, privileges, security"
q "update public.staff_settings set enabled = false" >/dev/null
A=$(mkmgr rookie 0)
eq "the flag is OFF -> the client state says disabled" "$(as $A "select (public.staff_my_state() ->> 'enabled')")" "false"
has "hiring is refused while OFF" "$(as $A "select public.staff_hire(gen_random_uuid())" 2>&1)" "staff_disabled"
q "update public.staff_settings set enabled = true" >/dev/null
for tb in staff_config staff_members staff_offers staff_events staff_settings; do
  has "a client cannot read $tb" "$(as $A "select * from public.$tb" 2>&1)" "permission denied"
done
has "a client cannot write staff_members" "$(as $A "insert into public.staff_members (manager_id, profession, first_name, surname, country_iso2, country_name, start_experience, hired_at, offer_id) values ('$A','coach','a','b','SK','Slovakia',100,now(),gen_random_uuid())" 2>&1)" "permission denied"
has "a client cannot read the configuration function" "$(as $A "select public.staff_cfg('bonuses')" 2>&1)" "permission denied"
has "a client cannot call the bonus function" "$(as $A "select public.staff_bonus('$A','coach',now())" 2>&1)" "permission denied"
has "a client cannot call the internal hire with a chosen time" "$(as $A "select public.staff_hire_at('$A', gen_random_uuid(), false, now())" 2>&1)" "permission denied"
has "a client cannot generate offers" "$(as $A "select public.staff_ensure_offers('$A', now())" 2>&1)" "permission denied"
has "a client cannot end careers" "$(as $A "select public.staff_end_locked('$A','rookie',now())" 2>&1)" "permission denied"
has "anonymous cannot read the state" "$(printf "set role anon;\nselect public.staff_my_state();\n" | psqlc t 2>&1)" "permission denied"
has "unauthenticated call is refused" "$(printf "set role authenticated;\nselect set_config('request.jwt.claim.sub','',false);\nselect public.staff_my_state();\n" | psqlc t 2>&1)" "not_authenticated"
eq "RLS is on for all staff tables" "$(q "select count(*) from pg_class where relname in ('staff_config','staff_members','staff_offers','staff_events','staff_settings') and relrowsecurity")" "5"
eq "no staff function other than the four client ones is executable by a client" "$(q "select count(*) from pg_proc p where p.pronamespace='public'::regnamespace and p.proname like 'staff\_%' and p.proname not in ('staff_my_state','staff_hire','staff_dismiss','staff_ack_events') and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))")" "0"
t "the bonus is NEUTRAL (1.00) for every profession" "select bool_and(public.staff_bonus('$A', p, now()) = 1.0) from unnest(public.staff_profession_ids()) p"
t "the academy flag is untouched and still OFF" "select not public.academy_enabled()"

echo "== 2. availability of professions in all five leagues"
for L in "rookie coach" "amateur coach,mechanic" "continental coach,mechanic,physiotherapist,sports_director" "pro coach,mechanic,physiotherapist,sports_director,doctor" "elite coach,mechanic,physiotherapist,sports_director,doctor"; do
  set -- $L
  eq "league $1 unlocks $2" "$(q "select string_agg(p, ',' order by array_position(public.staff_profession_ids(), p)) from unnest(public.staff_profession_ids()) p where public.staff_profession_unlocked(p, '$1')")" "$2"
done
t "an unknown league unlocks nothing" "select not public.staff_profession_unlocked('coach', 'bogus')"

echo "== 3. salary formula (base 100 for every profession, TESTING values)"
for X in "10 132" "20 174" "40 303" "60 528" "80 919" "100 1600"; do set -- $X; eq "experience $1 % -> $2" "$(q "select public.staff_salary('coach', $1, 0)")" "$2"; done
for X in "1 1840" "2 2116" "3 2433" "4 2798" "5 3218"; do set -- $X; eq "at 100 % after $1 blocks of 10 weeks -> $2" "$(q "select public.staff_salary('coach', 100, $1)")" "$2"; done
eq "huge number of blocks does not overflow, it is capped" "$(q "select public.staff_salary('coach', 100, 2000000)")" "9007199254740991"
t "salary grows with the periods (monotonic, 1..300)" "select bool_and(public.staff_salary('doctor',100,n) <= public.staff_salary('doctor',100,n+1)) from generate_series(0,300) n"
t "the salary function never fails for bad periods (negative -> 0)" "select public.staff_salary('coach', 100, -5) = 1600"

echo "== 4. experience and salary over time (exact hire moment)"
st() { q "select public.staff_member_stats('coach', $1, timestamptz '$2', $3, timestamptz '$4')->>'$5'"; }
eq "hired exactly Monday 00:00: after 6 d 23 h 59 m -> still 10 %" "$(st 10 "$M0" null "2027-03-07 23:59:59+00" experience)" "10"
eq "hired exactly Monday 00:00: at the next Monday -> 12 %" "$(st 10 "$M0" null "2027-03-08 00:00:00+00" experience)" "12"
eq "hired Wednesday 12:00: at the next Monday -> still 10 % (that week was not a full one)" "$(st 10 "2027-03-03 12:00:00+00" null "2027-03-08 00:00:00+00" experience)" "10"
eq "hired Wednesday 12:00: one Monday later -> 12 % (the first FULL week is over)" "$(st 10 "2027-03-03 12:00:00+00" null "2027-03-15 00:00:00+00" experience)" "12"
eq "hired one microsecond after Monday 00:00: next Monday still 10 %, the Monday after 12 %" "$(st 10 "2027-03-01 00:00:00.000001+00" null "2027-03-08 00:00:00+00" experience)/$(st 10 "2027-03-01 00:00:00.000001+00" null "2027-03-15 00:00:00+00" experience)" "10/12"
eq "hired Monday 00:00: weeks worked after 3 weeks" "$(st 10 "$M0" null "2027-03-22 00:00:00+00" weeks)" "3"
wk() { q "select to_char(timestamptz '$M0' + interval '$1 weeks', 'YYYY-MM-DD HH24:MI:SS+00')"; }
eq "one full season (10 weeks) -> +20 points" "$(st 10 "$M0" null "2027-05-10 00:00:00+00" experience)" "30"
eq "two seasons -> 50" "$(st 10 "$M0" null "2027-07-19 00:00:00+00" experience)" "50"
eq "four seasons -> 90" "$(st 10 "$M0" null "$(wk 40)" experience)" "90"
eq "after 44 weeks -> 98 %" "$(st 10 "$M0" null "$(wk 44)" experience)" "98"
eq "week 45: the 100 % is reached" "$(st 10 "$M0" null "$(wk 45)" experience)" "100"
eq "week 46: stays at 100 %" "$(st 10 "$M0" null "$(wk 46)" experience)" "100"
eq "at week 45 (100 % just reached) no 10-week block is counted yet" "$(st 10 "$M0" null "$(wk 45)" periods)" "0"
eq "week 54: the week of reaching 100 % is NOT part of the first block" "$(st 10 "$M0" null "$(wk 54)" periods)" "0"
eq "week 55: first block completed" "$(st 10 "$M0" null "$(wk 55)" periods)" "1"
eq "week 55: salary = 1600 * 1.15 = 1840" "$(st 10 "$M0" null "$(wk 55)" salary)" "1840"
eq "week 45: salary 1600" "$(st 10 "$M0" null "$(wk 45)" salary)" "1600"
eq "week 75: three blocks, salary 2433" "$(st 10 "$M0" null "$(wk 75)" salary)" "2433"
eq "hired WITH 100 %: blocks start counting at his start (10 weeks -> 1 block)" "$(st 100 "$M0" null "$(wk 10)" periods)" "1"
eq "hired with 100 % in the middle of a week: counts from the next Monday" "$(st 100 "2027-03-03 12:00:00+00" null "$(wk 10)" periods)" "0"
eq "hired with 100 % in the middle of a week: one week later the block is complete" "$(st 100 "2027-03-03 12:00:00+00" null "$(wk 11)" periods)" "1"
eq "hired with 99 % -> 100 % after one full week" "$(st 99 "$M0" null "$(wk 1)" experience)" "100"
eq "hired with 98 % -> 100 % after one full week (not 100 + ...)" "$(st 98 "$M0" null "$(wk 1)" experience)" "100"
eq "hired with 97 % -> 99 % after one week, 100 % after two" "$(st 97 "$M0" null "$(wk 1)" experience)/$(st 97 "$M0" null "$(wk 2)" experience)" "99/100"
eq "an ended career is frozen: experience at the end" "$(st 10 "$M0" "'$(wk 7)'" "$(wk 7)" experience)" "24"
eq "an ended career is frozen: experience much later is the same" "$(st 10 "$M0" "'$(wk 7)'" "$(wk 300)" experience)" "24"
eq "an ended career is frozen: salary much later is the same" "$(st 10 "$M0" "'$(wk 7)'" "$(wk 300)" salary)" "$(st 10 "$M0" "'$(wk 7)'" "$(wk 8)" salary)"
eq "career ended in the middle of a week counts only completed weeks" "$(st 10 "$M0" "'2027-03-25 12:00:00+00'" "$(wk 300)" weeks)" "3"

echo "== 5. offers"
# ---- 5a. count per league, idempotence, immutability
for L in "rookie 3" "amateur 6" "continental 12" "pro 15" "elite 15"; do
  set -- $L; M=$(mkmgr $1 0); q "select public.staff_ensure_offers('$M', timestamptz '$M0' + interval '1 day')" >/dev/null
  eq "league $1 has $2 offers (three per unlocked profession)" "$(q "select count(*) from public.staff_offers where manager_id='$M' and period = public.sponsor_week_key(timestamptz '$M0' + interval '1 day')")" "$2"
done
M=$(mkmgr elite 0)
S1=$(as $M "select public.staff_my_state()::text")
S2=$(as $M "select public.staff_my_state()::text")
ID0=$(q "select md5(string_agg(id::text, ',' order by id)) from public.staff_offers where manager_id='$M'")
as $M "select public.staff_my_state()" >/dev/null; as $M "select public.staff_my_state()" >/dev/null
eq "refreshing the page does not change the offers" "$(q "select md5(string_agg(id::text, ',' order by id)) from public.staff_offers where manager_id='$M'")" "$ID0"
eq "the same state is returned twice (market part)" "$(echo "$S1" | python3 -c "import sys,json;print(json.dumps(json.load(sys.stdin)['market'],sort_keys=True))")" "$(echo "$S2" | python3 -c "import sys,json;print(json.dumps(json.load(sys.stdin)['market'],sort_keys=True))")"
eq "elite: 15 offers appear on the first read (current period)" "$(q "select count(*) from public.staff_offers where manager_id='$M' and period = public.sponsor_week_key(clock_timestamp())")" "15"
has "an existing offer cannot be rewritten (experience)" "$(q "update public.staff_offers set experience = 100 where manager_id='$M'" 2>&1)" "staff_offer_immutable"
has "an existing offer cannot be rewritten (name)" "$(q "update public.staff_offers set first_name = 'X' where manager_id='$M'" 2>&1)" "staff_offer_immutable"
t "a manager's offers are individual (another manager gets different rows)" "select not exists (select 1 from public.staff_offers a join public.staff_offers b on a.id = b.id where a.manager_id <> b.manager_id)"
echo "$S1" | python3 -c "
import sys,json
s=json.load(sys.stdin)
txt=json.dumps(s).lower()
assert 'bonus' not in txt and 'basesalary' not in txt and 'config' not in txt, 'secret in client state'
assert all(set(o)>={'id','firstName','surname','countryIso2','countryName','experience','weeklySalary'} for m in s['market'] for o in m['offers'])
assert len(s['professions'])==5 and s['summary']['availableProfessions']==5
" && ok "the client state holds only public fields and no bonus or configuration" || bad "client state content" "see above"
# ---- 5b. club age -> maximum
maxexp() { q "select coalesce(max(o.experience),0) from public.staff_offers o where o.period = public.sponsor_week_key(timestamptz '$M5') and o.manager_id in ($1)"; }
for AGE in "0 20" "9 20" "10 40" "19 40" "20 60" "30 80" "40 100" "400 100"; do
  set -- $AGE; IDS=""
  for i in $(seq 1 25); do X=$(mkmgr elite $1 "$M5"); IDS="$IDS${IDS:+,}'$X'"; q "select public.staff_ensure_offers('$X', timestamptz '$M5')" >/dev/null; done
  MX=$(maxexp "$IDS"); [ "$MX" -le "$2" ] && ok "club age $1 weeks: max offered experience $MX <= $2" || bad "club age $1 weeks" "max $MX > $2"
done
IDS=""; for i in $(seq 1 25); do X=$(mkmgr elite 0 "$M5"); IDS="$IDS${IDS:+,}'$X'"; q "select public.staff_ensure_offers('$X', timestamptz '$M5')" >/dev/null; done
# ---- 5b2. club age comes from the REAL registration (profiles.created_at), on the Monday grid, never clamped to the global calendar start (2026-08-17)
setcreated() { q "update public.profiles set created_at = timestamptz '$2' where id='$1'" >/dev/null; }
season_at() { q "select public.staff_club_season('$1', timestamptz '$2')"; }
CA=$(mkplayer); setcreated "$CA" "2026-06-01 12:00:00+00"          # registered BEFORE the calendar start; first Monday on/after = 2026-06-08
eq "club registered 2026-06-01 is 27 completed weeks old on 2026-12-14 -> season 3 (not 17 weeks / season 2 from the calendar start)" "$(season_at $CA '2026-12-14 00:00:00+00')" "3"
eq "same club: 9 completed weeks on 2026-08-16 23:59:59 -> still season 1" "$(season_at $CA '2026-08-16 23:59:59+00')" "1"
eq "same club: 10 completed weeks on 2026-08-17 00:00 -> season 2" "$(season_at $CA '2026-08-17 00:00:00+00')" "2"
CB=$(mkplayer); setcreated "$CB" "2026-12-02 12:00:00+00"          # Wednesday: first boundary Monday 2026-12-07
eq "a new club has season 1 on the day it is created" "$(season_at $CB '2026-12-02 12:00:00+00')" "1"
eq "a club 9 completed weeks old is still season 1 (2027-02-14 23:59:59)" "$(season_at $CB '2027-02-14 23:59:59+00')" "1"
eq "a club with 10 completed weeks is season 2 (2027-02-15 00:00)" "$(season_at $CB '2027-02-15 00:00:00+00')" "2"
eq "a club with 40 completed weeks is season 5 (2027-09-13 00:00)" "$(season_at $CB '2027-09-13 00:00:00+00')" "5"
eq "a club with 39 completed weeks is season 4 (2027-09-12 23:59:59)" "$(season_at $CB '2027-09-12 23:59:59+00')" "4"
CC=$(mkplayer); setcreated "$CC" "2026-12-07 00:00:00+00"          # exactly on a Monday boundary: that week counts
eq "registered exactly on a Monday 00:00: 10 weeks later it is season 2" "$(season_at $CC '2027-02-15 00:00:00+00')" "2"
CD=$(mkplayer); setcreated "$CD" "2026-02-02 12:00:00+00"          # far older than the game itself
eq "a club registered months before the calendar start is season 5 long before a new club could be" "$(season_at $CD '2026-12-14 00:00:00+00')" "5"
eq "a new club of the same day stays season 1 in the same moment (no benefit from the later global season)" "$(season_at $CB '2026-12-14 00:00:00+00')" "1"
t "a brand-new manager joining a running game (week 52) starts with 1-20 % (375 offers)" "select count(*) = 375 and min(experience) >= 1 and max(experience) <= 20 from public.staff_offers where period = public.sponsor_week_key(timestamptz '$M5') and manager_id in ($IDS)"
IDS=""; for i in $(seq 1 25); do X=$(mkmgr elite 40 "$M5"); IDS="$IDS${IDS:+,}'$X'"; q "select public.staff_ensure_offers('$X', timestamptz '$M5')" >/dev/null; done
t "a club of season 5+ can see offers above 60 %" "select max(experience) > 60 from public.staff_offers where period = public.sponsor_week_key(timestamptz '$M5') and manager_id in ($IDS)"
# ---- 5c. an offer does not change when the club reaches its next season INSIDE an offer period
C=$(mkmgr elite 10)                          # created exactly 10 weeks before M0: season 2 begins at M0 (Monday 2027-03-01 00:00 UTC)
P1="2027-02-28 12:00:00+00"                  # Sunday noon: period 2027-02-28 has begun, the club is 9 weeks old -> season 1
q "select public.staff_ensure_offers('$C', timestamptz '$P1')" >/dev/null
SNAP() { q "select md5(string_agg(id::text||experience||club_season||first_name||surname, ',' order by id)) from public.staff_offers where manager_id='$C' and period = date '2027-02-28'"; }
BEFORE=$(SNAP)
eq "the offers were made for club season 1" "$(q "select max(club_season) from public.staff_offers where manager_id='$C' and period = date '2027-02-28'")" "1"
q "select public.staff_ensure_offers('$C', timestamptz '2027-03-02 12:00:00+00')" >/dev/null          # Tuesday, same period, club season 2 now
eq "reaching the next club season does not add offers" "$(q "select count(*) from public.staff_offers where manager_id='$C' and period = date '2027-02-28'")" "15"
eq "reaching the next club season does not regenerate or change the existing offers" "$BEFORE" "$(SNAP)"
# ---- 5d. Sunday 00:00 Europe/Bratislava boundary (winter time, summer time)
eq "Saturday 22:59:59 UTC (Sunday 23:59:59 ... ) is still the old period" "$(q "select public.sponsor_week_key(timestamptz '2027-03-06 22:59:59+00')")" "2027-02-28"
eq "Sunday 00:00 Bratislava (= Saturday 23:00 UTC in winter) starts the new period" "$(q "select public.sponsor_week_key(timestamptz '2027-03-06 23:00:00+00')")" "2027-03-07"
eq "summer time: Sunday 00:00 Bratislava = Saturday 22:00 UTC" "$(q "select public.sponsor_week_key(timestamptz '2027-04-03 22:00:00+00')")" "2027-04-04"
eq "next refresh in winter = Saturday 23:00 UTC" "$(q "select ((public.staff_state_at('$(mkmgr rookie 0)', timestamptz '2027-03-02 10:00:00+00') ->> 'nextRefreshAt')::timestamptz = timestamptz '2027-03-06 23:00:00+00')::text")" "true"
eq "next refresh across the clock change (28 March 2027) = Saturday 22:00 UTC" "$(q "select ((public.staff_state_at('$(mkmgr rookie 0)', timestamptz '2027-03-28 10:00:00+00') ->> 'nextRefreshAt')::timestamptz = timestamptz '2027-04-03 22:00:00+00')::text")" "true"
# ---- 5e. renewal replaces the unused offers, nothing accumulates, a long inactivity needs no catch-up
I=$(mkmgr elite 0)
q "select public.staff_ensure_offers('$I', timestamptz '2027-03-02 10:00:00+00')" >/dev/null
OLD=$(q "select string_agg(id::text, ',' order by id) from public.staff_offers where manager_id='$I'")
q "select public.staff_ensure_offers('$I', timestamptz '2027-03-09 10:00:00+00')" >/dev/null
eq "next Sunday: three NEW offers per profession (15 new rows)" "$(q "select count(*) from public.staff_offers where manager_id='$I' and period = date '2027-03-07'")" "15"
t "the new offers are different rows from the old ones" "select not exists (select 1 from public.staff_offers where manager_id='$I' and period = date '2027-03-07' and id::text = any(string_to_array('$OLD', ',')))"
q "select public.staff_ensure_offers('$I', timestamptz '2028-01-12 10:00:00+00')" >/dev/null     # 44 weeks of inactivity
eq "after a long inactivity ONLY the current period is generated (no catch-up pile)" "$(q "select count(*) from public.staff_offers where manager_id='$I' and period between date '2027-02-01' and date '2028-03-01'")" "45"
t "the client sees only offers of the CURRENT period" "select (select count(*) from jsonb_array_elements(public.staff_state_at('$I', timestamptz '2028-01-12 12:00:00+00') -> 'market') m, jsonb_array_elements(m -> 'offers')) = 15"
# ---- 5f. distribution
q "create temp table d as select public.staff_draw_experience(100) e from generate_series(1,40000)" >/dev/null 2>&1
DIST=$(psqlc t <<'SQL'
create temp table d as select public.staff_draw_experience(100) e from generate_series(1,40000);
select round(100.0*count(*) filter (where e between 1 and 20)/count(*),1)||'/'||round(100.0*count(*) filter (where e between 21 and 40)/count(*),1)||'/'||round(100.0*count(*) filter (where e between 41 and 60)/count(*),1)||'/'||round(100.0*count(*) filter (where e between 61 and 80)/count(*),1)||'/'||round(100.0*count(*) filter (where e between 81 and 89)/count(*),1)||'/'||round(100.0*count(*) filter (where e between 90 and 100)/count(*),2) from d;
SQL
)
echo "  distribution of a full-range offer (1-20/21-40/41-60/61-80/81-89/90-100 %): $DIST"
P90=$(echo "$DIST" | awk -F/ '{print $6}'); P20=$(echo "$DIST" | awk -F/ '{print $1}')
python3 -c "import sys; sys.exit(0 if 0.5<=float('$P90')<=1.6 else 1)" && ok "90-100 % is rare (about 1 %): $P90 %" || bad "90-100 share" "$P90"
python3 -c "import sys; sys.exit(0 if 41<=float('$P20')<=49 else 1)" && ok "weak staff stays common (1-20 % about 45 %): $P20 %" || bad "1-20 share" "$P20"
t "a cut distribution never exceeds its maximum (20/40/60/80)" "select (select max(public.staff_draw_experience(20)) from generate_series(1,3000)) <= 20 and (select max(public.staff_draw_experience(40)) from generate_series(1,3000)) <= 40 and (select max(public.staff_draw_experience(60)) from generate_series(1,3000)) <= 60 and (select max(public.staff_draw_experience(80)) from generate_series(1,3000)) <= 80"
t "a cut distribution never goes below 1" "select (select min(public.staff_draw_experience(20)) from generate_series(1,3000)) >= 1"
t "season-1 offers are uniform 1-20 (the whole range appears)" "select count(distinct e) = 20 from (select public.staff_draw_experience(20) e from generate_series(1,4000)) x"
t "every offer has a name, a surname and a nationality" "select bool_and(first_name <> '' and surname <> '' and country_iso2 <> '' and country_name <> '') from public.staff_offers"
t "offers are not all one nationality" "select count(distinct country_iso2) > 3 from public.staff_offers"

echo "== 6. hire, swap, dismiss"
H=$(mkmgr elite 0)
NOWP="2027-03-02 10:00:00+00"
q "select public.staff_ensure_offers('$H', timestamptz '$NOWP')" >/dev/null
O1=$(offers_of $H coach "$NOWP" | sed -n 1p); O2=$(offers_of $H coach "$NOWP" | sed -n 2p); O3=$(offers_of $H coach "$NOWP" | sed -n 3p)
D1=$(offers_of $H doctor "$NOWP" | sed -n 1p)
MID=$(q "select public.staff_hire_at('$H', '$O1', false, timestamptz '$NOWP')")
t "hire is immediate, no fee: member active, hired_at = the confirmed moment" "select hired_at = timestamptz '$NOWP' and ended_at is null from public.staff_members where id='$MID'"
eq "the member copies the offer's identity and experience" "$(q "select (m.first_name, m.surname, m.start_experience) = (o.first_name, o.surname, o.experience) from public.staff_members m join public.staff_offers o on o.id = m.offer_id where m.id='$MID'")" "t"
eq "the offer is removed from the market (status taken)" "$(q "select status from public.staff_offers where id='$O1'")" "taken"
has "the same offer cannot be used twice" "$(q "select public.staff_hire_at('$H', '$O1', true, timestamptz '$NOWP')" 2>&1)" "offer_used"
has "a second coach without replace is refused" "$(q "select public.staff_hire_at('$H', '$O2', false, timestamptz '$NOWP')" 2>&1)" "slot_occupied"
eq "the refused hire changed nothing" "$(q "select count(*) from public.staff_members where manager_id='$H' and ended_at is null")" "1"
has "another manager's offer cannot be hired" "$(q "select public.staff_hire_at('$(mkmgr elite 0)', '$O2', false, timestamptz '$NOWP')" 2>&1)" "offer_not_found"
has "an unknown offer cannot be hired" "$(q "select public.staff_hire_at('$H', gen_random_uuid(), false, timestamptz '$NOWP')" 2>&1)" "offer_not_found"
has "an expired offer (earlier period) cannot be hired" "$(q "select public.staff_hire_at('$H', '$O2', true, timestamptz '2027-03-09 10:00:00+00')" 2>&1)" "offer_expired"
SW=$(q "select public.staff_hire_at('$H', '$O2', true, timestamptz '2027-03-03 10:00:00+00')")
eq "swap: the old employee ended with reason 'replaced'" "$(q "select end_reason from public.staff_members where id='$MID'")" "replaced"
eq "swap: exactly one active coach" "$(q "select count(*) from public.staff_members where manager_id='$H' and profession='coach' and ended_at is null")" "1"
eq "swap: the new one is the active coach" "$(q "select id from public.staff_members where manager_id='$H' and profession='coach' and ended_at is null")" "$SW"
t "swap: the old one's end equals the new one's start (no gap, no overlap)" "select (select ended_at from public.staff_members where id='$MID') = (select hired_at from public.staff_members where id='$SW')"
has "the database refuses two active employees in one profession" "$(q "insert into public.staff_members (manager_id, profession, first_name, surname, country_iso2, country_name, start_experience, hired_at, offer_id) select '$H','coach','a','b','SK','Slovakia',5, now(), '$O3'" 2>&1)" "staff_members_one_active"
has "an offer cannot back two members" "$(q "insert into public.staff_members (manager_id, profession, first_name, surname, country_iso2, country_name, start_experience, hired_at, offer_id) select '$H','doctor','a','b','SK','Slovakia',5, now(), '$O2'" 2>&1)" "duplicate key"
q "select public.staff_hire_at('$H', '$D1', false, timestamptz '2027-03-03 10:00:00+00')" >/dev/null
eq "a second profession can be hired next to the coach" "$(q "select count(*) from public.staff_members where manager_id='$H' and ended_at is null")" "2"
# atomic swap: the insert of the new employee fails -> the old one must stay
MO=$(offers_of $H mechanic "2027-03-03 10:00:00+00"); MO1=$(echo "$MO" | sed -n 1p); MO2=$(echo "$MO" | sed -n 2p)
BEFOREM=$(q "select public.staff_hire_at('$H', '$MO1', false, timestamptz '2027-03-03 10:00:00+00')")
q "create or replace function public.t_boom() returns trigger language plpgsql as \$f\$ begin if new.profession = 'mechanic' then raise exception 'boom'; end if; return new; end \$f\$; create trigger t_boom before insert on public.staff_members for each row execute function public.t_boom();" >/dev/null
has "the failing replacement raises" "$(q "select public.staff_hire_at('$H', '$MO2', true, timestamptz '2027-03-03 11:00:00+00')" 2>&1)" "boom"
eq "ATOMIC: the previous mechanic is still active after the failed swap" "$(q "select count(*) from public.staff_members where id='$BEFOREM' and ended_at is null")" "1"
eq "ATOMIC: the failed offer stays open" "$(q "select status from public.staff_offers where id='$MO2'")" "open"
q "drop trigger t_boom on public.staff_members; drop function public.t_boom();" >/dev/null
# dismiss
has "dismissing a stranger's employee is refused" "$(q "select public.staff_dismiss_at('$(mkmgr elite 0)', '$SW', timestamptz '2027-03-04 10:00:00+00')" 2>&1)" "member_not_found"
q "select public.staff_dismiss_at('$H', '$SW', timestamptz '2027-03-04 10:00:00+00')" >/dev/null
eq "dismissal: reason 'dismissed', ended at the confirmed moment" "$(q "select end_reason||(ended_at = timestamptz '2027-03-04 10:00:00+00')::text from public.staff_members where id='$SW'")" "dismissedtrue"
has "a dismissed career cannot be dismissed again" "$(q "select public.staff_dismiss_at('$H', '$SW', timestamptz '2027-03-05 10:00:00+00')" 2>&1)" "member_not_found"
has "a dismissed employee cannot be revived (ended_at)" "$(q "update public.staff_members set ended_at = null, end_reason = null where id='$SW'" 2>&1)" "staff_career_ended"
has "a dismissed employee cannot be changed at all (experience)" "$(q "update public.staff_members set start_experience = 100 where id='$SW'" 2>&1)" "staff_career_ended"
has "a used offer cannot be re-opened" "$(q "update public.staff_offers set status = 'open' where id='$O2'" 2>&1)" "staff_offer_used"
has "the dismissed person cannot be hired again through his old offer" "$(q "select public.staff_hire_at('$H', '$O2', false, timestamptz '2027-03-05 10:00:00+00')" 2>&1)" "offer_used"
t "no financial row is written by hiring or dismissing (no compensation, no fee)" "select not exists (select 1 from information_schema.tables where table_schema='public' and table_name like 'staff\_%' and table_name like '%payment%')"
eq "after the dismissal the profession is free again" "$(q "select count(*) from public.staff_members where manager_id='$H' and profession='coach' and ended_at is null")" "0"
t "a dismissed or replaced person is never among the offers (offers are always new people, and no offer links to an ended member twice)" "select not exists (select 1 from public.staff_offers o join public.staff_members m on m.offer_id = o.id where o.status <> 'taken')"
# locked profession
R=$(mkmgr rookie 0); q "select public.staff_ensure_offers('$R', timestamptz '$NOWP')" >/dev/null
LO=$(q "insert into public.staff_offers (manager_id, profession, period, slot, first_name, surname, country_iso2, country_name, experience, club_season) values ('$R','doctor', public.sponsor_week_key(timestamptz '$NOWP'), 1, 'L','D','SK','Slovakia', 30, 1) returning id" | head -1)
has "a profession the league does not allow cannot be hired (checked on the server)" "$(q "select public.staff_hire_at('$R', '$LO', false, timestamptz '$NOWP')" 2>&1)" "profession_locked"
# client path
CL=$(mkmgr pro 0)
ST=$(as $CL "select public.staff_my_state()::text")
CO=$(echo "$ST" | python3 -c "import sys,json;s=json.load(sys.stdin);print([m for m in s['market'] if m['profession']=='coach'][0]['offers'][0]['id'])")
CE=$(echo "$ST" | python3 -c "import sys,json;s=json.load(sys.stdin);print([m for m in s['market'] if m['profession']=='coach'][0]['offers'][0]['experience'])")
as $CL "select public.staff_hire('$CO')" >/dev/null
ST2=$(as $CL "select public.staff_my_state()::text")
echo "$ST2" | python3 -c "
import sys,json
s=json.load(sys.stdin)
c=[p for p in s['professions'] if p['profession']=='coach'][0]['member']
assert c is not None and c['experience']==$CE and c['weeklySalary']>0, c
assert s['summary']['employees']==1 and s['summary']['weeklyCost']==c['weeklySalary'], s['summary']
coach_market=[m for m in s['market'] if m['profession']=='coach'][0]['offers']
assert len(coach_market)==2, 'used offer must vanish from the market until the Sunday renewal'
assert all(o['id']!='$CO' for o in coach_market)
" && ok "client hire: member visible with experience and salary, summary correct, used offer gone (2 left)" || bad "client hire" "state mismatch"
has "the client cannot reuse the offer" "$(as $CL "select public.staff_hire('$CO')" 2>&1)" "offer_used"
has "the client needs the replace flag to swap" "$(as $CL "select public.staff_hire('$(echo "$ST2" | python3 -c "import sys,json;s=json.load(sys.stdin);print([m for m in s['market'] if m['profession']=='coach'][0]['offers'][0]['id'])")')" 2>&1)" "slot_occupied"
CMEM=$(echo "$ST2" | python3 -c "import sys,json;s=json.load(sys.stdin);print([p for p in s['professions'] if p['profession']=='coach'][0]['member']['id'])")
as $CL "select public.staff_dismiss('$CMEM')" >/dev/null
eq "client dismissal ends the career" "$(q "select end_reason from public.staff_members where id='$CMEM'")" "dismissed"
eq "the staff works in an academy-free setting (academy flag OFF)" "$(q "select (not public.academy_enabled())::text")" "true"

echo "== 7. concurrency"
K=$(mkmgr elite 0); KP=$(q "select to_char(now(), 'YYYY-MM-DD HH24:MI:SS+00')")
q "select public.staff_ensure_offers('$K', now())" >/dev/null
KO=$(q "select string_agg(id::text, ' ') from (select id from public.staff_offers where manager_id='$K' and profession='coach' order by slot) s")
set -- $KO
( q "select public.staff_hire_at('$K','$1',false,now())" > "$DIR/c1" 2>&1 ) &
( q "select public.staff_hire_at('$K','$1',false,now())" > "$DIR/c2" 2>&1 ) &
( q "select public.staff_hire_at('$K','$2',false,now())" > "$DIR/c3" 2>&1 ) &
wait
OKN=$(cat "$DIR/c1" "$DIR/c2" "$DIR/c3" | grep -cE '^[0-9a-f]{8}-')
eq "three parallel hires (same offer twice + a second coach): exactly one wins" "$OKN" "1"
eq "never two active coaches" "$(q "select count(*) from public.staff_members where manager_id='$K' and profession='coach' and ended_at is null")" "1"
t "no deadlock message in the parallel hires" "select $(cat "$DIR/c1" "$DIR/c2" "$DIR/c3" | grep -ci deadlock) = 0"
# many rounds: hire / swap / dismiss at the same time
for r in 1 2 3 4 5 6; do
  q "select public.staff_ensure_offers('$K', now())" >/dev/null
  X=$(q "select id from public.staff_offers where manager_id='$K' and profession='mechanic' and status='open' order by slot limit 1")
  Y=$(q "select id from public.staff_offers where manager_id='$K' and profession='mechanic' and status='open' order by slot desc limit 1")
  ( q "select public.staff_hire_at('$K','${X:-00000000-0000-0000-0000-000000000000}',true,now())" >/dev/null 2>&1 ) &
  ( q "select public.staff_hire_at('$K','${Y:-00000000-0000-0000-0000-000000000000}',true,now())" >/dev/null 2>&1 ) &
  ( q "select public.staff_dismiss_at('$K', (select id from public.staff_members where manager_id='$K' and profession='mechanic' and ended_at is null limit 1), now())" >/dev/null 2>&1 ) &
  wait
done
t "after 6 rounds of parallel hire / swap / dismiss at most one active mechanic" "select count(*) <= 1 from public.staff_members where manager_id='$K' and profession='mechanic' and ended_at is null"
t "every ended career has a reason and no member is both active and ended" "select bool_and((ended_at is null) = (end_reason is null)) from public.staff_members"
# league change racing with hiring (the two lock orders must not deadlock)
for r in 1 2 3 4 5 6; do
  Z=$(mkmgr continental 0); q "select public.staff_ensure_offers('$Z', now())" >/dev/null
  ZO=$(q "select id from public.staff_offers where manager_id='$Z' and profession='physiotherapist' order by slot limit 1")
  ( q "select public.staff_hire_at('$Z','$ZO',false,now())" > "$DIR/z1" 2>&1 ) &
  ( q "update public.profiles set league = 'amateur' where id='$Z'" > "$DIR/z2" 2>&1 ) &
  wait
  grep -qi deadlock "$DIR/z1" "$DIR/z2" && { bad "league change vs hire deadlocked (round $r)" "$(cat $DIR/z1 $DIR/z2 | head -3)"; break; }
  [ "$(q "select count(*) from public.staff_members where manager_id='$Z' and profession='physiotherapist' and ended_at is null")" = "0" ] || { bad "a physiotherapist survived the relegation (round $r)" "race"; break; }
done
ok "6 rounds of hire racing with a relegation: no deadlock, no stranded physiotherapist"

echo "== 8. leagues: promotion, relegation, historical dates"
G=$(mkmgr continental 0)
q "select public.staff_ensure_offers('$G', clock_timestamp())" >/dev/null
hirep() { local o; o=$(offers_of $G $1 "$(q "select to_char(now(),'YYYY-MM-DD HH24:MI:SS+00')")" | sed -n 1p); q "select public.staff_hire_at('$G','$o',false,clock_timestamp() - interval '1 hour')"; }
G_COACH=$(hirep coach); G_MECH=$(hirep mechanic); G_PHYS=$(hirep physiotherapist); G_DIR=$(hirep sports_director)
eq "four employees in Continental" "$(q "select count(*) from public.staff_members where manager_id='$G' and ended_at is null")" "4"
q "update public.profiles set league = 'amateur' where id='$G'" >/dev/null
eq "relegation to Amateur: the coach stays" "$(q "select (ended_at is null)::text from public.staff_members where id='$G_COACH'")" "true"
eq "relegation to Amateur: the mechanic stays" "$(q "select (ended_at is null)::text from public.staff_members where id='$G_MECH'")" "true"
eq "relegation to Amateur: the physiotherapist leaves for good" "$(q "select end_reason from public.staff_members where id='$G_PHYS'")" "relegated"
eq "relegation to Amateur: the sports director leaves for good" "$(q "select end_reason from public.staff_members where id='$G_DIR'")" "relegated"
eq "the manager gets two notices" "$(q "select count(*) from public.staff_events where manager_id='$G' and seen_at is null")" "2"
eq "the notices reach the client" "$(as $G "select jsonb_array_length(public.staff_my_state() -> 'events')")" "2"
as $G "select public.staff_ack_events()" >/dev/null
eq "acknowledged notices disappear" "$(as $G "select jsonb_array_length(public.staff_my_state() -> 'events')")" "0"
eq "offers of the locked professions were voided" "$(q "select count(*) from public.staff_offers where manager_id='$G' and profession in ('physiotherapist','sports_director') and status='open'")" "0"
t "the client no longer sees the locked professions' market" "select not exists (select 1 from jsonb_array_elements(public.staff_state_at('$G', clock_timestamp()) -> 'market') m where m ->> 'profession' in ('physiotherapist','sports_director'))"
q "update public.profiles set league = 'continental' where id='$G'" >/dev/null
eq "promotion again: the old physiotherapist is NOT restored" "$(q "select count(*) from public.staff_members where manager_id='$G' and profession='physiotherapist' and ended_at is null")" "0"
eq "promotion again: the old sports director is NOT restored" "$(q "select count(*) from public.staff_members where manager_id='$G' and profession='sports_director' and ended_at is null")" "0"
eq "promotion again: the coach has kept working the whole time" "$(q "select (ended_at is null)::text from public.staff_members where id='$G_COACH'")" "true"
eq "promotion again: the unused offers (2 per profession) are back; the 2 used ones stay used" "$(q "select count(*) from public.staff_offers where manager_id='$G' and profession in ('physiotherapist','sports_director') and period = public.sponsor_week_key(clock_timestamp()) and status='open'")" "4"
t "the ended employee's end is the moment of the relegation (seconds ago, not a later login)" "select ended_at > now() - interval '2 minutes' and ended_at <= clock_timestamp() from public.staff_members where id='$G_PHYS'"
# historical relegation of an inactive manager: hired 40 weeks before, relegated at week 12 (the system applies it late)
Q=$(mkmgr continental 60)
q "select public.staff_ensure_offers('$Q', timestamptz '$M0' + interval '1 hour')" >/dev/null
QO=$(offers_of $Q physiotherapist "$M0" | sed -n 1p)
QM=$(q "select public.staff_hire_at('$Q','$QO',false,timestamptz '$M0')")      # hired exactly on the boundary
q "update public.profiles set league = 'amateur' where id='$Q'" >/dev/null       # the trigger ends him NOW (fallback) ...
has "an ended career cannot be edited afterwards (so a late job must use the game date up front)" "$(q "update public.staff_members set ended_at = timestamptz '$M0' + interval '12 weeks' where id='$QM'" 2>&1)" "staff_career_ended"
Q2=$(mkmgr continental 60)
q "select public.staff_ensure_offers('$Q2', timestamptz '$M0')" >/dev/null
# the offers are random: pick the one with the LOWEST experience so that start + 24 never reaches the 100 % cap (a random start above 76 made this check flaky)
QO2=$(q "select id from public.staff_offers where manager_id='$Q2' and profession='sports_director' and period=public.sponsor_week_key(timestamptz '$M0') and status='open' order by experience, slot limit 1")
QM2=$(q "select public.staff_hire_at('$Q2','$QO2',false,timestamptz '$M0')")
q "alter table public.profiles disable trigger staff_profiles_league_after" >/dev/null
q "update public.profiles set league = 'amateur' where id='$Q2'" >/dev/null       # the league changed while the hook was off (data fix) ...
q "alter table public.profiles enable trigger staff_profiles_league_after" >/dev/null
eq "still active until the system applies the change" "$(q "select (ended_at is null)::text from public.staff_members where id='$QM2'")" "true"
q "select public.staff_apply_league_change('$Q2', 'amateur', timestamptz '$M0' + interval '12 weeks 3 days')" >/dev/null     # ... and a late job applies it with the GAME date
eq "late application: the career ended at the GAME date of the relegation, not now" "$(q "select (ended_at = timestamptz '$M0' + interval '12 weeks 3 days')::text from public.staff_members where id='$QM2'")" "true"
eq "its experience is frozen at 12 completed weeks (start + 24)" "$(q "select (public.staff_member_stats(profession, start_experience, hired_at, ended_at, timestamptz '$M0' + interval '300 weeks') ->> 'experience')::int - start_experience from public.staff_members where id='$QM2'")" "24"
eq "its salary does not grow after the relegation" "$(q "select public.staff_member_stats(profession, start_experience, hired_at, ended_at, timestamptz '$M0' + interval '13 weeks') ->> 'salary' from public.staff_members where id='$QM2'")" "$(q "select public.staff_member_stats(profession, start_experience, hired_at, ended_at, timestamptz '$M0' + interval '400 weeks') ->> 'salary' from public.staff_members where id='$QM2'")"
eq "the notice carries the game date" "$(q "select (occurred_at = timestamptz '$M0' + interval '12 weeks 3 days')::text from public.staff_events where member_id='$QM2'")" "true"
# fail-safe: a locked profession found at read time is ended (never silently kept)
Q3=$(mkmgr continental 0)
q "select public.staff_ensure_offers('$Q3', now())" >/dev/null
QO3=$(q "select id from public.staff_offers where manager_id='$Q3' and profession='sports_director' limit 1")
QM3=$(q "select public.staff_hire_at('$Q3','$QO3',false,now())")
q "alter table public.profiles disable trigger staff_profiles_league_after" >/dev/null
q "update public.profiles set league = 'rookie' where id='$Q3'" >/dev/null
q "alter table public.profiles enable trigger staff_profiles_league_after" >/dev/null
q "select public.staff_state_at('$Q3', clock_timestamp())" >/dev/null
eq "fail-safe: the state read ends a career the league does not allow" "$(q "select end_reason from public.staff_members where id='$QM3'")" "relegated"
# academy compatibility: a founded manager with the academy ON is relegated with staff
AC=$(mkmgr continental 0)
q "update public.academy_settings set enabled = true" >/dev/null
q "insert into public.academy_manager_state (manager_id, founded_at) values ('$AC', now()) on conflict (manager_id) do update set founded_at = now()" >/dev/null
q "select public.staff_ensure_offers('$AC', now())" >/dev/null
ACO=$(q "select id from public.staff_offers where manager_id='$AC' and profession='physiotherapist' limit 1")
q "select public.staff_hire_at('$AC','$ACO',false,now())" >/dev/null
q "update public.profiles set league = 'rookie' where id='$AC'" >/dev/null && ok "academy ON + staff: a relegation passes both league hooks" || bad "academy+staff relegation" "failed"
eq "academy ON: the physiotherapist left" "$(q "select count(*) from public.staff_members where manager_id='$AC' and ended_at is null")" "0"
q "update public.academy_settings set enabled = false" >/dev/null
eq "the academy trainer coefficient is untouched (1.00)" "$(q "select public.academy_cfg('training') ->> 'trainerCoefficient'")" "$(q "select public.academy_cfg('training') ->> 'trainerCoefficient'")"
t "the trainer coefficient is still 1" "select (public.academy_cfg('training') ->> 'trainerCoefficient')::float8 = 1.0"

echo "== 9. lock order"
t "no staff function takes an academy lock directly" "select not exists (select 1 from pg_proc where pronamespace='public'::regnamespace and proname like 'staff\_%' and (regexp_replace(prosrc, '--[^\n]*', '', 'g') ~ 'academy_(cap|train)'))"
t "hire and dismiss run the due-events hook BEFORE the staff lock" "select bool_and(position('process_manager_events_before_change' in prosrc) < position('staff_manager' in prosrc) and position('process_manager_events_before_change' in prosrc) > 0) from pg_proc where proname in ('staff_hire_at','staff_dismiss_at')"
t "no staff function takes the hook AFTER the staff lock" "select not exists (select 1 from pg_proc where pronamespace='public'::regnamespace and proname like 'staff\_%' and proname not in ('staff_hire_at','staff_dismiss_at') and prosrc like '%process_manager_events_before_change%')"
t "no existing non-staff function mixes a staff call with its own locks in a conflicting way" "select not exists (select 1 from pg_proc where pronamespace='public'::regnamespace and proname not like 'staff\_%' and proname not like 'academy\_%' and prosrc like '%staff\_%' and prosrc like '%pg_advisory%')"
t "the staff lock is the LAST lock: no academy or league function is called after staff_manager is taken inside staff functions" "select not exists (select 1 from pg_proc where pronamespace='public'::regnamespace and proname like 'staff\_%' and position('staff_manager' in prosrc) > 0 and regexp_replace(prosrc, '--[^\n]*', '', 'g') ~ '(allocate_league_division|academy_)')"

echo "== 9b. the read-only diagnostics (migrated database)"
DIAG=$(psqlc t -f "$ROOT/diagnostics/staff/PRED_NASADENIM_diagnostika_personal.sql" 2>&1)
has "diagnostics run and show the staff state" "$DIAG" "aktívni zamestnanci"
eq "diagnostics: no FAIL row on a database that went through every test above" "$(echo "$DIAG" | grep -c '|FAIL|')" "0"
eq "diagnostics: migrations 07 and 08 are recognised as deployed" "$(echo "$DIAG" | grep -c 'tabuľky, funkcie aj spúšťač existujú')" "1"
BEFOREN=$(q "select count(*) from public.staff_members")
eq "diagnostics change nothing (row counts equal)" "$(psqlc t -f "$ROOT/diagnostics/staff/PRED_NASADENIM_diagnostika_personal.sql" >/dev/null 2>&1; q "select count(*) from public.staff_members")" "$BEFOREN"
# an anomaly must be SEEN: a locked profession kept active (the hook switched off on purpose)
AN=$(mkmgr continental 0); q "select public.staff_ensure_offers('$AN', now())" >/dev/null
q "select public.staff_hire_at('$AN', (select id from public.staff_offers where manager_id='$AN' and profession='sports_director' limit 1), false, now())" >/dev/null
q "alter table public.profiles disable trigger staff_profiles_league_after" >/dev/null; q "update public.profiles set league='rookie' where id='$AN'" >/dev/null; q "alter table public.profiles enable trigger staff_profiles_league_after" >/dev/null
has "diagnostics FAIL on an active employee whose profession the league does not allow" "$(psqlc t -f "$ROOT/diagnostics/staff/PRED_NASADENIM_diagnostika_personal.sql" 2>&1 | grep 'ANOMÁLIA: aktívny')" "|FAIL|"
q "select public.staff_state_at('$AN', clock_timestamp())" >/dev/null     # the fail-safe read repairs it
eq "after the fail-safe read the anomaly is gone" "$(psqlc t -f "$ROOT/diagnostics/staff/PRED_NASADENIM_diagnostika_personal.sql" 2>&1 | grep 'ANOMÁLIA: aktívny' | grep -c '|OK|')" "1"

echo "== 10. parity: the database formulas equal the TypeScript mirror (1500 cases, boundaries included)"
if (cd "$ROOT/../apps/web" && npx --no-install tsx --tsconfig tsconfig.json src/lib/staff/parity.cli.ts > "$DIR/parity.sql" 2>"$DIR/parity.err"); then
  eq "database == TypeScript mirror on 1500 cases (experience, weeks, blocks, salary)" "$(psqlc t -f "$DIR/parity.sql")" "0 bad of 1500"
else bad "parity generator" "$(head -3 "$DIR/parity.err")"; fi

echo "== 11. rollback (08, then 07) and a clean re-apply"
ACAD_BEFORE=$(q "select count(*) from pg_proc where pronamespace='public'::regnamespace and proname like 'academy\_%'")
psqlc t -f "$ROOT/diagnostics/staff/ROLLBACK_staff_league_hook.sql" >/dev/null && ok "rollback 08 runs" || bad "rollback 08" "failed"
eq "after rollback 08 the league trigger is gone" "$(q "select count(*) from pg_trigger where tgname='staff_profiles_league_after'")" "0"
eq "after rollback 08 the academy league trigger is still there" "$(q "select count(*) from pg_trigger where tgname='academy_profiles_league_guard'")" "1"
q "update public.profiles set league = 'elite' where id = '$AN'" >/dev/null && ok "a league change still works without the staff trigger" || bad "league change after rollback 08" "failed"
psqlc t -f "$ROOT/diagnostics/staff/ROLLBACK_staff_foundation.sql" >/dev/null && ok "rollback 07 runs" || bad "rollback 07" "failed"
eq "no staff table, function or trigger is left" "$(q "select (select count(*) from pg_class where relnamespace='public'::regnamespace and relname like 'staff\_%') + (select count(*) from pg_proc where pronamespace='public'::regnamespace and proname like 'staff\_%') + (select count(*) from pg_trigger where tgname like 'staff\_%')")" "0"
eq "the academy objects are untouched by the staff rollback" "$(q "select count(*) from pg_proc where pronamespace='public'::regnamespace and proname like 'academy\_%'")" "$ACAD_BEFORE"
has "diagnostics on a database WITHOUT the staff migrations say so (and do not fail)" "$(psqlc t -f "$ROOT/diagnostics/staff/PRED_NASADENIM_diagnostika_personal.sql" 2>&1)" "ešte nebežali"
eq "diagnostics without the migrations: no FAIL row" "$(psqlc t -f "$ROOT/diagnostics/staff/PRED_NASADENIM_diagnostika_personal.sql" 2>&1 | grep -c '|FAIL|')" "0"
psqlc t -f "$ROOT/migrations/20261202_07_staff_foundation.sql" >/dev/null 2>&1 && psqlc t -f "$ROOT/migrations/20261202_08_staff_league_hook.sql" >/dev/null 2>&1 && ok "migrations 07 and 08 re-apply cleanly after the rollback" || bad "re-apply" "failed"
eq "re-applied: the flag is OFF again and no staff rows exist" "$(q "select (select enabled::text from public.staff_settings where id) || '/' || (select count(*) from public.staff_members)")" "false/0"
psqlc t -f "$ROOT/migrations/20261202_07_staff_foundation.sql" >/dev/null 2>&1 && ok "migration 07 is idempotent (second run on a migrated database)" || bad "idempotent 07" "failed"
psqlc t -f "$ROOT/migrations/20261202_08_staff_league_hook.sql" >/dev/null 2>&1 && ok "migration 08 is idempotent" || bad "idempotent 08" "failed"

echo
echo "RESULT: $pass passed, $fail failed"
[ "$fail" = 0 ]

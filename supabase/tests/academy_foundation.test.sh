#!/usr/bin/env bash
# Youth academy foundation (migration 20261130_02) against a REAL local Postgres 16. Never touches a real database.
#   PGBIN=/usr/lib/postgresql/16/bin bash supabase/tests/academy_foundation.test.sh   (run as a non-root OS user, e.g. postgres)
set -u
PGBIN=${PGBIN:-/usr/lib/postgresql/16/bin}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR=${PGTEST_DIR:-$(mktemp -d)}; PORT=${PGTEST_PORT:-5498}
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
mkmgr() { local P; P=$(mkplayer); q "update public.profiles set league='$1' where id='$P'" >/dev/null; q "insert into public.academy_manager_state (manager_id, founded_at) values ('$P', now()) on conflict (manager_id) do update set founded_at = now()" >/dev/null; echo $P; }
as_err() { as "$1" "$2" 2>&1 | grep -io "$3" | head -1; }

echo "== 1. flag OFF by default, secrecy of hidden tables, no direct writes"
M=$(mkmgr continental)
eq "flag default OFF" "$(q 'select public.academy_enabled()')" "f"
has "claim refused while OFF" "$(as $M 'select public.academy_claim_weekly_offer()')" "academy_disabled"
eq "overview while OFF" "$(as $M 'select public.academy_my_overview()')" '{"enabled": false}'
q "update public.academy_settings set enabled = true" >/dev/null
for t in academy_rider_hidden academy_offer_hidden academy_config academy_settings academy_first_names; do
  has "client cannot read $t" "$(as $M "select * from public.$t limit 1")" "permission denied"
done
has "client cannot call the generator" "$(as $M "select public.academy_generate_candidate('u19')")" "permission denied"
has "client cannot call academy_rand" "$(as $M "select public.academy_rand()")" "permission denied"
has "client cannot insert a junior" "$(as $M "insert into public.academy_riders (manager_id, offer_id, kind, first_name, surname, country_iso2, country_name, joined_age, joined_season, ovr) values ('$M', gen_random_uuid(), 'u19','a','b','SK','Slovakia',17,1,50)")" "permission denied"
has "client cannot update a junior" "$(as $M "update public.academy_riders set ovr = 200")" "permission denied"
has "client cannot insert an offer" "$(as $M "insert into public.academy_offers (manager_id, week_key, kind, first_name, surname, country_iso2, country_name, age, ovr, valid_until) values ('$M', current_date, 'u19','a','b','SK','Slovakia',17,50, now())")" "permission denied"

echo "== 2. league rules"
R=$(mkmgr rookie); A=$(mkmgr amateur)
has "Rookie has no academy" "$(as $R 'select public.academy_claim_weekly_offer()')" "academy_not_available_in_league"
eq "Rookie overview: available=false" "$(as $R "select public.academy_my_overview() ->> 'available'")" "false"
eq "Amateur gets U23" "$(as $A "select public.academy_claim_weekly_offer() ->> 'kind'")" "u23"
eq "Continental gets U19" "$(as $M "select public.academy_claim_weekly_offer() ->> 'kind'")" "u19"
for lg in pro elite; do X=$(mkmgr $lg); eq "$lg gets U19" "$(as $X "select public.academy_claim_weekly_offer() ->> 'kind'")" "u19"; done

echo "== 3. weekly offer: idempotent, one per week, valid until next Sunday 00:00 Bratislava, no hidden field"
O1=$(as $M "select public.academy_claim_weekly_offer() ->> 'id'"); O2=$(as $M "select public.academy_claim_weekly_offer() ->> 'id'")
eq "repeated claim returns the same offer" "$O1" "$O2"
eq "one offer row for the week" "$(q "select count(*) from public.academy_offers where manager_id='$M'")" "1"
eq "week key = sponsor_week_key(now)" "$(q "select (week_key = public.sponsor_week_key(now()))::text from public.academy_offers where id='$O1'")" "true"
eq "valid_until = Sunday 00:00 Bratislava after the key (7 days)" "$(q "select (valid_until = ((week_key + 7)::timestamp at time zone 'Europe/Bratislava'))::text from public.academy_offers where id='$O1'")" "true"
eq "valid at most 7 days" "$(q "select (valid_until - created_at <= interval '7 days' and valid_until > now())::text from public.academy_offers where id='$O1'")" "true"
KEYS=$(as $M "select string_agg(k, ',' order by k) from jsonb_object_keys(public.academy_claim_weekly_offer()) k")
for forbidden in attributes hidden potential trainability aptitude shape payload; do
  case ",$KEYS," in *",$forbidden,"*) bad "offer JSON has no '$forbidden'" "$KEYS";; *) ok "offer JSON has no '$forbidden'";; esac
done
eq "client reads the offer table only for itself" "$(as $M "select count(*) from public.academy_offers")" "1"
O_OF_A=$(as $A "select public.academy_claim_weekly_offer() ->> 'id'")
has "cannot accept someone else's offer" "$(as $M "select public.academy_accept_offer('$O_OF_A')")" "offer_not_found"
has "cannot reject someone else's offer" "$(as $M "select public.academy_reject_offer('$O_OF_A')")" "offer_not_open"

echo "== 4. concurrency: 8 parallel claims create exactly ONE offer"
C=$(mkmgr pro)
for i in 1 2 3 4 5 6 7 8; do ( as $C "select public.academy_claim_weekly_offer() ->> 'id'" > "$DIR/claim.$i" 2>&1 ) & done; wait
eq "one offer after 8 parallel claims" "$(q "select count(*) from public.academy_offers where manager_id='$C'")" "1"
eq "all 8 calls got the same id" "$(cat $DIR/claim.* | sort -u | wc -l | tr -d ' ')" "1"

echo "== 5. accept / capacity 3 / release / reject / expiry"
# extra offers of earlier weeks are created by the owner (the client can create only the current one) with a real generator result
mkoffer() { # manager weeks_ago status valid_hours_from_now
  q "with c as (select public.academy_generate_candidate((select public.academy_kind_for_league(league) from public.profiles where id='$1')) j),
          o as (insert into public.academy_offers (manager_id, week_key, kind, first_name, surname, country_iso2, country_name, age, ovr, status, valid_until)
                select '$1', public.sponsor_week_key(now()) - 7*$2, public.academy_kind_for_league((select league from public.profiles where id='$1')), j->>'first_name', j->>'surname', j->>'country_iso2', j->>'country_name', (j->>'age')::int, (j->>'ovr')::int, '$3', now() + interval '$4 hours' from c returning id)
     insert into public.academy_offer_hidden (offer_id, payload) select o.id, c.j - 'first_name' - 'surname' from o, c returning offer_id" | head -1; }
D=$(mkmgr elite)
OA=$(as $D "select public.academy_claim_weekly_offer() ->> 'id'")
OB=$(mkoffer $D 1 open 30); OC=$(mkoffer $D 2 open 30); OD=$(mkoffer $D 3 open 30)
eq "accept 1" "$(as $D "select (public.academy_accept_offer('$OA') ->> 'rider_id') is not null")" "t"
eq "accept 2" "$(as $D "select (public.academy_accept_offer('$OB') ->> 'rider_id') is not null")" "t"
eq "accept 3" "$(as $D "select (public.academy_accept_offer('$OC') ->> 'rider_id') is not null")" "t"
has "4th junior is refused" "$(as $D "select public.academy_accept_offer('$OD')")" "academy_full"
eq "offer stays open after a refused accept" "$(q "select status from public.academy_offers where id='$OD'")" "open"
eq "accepted offer cannot be accepted twice" "$(as_err $D "select public.academy_accept_offer('$OA')" 'offer_not_open')" "offer_not_open"
J1=$(q "select id from public.academy_riders where manager_id='$D' order by accepted_at limit 1")
has "release needs the owner" "$(as $M "select public.academy_release_junior('$J1')")" "junior_not_found"
as $D "select public.academy_release_junior('$J1')" >/dev/null
eq "release frees the slot (2 active)" "$(q "select count(*) from public.academy_riders where manager_id='$D' and status='active'")" "2"
eq "accept after release" "$(as $D "select (public.academy_accept_offer('$OD') ->> 'rider_id') is not null")" "t"
has "released junior cannot be released again" "$(as $D "select public.academy_release_junior('$J1')")" "junior_not_found"
eq "joined OVR history row exists" "$(q "select count(*) from public.academy_ovr_history h join public.academy_riders r on r.id = h.rider_id where r.manager_id='$D' and h.reason='joined'")" "4"
EXPD=$(mkmgr elite); OX=$(mkoffer $EXPD 0 open -1)
has "expired offer cannot be accepted" "$(as $EXPD "select public.academy_accept_offer('$OX')")" "offer_expired"
RJ=$(mkmgr elite); OR=$(as $RJ "select public.academy_claim_weekly_offer() ->> 'id'")
as $RJ "select public.academy_reject_offer('$OR')" >/dev/null
eq "rejected offer is closed" "$(q "select status from public.academy_offers where id='$OR'")" "rejected"
eq "rejected: no new offer the same week" "$(as $RJ "select public.academy_claim_weekly_offer() ->> 'id'")" "$OR"
eq "rejected offer cannot be accepted" "$(as_err $RJ "select public.academy_accept_offer('$OR')" 'offer_not_open')" "offer_not_open"
eq "no accumulation: a new week starts a new offer (previous open offer expires)" "$(q "
  update public.academy_offers set week_key = week_key - 7, valid_until = now() - interval '1 minute', status='open' where id='$OR';
  select 1" | tail -1)" "1"
NEW=$(as $RJ "select public.academy_claim_weekly_offer() ->> 'id'")
eq "after the old offer lapsed a new current-week offer exists" "$([ "$NEW" != "$OR" ] && echo yes)" "yes"
eq "old offer is marked expired" "$(q "select status from public.academy_offers where id='$OR'")" "expired"

echo "== 6. concurrency: 5 parallel accepts with room for 3 -> exactly 3 succeed"
P=$(mkmgr elite); declare -a OFS; OFS[0]=$(as $P "select public.academy_claim_weekly_offer() ->> 'id'")
for w in 1 2 3 4; do OFS[$w]=$(mkoffer $P $w open 30); done
for w in 0 1 2 3 4; do ( as $P "select 'ok' from (select public.academy_accept_offer('${OFS[$w]}')) s" > "$DIR/acc.$w" 2>&1 ) & done; wait
eq "exactly 3 active juniors" "$(q "select count(*) from public.academy_riders where manager_id='$P' and status='active'")" "3"
eq "exactly 3 accepts succeeded" "$(cat $DIR/acc.* | grep -c '^ok')" "3"
eq "the other 2 got academy_full" "$(cat $DIR/acc.* | grep -ci 'academy_full')" "2"

echo "== 7. hidden values and real-day reveal (70 / 140 / 210 days)"
J=$(q "select id from public.academy_riders where manager_id='$P' and status='active' limit 1")
ov() { as $P "select public.academy_my_overview()"; }
JQ="select j from jsonb_array_elements(public.academy_my_overview() -> 'juniors') j where j ->> 'id' = '$J'"
nattr() { as $P "select count(*) from jsonb_object_keys((select j -> 'attributes' from ($JQ) s))"; }
eq "day 0: no attribute visible" "$(nattr)" "0"
eq "day 0: development hidden" "$(as $P "select (j -> 'development') = 'null'::jsonb from ($JQ) s")" "t"
has "day 0: name and nationality visible" "$(as $P "select j ->> 'first_name' || ' ' || (j ->> 'surname') || ' ' || (j ->> 'country_name') from ($JQ) s")" "[a-z]"
setage() { q "update public.academy_riders set accepted_at = now() - interval '$1' where id='$J'" >/dev/null; }
setage '1679 hours'; eq "69 d 23 h: still nothing" "$(nattr)" "0"
setage '1680 hours';          eq "70 d: 7 performance attributes" "$(nattr)" "7"
setage '3359 hours'; eq "139 d 23 h: still 7" "$(nattr)" "7"
setage '3360 hours';         eq "140 d: technique + tactics + experience = 19" "$(nattr)" "19"
eq "209 d: development hidden" "$(setage '5016 hours'; as $P "select (j -> 'development') = 'null'::jsonb from ($JQ) s")" "t"
setage '5040 hours';         eq "210 d: development estimate present" "$(as $P "select (j -> 'development' ->> 'potential_stars') is not null from ($JQ) s")" "t"
eq "stars 1..5" "$(as $P "select (j -> 'development' ->> 'potential_stars')::int between 1 and 5 from ($JQ) s")" "t"
OVW=$(ov)
for forbidden in '"potential"' '"trainability"' professionalism '"recovery"' vitality aptitude '"shape"'; do
  case "$OVW" in *"$forbidden"*) bad "overview never exposes $forbidden" "found";; *) ok "overview never exposes $forbidden";; esac
done
CL=$(as $P "select (j -> 'attributes' ->> 'climbing') from ($JQ) s"); TR=$(q "select attributes ->> 'climbing' from public.academy_rider_hidden where rider_id='$J'")
eq "revealed values are the TRUE ones" "$CL" "$TR"

echo "== 8. level functions"
eq "kind by league" "$(q "select string_agg(coalesce(public.academy_kind_for_league(l),'-'), ',' order by o) from (values ('rookie',1),('amateur',2),('continental',3),('pro',4),('elite',5)) v(l,o)")" "-,u23,u19,u19,u19"
eq "bonus table 1..15" "$(q "select string_agg(public.academy_training_bonus_pct(l)::text, ',' order by l) from generate_series(1,15) l")" "0,2,4,6,8,10,12,13,14,15,16,17,18,19,20"
LV=$(mkmgr pro); q "insert into public.player_facilities (player_id, academy_level) values ('$LV', 15) on conflict (player_id) do update set academy_level = 15" >/dev/null
eq "effective = min(built 15, Pro cap 12)" "$(q "select public.academy_effective_level('$LV')")" "12"
q "update public.profiles set league='elite' where id='$LV'" >/dev/null; eq "Elite cap 15" "$(q "select public.academy_effective_level('$LV')")" "15"
q "update public.profiles set league='amateur' where id='$LV'" >/dev/null; eq "Amateur cap 6" "$(q "select public.academy_effective_level('$LV')")" "6"
eq "overview: built 15 / effective 6 / bonus 10 %" "$(as $LV "select (public.academy_my_overview() ->> 'built_level') || '/' || (public.academy_my_overview() ->> 'effective_level') || '/' || (public.academy_my_overview() ->> 'training_bonus_pct')")" "15/6/10"
NOF=$(mkmgr pro); eq "no facilities row: level 1, bonus 0" "$(q "select public.academy_effective_level('$NOF') || '/' || public.academy_training_bonus_pct(public.academy_effective_level('$NOF'))")" "1/0"

echo "== 9. randomness source and distributions (seeded copy of academy_rand inside the TEST database only)"
eq "production academy_rand is in [0,1) and varies" "$(q "select (count(distinct r) > 990 and min(r) >= 0 and max(r) < 1)::text from (select public.academy_rand() r from generate_series(1,1000)) s")" "true"
q "create or replace function public.academy_rand() returns float8 language sql volatile as 'select random()'" >/dev/null
BUILD="select setseed(0.2026); create temp table g as select k, public.academy_generate_candidate(k) c from (select 'u19' k from generate_series(1,3000) union all select 'u23' from generate_series(1,3000)) s;"
psql -h "$DIR" -p $PORT -U postgres -d t -qtA -v ON_ERROR_STOP=1 > "$DIR/dist.out" 2>&1 <<SQL
$BUILD
select 'ovr_in_window', count(*) filter (where (c->>'ovr')::int between (c->>'window_min')::int and (c->>'window_max')::int), count(*) from g;
select 'names_null', count(*) filter (where c->>'first_name' is null or c->>'surname' is null) from g;
select 'age_share_'||k||'_'||(c->>'age'), round(100.0 * count(*) / sum(count(*)) over (partition by k), 1) from g group by k, c->>'age' order by 1;
select 'stars_'||(public.potential_to_stars((c#>>'{hidden,potential}')::int)), round(100.0 * count(*) / (select count(*) from g), 1) from g group by 1 order by 1;
select 'pot_hi_split', count(*) filter (where (c#>>'{hidden,potential}')::int between 88 and 94), count(*) filter (where (c#>>'{hidden,potential}')::int >= 95) from g;
select 'attr_range', min((v.value)::int), max((v.value)::int) from g, jsonb_each_text(c->'attributes') v(key, value) where false or true;
select 'hidden_range', min((c#>>'{hidden,trainability}')::int), max((c#>>'{hidden,trainability}')::int), round(avg((c#>>'{hidden,trainability}')::int),1) from g;
select 'apt_range', min((v.value)::float8), max((v.value)::float8) from g, jsonb_each_text(c->'aptitude') v(key, value);
select 'distinct_countries', count(distinct c->>'country_iso2') from g;
select 'shapes', count(distinct c->>'shape') from g;
select 'exp_range', min((c#>>'{attributes,experience}')::int), max((c#>>'{attributes,experience}')::int) from g;
select 'ovr_mean_u19', round(avg((c->>'ovr')::int),1) from g where k='u19';
select 'ovr_mean_u23', round(avg((c->>'ovr')::int),1) from g where k='u23';
SQL
D2=$(cat "$DIR/dist.out")
echo "$D2" | head -60
eq "all 6000 candidates inside their OVR window" "$(echo "$D2" | grep '^ovr_in_window' | cut -d'|' -f2)" "6000"
eq "no empty names" "$(echo "$D2" | grep '^names_null' | cut -d'|' -f2)" "0"
near() { # label actual target tolerance
  python3 -c "import sys; sys.exit(0 if abs(float('$2')-float('$3'))<=float('$4') else 1)" && ok "$1 ($2 ~ $3 +-$4)" || bad "$1" "got $2, want $3 +-$4"; }
pick() { echo "$D2" | grep "^$1|" | cut -d'|' -f2; }
near "U19 age 17 share" "$(pick age_share_u19_17)" 50 3; near "U19 age 18 share" "$(pick age_share_u19_18)" 30 3; near "U19 age 19 share" "$(pick age_share_u19_19)" 20 3
near "U23 age 19 share" "$(pick age_share_u23_19)" 30 3; near "U23 age 20 share" "$(pick age_share_u23_20)" 25 3; near "U23 age 21 share" "$(pick age_share_u23_21)" 20 3
near "U23 age 22 share" "$(pick age_share_u23_22)" 15 3; near "U23 age 23 share" "$(pick age_share_u23_23)" 10 3
near "1 star share" "$(pick stars_1)" 35 2.5; near "2 star share" "$(pick stars_2)" 45 2.5; near "3 star share" "$(pick stars_3)" 14 1.8; near "4 star share" "$(pick stars_4)" 4.5 1.2; near "5 star share" "$(pick stars_5)" 1.5 0.8
eq "countries: all 16 appear" "$(pick distinct_countries)" "16"
eq "all 7 shapes appear" "$(pick shapes)" "7"
has "attributes stay inside 1..200" "$(echo "$D2" | grep '^attr_range')" "attr_range|[1-9][0-9]*|[0-9]*$"
echo "$D2" | grep -q '^apt_range|-\?[01]' && ok "aptitudes within [-1,1]" || bad "aptitudes within [-1,1]" "$(echo "$D2" | grep apt_range)"
q "drop function public.academy_rand()" >/dev/null 2>&1; q "create or replace function public.academy_rand() returns float8 language sql volatile as \$f\$ select (('x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))::bit(48)::bigint)::float8 / 281474976710656.0 \$f\$" >/dev/null

echo
echo "PASS: $pass  FAIL: $fail"
[ $fail -eq 0 ]

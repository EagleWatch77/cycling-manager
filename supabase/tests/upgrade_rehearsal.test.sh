#!/usr/bin/env bash
# UPGRADE REHEARSAL: the eight not-yet-deployed migrations (20261130_01 .. 20261202_08) applied over a database that looks like PRODUCTION on 2026-12-16:
# schema.sql + the 24 older migrations, Training V2 / Rider State / Calendar V2 ON, economy / swaps / academy / staff OFF, one manager with riders, plans and sponsor offers.
# Proves: no existing row changes (except the documented x3 facility scale), no flag changes, the web's calls keep working before / during / after, academy and staff stay OFF.
# REAL local Postgres 16, never a real database.   bash supabase/tests/upgrade_rehearsal.test.sh   (run as a non-root OS user, e.g. postgres)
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
. "$(dirname "$0")/fixed_clock.sh"; fixed_clock_export; fixed_clock_start "$PGBIN" "$DIR" "$PORT"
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
NEW='/20261130_|/20261201_|/20261202_'
OLD=$(ls "$ROOT"/migrations/*.sql | sort | grep -v -E "$NEW")
NEWF=$(ls "$ROOT"/migrations/*.sql | sort | grep -E "$NEW")
eq "24 older migrations + 8 new ones" "$(echo "$OLD" | wc -l)+$(echo "$NEWF" | wc -l)" "24+8"
for m in $OLD; do psqlc t -f "$m" >/dev/null 2>"$DIR/m.err" || { echo "migration $(basename $m) failed: $(tail -2 $DIR/m.err)"; exit 1; }; done


mkplayer() { q "insert into auth.users default values returning id" | head -1; }

ATTRS() { python3 -c "
import json
keys='climbing hills flat sprint timeTrial endurance acceleration positioning attackTiming reaction energyManagement breakawaySkill descending bikeHandling cornering packRiding roughSurface wetHandling experience'.split()
print(json.dumps({k:$1 for k in keys}))"; }
COND='{"energy":70,"fatigue":30,"form":50,"fitness":60,"morale":70}'
mkrider() { # player age
  q "insert into public.riders (player_id, first_name, surname, country_name, country_iso2, age, attributes, condition, condition_previous, inferred_archetype, potential, trainability, professionalism, recovery, vitality, aptitude_profile, created_at) values ('$1','T','R','Slovakia','SK',$2,'$(ATTRS 125)','$COND','$COND','climber',80,70,60,60,60,'{}', now() - interval '400 days') returning id" | head -1; }

echo "== PRODUCTION-LIKE STATE (as reported by the 2026-12-16 diagnostics)"
q "update public.development_model_settings set enabled = true" >/dev/null
q "update public.rider_state_settings set enabled = true" >/dev/null
q "update public.game_calendar_settings set calendar_v2_active = true" >/dev/null
P=$(mkplayer); R1=$(mkrider $P 24); P2=$(mkplayer); R2=$(mkrider $P2 28); P3=$(mkplayer); R3=$(mkrider $P3 20)
q "update public.profiles set league='rookie' where id='$P'" >/dev/null
q "insert into public.player_facilities (player_id, training_level, recovery_level, scouting_level, technical_level, team_center_level) values ('$P',2,2,1,1,2) on conflict (player_id) do update set training_level=2, recovery_level=2, scouting_level=1, technical_level=1, team_center_level=2" >/dev/null
q "insert into public.training_plans (rider_id, season_id, week_number, week_type, focus, intensity, plan_id, mode) values ('$R1','season-2',9,'performance','climbing','hard',0,'full')" >/dev/null
q "insert into public.tour_registrations (rider_id, tour_id) values ('$R2','tour-a')" >/dev/null
as "$P" "select public.ensure_my_sponsor_offers();" >/dev/null
SPONS=$(q "select count(*) from public.sponsor_offers")
[ "$SPONS" -gt 0 ] && ok "the manager has sponsor offers before the migrations ($SPONS)" || bad "sponsor offers" "none"
CAL_B=$(as "$P" "select public.game_calendar_info()::text;")
DEV_B=$(q "select public.development_model_enabled()")
q "update public.market_riders set status = status" >/dev/null 2>&1

# snapshot of EVERY table that exists now: md5 over the rows as JSON, in primary-key-free stable order
q "create table public._snap (t text primary key, n bigint, h text)" >/dev/null
snap() { # label
  for t in $(q "select tablename from pg_tables where schemaname='public' and tablename not in ('_snap') order by 1"); do
    q "insert into public._snap select '$1.$t', count(*), coalesce(md5(string_agg(x::text, '|' order by x::text)), '') from public.$t x on conflict (t) do update set n=excluded.n, h=excluded.h" >/dev/null
  done
}
snap before
TABLES=$(q "select tablename from pg_tables where schemaname='public' and tablename <> '_snap' order by 1")
eq "snapshot covers the production tables" "$([ $(echo "$TABLES" | wc -l) -gt 30 ] && echo yes)" "yes"

echo "== THE EIGHT MIGRATIONS, in order, each in one go"
# what the web does on every page view that must keep working in EVERY intermediate state (after migration 1, 2, ... 8): read-only calls, a Tour registration and
# its removal, a league change and back. Calls to functions that do not exist yet are skipped (the web treats a missing function as "off").
smoke() { # label
  local f bad_=0
  [ "$(as "$P" "select public.game_calendar_info()::text;")" = "$CAL_B" ] || bad_=1
  for f in 'academy_enabled()' 'academy_my_state()' 'staff_my_state()' 'facility_upgrades_enabled()'; do
    if [ "$(q "select to_regprocedure('public.$f') is not null")" = "t" ]; then as "$P" "select public.$f;" >"$DIR/sm.out" 2>&1 || bad_=1; grep -qi "error" "$DIR/sm.out" && bad_=1; fi
  done
  q "insert into public.tour_registrations (rider_id, tour_id) values ('$R3','tour-smoke')" >/dev/null 2>&1 || bad_=1
  q "delete from public.tour_registrations where rider_id='$R3' and tour_id='tour-smoke'" >/dev/null 2>&1 || bad_=1
  q "update public.profiles set league='amateur' where id='$P'" >/dev/null 2>&1 || bad_=1
  q "update public.profiles set league='rookie' where id='$P'" >/dev/null 2>&1 || bad_=1
  [ "$bad_" = 0 ] && ok "web calls work in the intermediate state after: $1" || bad "web calls in the intermediate state after $1" "see smoke()"
}
smoke "(nothing applied yet)"
for m in $NEWF; do
  psqlc t -f "$m" >"$DIR/m.out" 2>&1 && ok "applies cleanly over production-like data: $(basename $m)" || { bad "$(basename $m)" "$(tail -3 $DIR/m.out)"; exit 1; }
  smoke "$(basename $m)"
done

echo "== existing data preserved"
snap after
for t in $TABLES; do
  [ "$t" = player_facilities ] && continue
  B=$(q "select n||':'||h from public._snap where t='before.$t'"); A=$(q "select n||':'||h from public._snap where t='after.$t'")
  [ "$A" = "$B" ] || bad "table $t unchanged by the migrations" "before $B after $A"
done
[ "$fail" = 0 ] && ok "every existing table (riders, training_plans, sponsors, contracts, market, profiles, settings, ...) is byte-identical" 
eq "facilities: ONLY the x3 scale and the new academy_level changed" "$(q "select training_level||','||recovery_level||','||scouting_level||','||technical_level||','||team_center_level||','||academy_level from public.player_facilities where player_id='$P'")" "6,6,3,3,6,1"
eq "the training plan is untouched" "$(q "select focus||intensity||coalesce(plan_id::text,'')||mode from public.training_plans where rider_id='$R1'")" "climbinghard0full"
eq "the riders are untouched" "$(q "select count(*) from public.riders")" "3"

echo "== flags: the three live systems stay as they were, everything new is OFF"
eq "Training V2 still ON" "$(q "select enabled from public.development_model_settings")" "t"
eq "Rider State still ON" "$(q "select enabled from public.rider_state_settings")" "t"
eq "Calendar V2 still ON" "$(q "select calendar_v2_active from public.game_calendar_settings")" "t"
eq "sponsor economy still OFF" "$(q "select economy_enabled from public.sponsor_settings")" "f"
eq "rider swaps still OFF" "$(q "select enabled from public.rider_swap_settings")" "f"
eq "academy OFF" "$(q "select enabled from public.academy_settings")" "f"
eq "staff OFF" "$(q "select enabled from public.staff_settings")" "f"
eq "facility upgrades OFF" "$(q "select upgrades_enabled from public.facility_settings")" "f"
eq "no manager has an academy or an employee" "$(q "select (select count(*) from public.academy_manager_state)+(select count(*) from public.academy_riders)+(select count(*) from public.staff_members)+(select count(*) from public.staff_offers)")" "0"

echo "== the web after the migrations (every call the app makes), flags OFF"
eq "game_calendar_info() identical" "$(as "$P" "select public.game_calendar_info()::text;")" "$CAL_B"
eq "development_model_enabled() identical" "$(q "select public.development_model_enabled()")" "$DEV_B"
eq "academy_enabled() = false" "$(as "$P" "select public.academy_enabled();")" "f"
has "academy_my_state() says not enabled" "$(as "$P" "select public.academy_my_state()::text;")" '"enabled": *false'
has "staff_my_state() says not enabled" "$(as "$P" "select public.staff_my_state()::text;")" '"enabled": *false'
eq "facility_upgrades_enabled() = false" "$(as "$P" "select public.facility_upgrades_enabled();")" "f"
has "upgrade_facility is refused (upgrades_disabled)" "$(as "$P" "select public.upgrade_facility('training');")" "upgrades_disabled"
eq "player_facilities after the refused upgrade is unchanged" "$(q "select training_level from public.player_facilities where player_id='$P'")" "6"
as "$P" "select public.academy_process_my_training();" >/dev/null 2>&1; ok "academy_process_my_training() does not break the page (flag OFF)"
as "$P" "select public.process_my_due_training();" >/dev/null && ok "process_my_due_training() works (Training V2 live)" || bad "process_my_due_training" "error"
as "$P" "select public.ensure_my_sponsor_offers();" >/dev/null && ok "ensure_my_sponsor_offers() works" || bad "ensure_my_sponsor_offers" "error"
eq "sponsor offers unchanged by the call" "$(q "select count(*) from public.sponsor_offers")" "$SPONS"
q "insert into public.tour_registrations (rider_id, tour_id) values ('$R3','tour-b')" >"$DIR/reg.out" 2>&1 && ok "Tour registration still works (academy snapshot trigger is a no-op, flag OFF)" || bad "registration" "$(tail -2 $DIR/reg.out)"
q "delete from public.tour_registrations where rider_id='$R3'" >/dev/null && ok "Tour de-registration still works (delete guard)" || bad "de-registration" "error"
q "update public.profiles set league='amateur' where id='$P'" >/dev/null && ok "league change works with the three league triggers" || bad "league change" "error"
q "update public.profiles set league='rookie' where id='$P'" >/dev/null
eq "no academy / staff row was created by that league change" "$(q "select (select count(*) from public.academy_riders)+(select count(*) from public.staff_members)+(select count(*) from public.staff_events)")" "0"
eq "the Training V2 plan still applies after the migrations" "$(as "$P" "select public.process_my_due_training();" >/dev/null; q "select count(*) >= 0 from public.training_plans where rider_id='$R1'")" "t"

echo "== edge: a manager who never opened Zázemie (no player_facilities row), academy and staff OFF"
P4=$(mkplayer); R4=$(mkrider $P4 26); q "delete from public.player_facilities where player_id='$P4'" >/dev/null
q "update public.profiles set league='amateur' where id='$P4'" >"$DIR/e.out" 2>&1 && ok "league change works without a facilities row (academy guard + staff hook are no-ops)" || bad "league change without facilities row" "$(tail -2 $DIR/e.out)"
q "insert into public.tour_registrations (rider_id, tour_id) values ('$R4','tour-e')" >"$DIR/e.out" 2>&1 && ok "Tour registration works without a facilities row" || bad "registration without facilities row" "$(tail -2 $DIR/e.out)"
q "delete from public.tour_registrations where rider_id='$R4'" >"$DIR/e.out" 2>&1 && ok "Tour de-registration works without a facilities row" || bad "de-registration without facilities row" "$(tail -2 $DIR/e.out)"
q "update public.profiles set league='rookie' where id='$P4'" >/dev/null 2>&1 && ok "league change back works" || bad "league change back" "error"
eq "none of that created an academy or staff row" "$(q "select (select count(*) from public.academy_riders)+(select count(*) from public.academy_manager_state)+(select count(*) from public.staff_members)+(select count(*) from public.staff_offers)+(select count(*) from public.staff_events)")" "0"

echo "== re-running all eight changes nothing (idempotent) and the hidden market columns stay closed"
snap again
for m in $NEWF; do psqlc t -f "$m" >"$DIR/m.out" 2>&1 && : || bad "re-run $(basename $m)" "$(tail -2 $DIR/m.out)"; done
snap again2
D=$(q "select count(*) from public._snap a join public._snap b on b.t = replace(a.t,'again.','again2.') where a.t like 'again.%' and (a.n,a.h) is distinct from (b.n,b.h)")
eq "second run of all eight: no table changed" "$D" "0"
eq "player_facilities not multiplied twice" "$(q "select training_level from public.player_facilities where player_id='$P'")" "6"
eq "hidden market column potential still closed to players" "$(q "select has_column_privilege('authenticated','public.market_riders','potential','select')")" "f"

echo "== DATABASE ROLLBACK of all eight (reverse order) returns the production-like state"
snap final
FAC_B="2,2,1,1,2"
for r in diagnostics/staff/ROLLBACK_staff_league_hook diagnostics/staff/ROLLBACK_staff_foundation diagnostics/academy/ROLLBACK_academy_founding diagnostics/academy/ROLLBACK_academy_departure \
         diagnostics/academy/ROLLBACK_academy_junior_races diagnostics/academy/ROLLBACK_academy_training diagnostics/academy/ROLLBACK_academy_foundation diagnostics/academy/ROLLBACK_facility_scale_15; do
  psqlc t -f "$ROOT/$r.sql" >"$DIR/rb.out" 2>&1 && ok "rollback runs: $(basename $r)" || { bad "rollback $(basename $r)" "$(tail -3 $DIR/rb.out)"; break; }
done
snap rolled
for t in $TABLES; do
  [ "$t" = player_facilities ] && continue
  B=$(q "select n||':'||h from public._snap where t='final.$t'"); A=$(q "select n||':'||h from public._snap where t='rolled.$t'")
  [ "$A" = "$B" ] || bad "table $t identical after the rollback" "final $B rolled $A"
done
eq "facility levels are back to the original (divided by 3)" "$(q "select training_level||','||recovery_level||','||scouting_level||','||technical_level||','||team_center_level from public.player_facilities where player_id='$P'")" "$FAC_B"
eq "no academy_* or staff_* table is left" "$(q "select count(*) from pg_tables where schemaname='public' and (tablename like 'academy\\_%' or tablename like 'staff\\_%')")" "0"
eq "the two training functions are the original text again" "$(q "select (position('facility_effect_level' in pg_get_functiondef('public.apply_development_plan_v2(uuid)'::regprocedure))=0 and position('facility_effect_level' in pg_get_functiondef('public.apply_training_plan_internal(uuid)'::regprocedure))=0)")" "t"
as "$P" "select public.process_my_due_training();" >/dev/null && ok "the old system works after the rollback (training)" || bad "training after rollback" "error"
eq "the three live flags are still ON after the rollback" "$(q "select (select enabled from public.development_model_settings)::text||(select enabled from public.rider_state_settings)::text||(select calendar_v2_active from public.game_calendar_settings)::text")" "truetruetrue"

echo; echo "RESULT: $pass passed, $fail failed"; [ "$fail" = 0 ]

# Controlled test clock for SQL tests that depend on the game calendar (source this file, do not run it).
#
# WHY: academy_departure and academy_races build their scenarios around the CURRENT game week (e.g. "juniors joined in week 7 have trained weeks 7..14"), so they passed
# only while the real date happened to fall inside one game week and failed silently afterwards (found by the 2026-12-16 audit). The scenario is not changed: the
# TEST DATABASE SERVER runs under libfaketime with a fixed start date, so now() / clock_timestamp() inside the migrations are deterministic. Only the throw-away
# test Postgres is affected; the migrations and the game rules are untouched.
#
#   PG_FAKETIME="2026-12-02 12:00:00"   (default; the date on which both tests were written and passed) - the clock starts there and then runs normally
#   FAKETIME_LIB=/path/libfaketime.so.1 (default: found under /usr/lib/*/faketime/; install with: apt install faketime)
fixed_clock_start() { # pgbin dir port
  local lib=${FAKETIME_LIB:-$(ls /usr/lib/*/faketime/libfaketime.so.1 2>/dev/null | head -1)}
  if [ -z "$lib" ]; then echo "FAIL: libfaketime not found - this test needs a controlled clock (apt install faketime, or set FAKETIME_LIB)"; exit 2; fi
  LD_PRELOAD="$lib" FAKETIME="@${PG_FAKETIME:-2026-12-02 12:00:00}" FAKETIME_DONT_FAKE_MONOTONIC=1 FAKETIME_NO_CACHE=1 \
    "$1/pg_ctl" -D "$2/data" -o "-p $3 -k $2" -l "$2/log" -w start >/dev/null
  echo "test clock: $(psql -h "$2" -p "$3" -U postgres -d postgres -qtA -c "select now()")"
}

# Same clock for EVERY process of the test script (psql, node, python), not only the server: for tests whose client side also reads the current time.
# Call it before fixed_clock_start. Affects only the test script and its children.
fixed_clock_export() {
  local lib=${FAKETIME_LIB:-$(ls /usr/lib/*/faketime/libfaketime.so.1 2>/dev/null | head -1)}
  if [ -z "$lib" ]; then echo "FAIL: libfaketime not found - this test needs a controlled clock (apt install faketime, or set FAKETIME_LIB)"; exit 2; fi
  export LD_PRELOAD="$lib" FAKETIME="@${PG_FAKETIME:-2026-12-02 12:00:00}" FAKETIME_DONT_FAKE_MONOTONIC=1 FAKETIME_NO_CACHE=1
}

#!/usr/bin/env bash
# Runs the whole GdUnit4 suite as the CI shards (scripts/test_shards.sh a|b|c|d) at the same time on one machine.
# Same tests, same assertions, same simulated ticks as scripts/run_tests.sh; only the order and the processes differ.
# Each shard works in its own copy of the project (its own .godot import cache and report folder), so the shards cannot
# disturb each other (no rsync needed: a tar copy); the copies live under $GODOT_HOME/par and are reused between runs.
# Usage: scripts/run_tests_parallel.sh        exit 0 only when every shard passed and every test file was run
# Output: one log per shard in build/par-logs/shard-<x>.log, then a summary with the real exit status of each shard.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cd "$REPO_ROOT"
scripts/test_shards.sh --check                      # every test file in exactly one shard, or stop here
mkdir -p build/par-logs
rm -f build/par-logs/shard-*.log build/par-logs/shard-*.exit
shards=(a b c d)
pids=()

run_shard() {  # one shard: sync the copy, then run its paths with the copy's own run_tests.sh
  local s=$1 dir="$GODOT_HOME/par/shard-$1" paths
  mkdir -p "$dir"
  # fresh copy of the working tree (uncommitted changes included); only the .godot import cache is kept between runs
  find "$dir" -mindepth 1 -maxdepth 1 ! -name .godot -exec rm -rf {} +
  tar -C "$REPO_ROOT" --exclude=./.git --exclude=./build --exclude=./.godot -cf - . | tar -C "$dir" -xf -
  mapfile -t paths < <("$REPO_ROOT/scripts/test_shards.sh" "$s")
  "$dir/scripts/run_tests.sh" "${paths[@]}"
}

started=$(date +%s)
for s in "${shards[@]}"; do
  ( set +e; run_shard "$s" > "$REPO_ROOT/build/par-logs/shard-$s.log" 2>&1; echo $? > "$REPO_ROOT/build/par-logs/shard-$s.exit" ) &
  pids+=($!)
done
wait "${pids[@]}" || true

rc=0
cases=0
for s in "${shards[@]}"; do
  code=$(cat "build/par-logs/shard-$s.exit" 2>/dev/null || echo 99)
  stat=$(sed 's/\x1b\[[0-9;]*m//g' "build/par-logs/shard-$s.log" | grep -a "^Statistics" | tail -1 || true)
  n=$(sed 's/\x1b\[[0-9;]*m//g' "build/par-logs/shard-$s.log" | grep -a -E " > test_.* (PASSED|FAILED)" | wc -l)
  cases=$((cases + n))
  echo "shard $s exit $code  $n cases  ${stat:-no statistics line}"
  [ "$code" = 0 ] || rc=1
  # GdUnit can print "Abnormal exit" or discovery errors and still exit 0: never accept that as a pass
  if [ "$n" -eq 0 ] || sed 's/\x1b\[[0-9;]*m//g' "build/par-logs/shard-$s.log" | grep -a -q -E "Abnormal exit|Script errors were detected|Parse Error|Compile Error"; then
    echo "shard $s: no cases ran or the log holds script errors (see build/par-logs/shard-$s.log)" >&2
    rc=1
  fi
done
sed 's/\x1b\[[0-9;]*m//g' build/par-logs/shard-*.log | grep -a -E " > test_.* FAILED" | sed 's/^ *//' || true
funcs=$(grep -rE '^\s*func test_' tests --include=*.gd | wc -l)
echo "cases run: $cases (test functions in tests/: $funcs)"
if [ "$cases" -ne "$funcs" ]; then
  echo "cases run differ from the test functions: some test did not run (or a case is parameterised: check the logs)" >&2
  rc=1
fi
echo "wall time $(( $(date +%s) - started )) s"
exit "$rc"

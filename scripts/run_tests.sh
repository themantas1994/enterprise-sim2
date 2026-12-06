#!/usr/bin/env bash
# Run the GdUnit4 suite headless (check C1). Reports go to build/reports (JUnit XML + HTML).
# Usage: scripts/run_tests.sh [test dir or file ...]   (default: res://tests; several paths run in one session)
# CI runs the suite as parallel shards, see scripts/test_shards.sh.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cd "$REPO_ROOT"
paths=("$@")
[ "${#paths[@]}" -gt 0 ] || paths=(res://tests)
adds=()
for p in "${paths[@]}"; do adds+=(--add "$p"); done
"$GODOT_BIN" --headless --path . --import || true   # first import builds the class cache; may exit non-zero
mkdir -p build/reports
log=build/gdunit.log
rc=0
"$GODOT_BIN" --headless --path . -s -d res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
  "${adds[@]}" --report-directory res://build/reports --ignoreHeadlessMode --continue 2>&1 | tee "$log" || rc=${PIPESTATUS[0]}

# GdUnit can print "Abnormal exit" or discovery errors and still exit 0: never accept that as a pass.
# Cases run must equal the test functions of the selected files only.
plain() { sed 's/\x1b\[[0-9;]*m//g' "$log"; }
cases=$(plain | grep -a -E " > test_.* (PASSED|FAILED)" | wc -l)
files=$(for p in "${paths[@]}"; do p=${p#res://}; if [ -d "$p" ]; then find "$p" -name 'test_*.gd'; else echo "$p"; fi; done)
funcs=$(xargs -r grep -hE '^\s*func test_' <<<"$files" | wc -l || true)
echo "godot exit $rc; cases run: $cases (test functions in the selected files: $funcs); log: $log"
if [ "$cases" -eq 0 ] || plain | grep -a -q -E "Abnormal exit|Script errors were detected|Parse Error|Compile Error"; then
  echo "no cases ran or the log holds script errors (see $log)" >&2; rc=1
fi
if [ "$cases" -ne "$funcs" ]; then
  echo "cases run differ from the test functions: some test did not run (or a case is parameterised: check the log)" >&2; rc=1
fi
exit "$rc"

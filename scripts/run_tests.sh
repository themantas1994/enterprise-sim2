#!/usr/bin/env bash
# Run the GdUnit4 suite headless (check C1). Reports go to build/reports (JUnit XML + HTML).
# Usage: scripts/run_tests.sh [test dir or file ...]   (default: res://tests; several paths run in one session)
# CI runs the suite as parallel shards, see scripts/test_shards.sh. Exits non-zero for a failing test, and also when the
# report is missing, empty or lacks a case of the given paths (scripts/check_test_report.py).
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cd "$REPO_ROOT"
paths=("$@")
[ "${#paths[@]}" -gt 0 ] || paths=(res://tests)
adds=()
for p in "${paths[@]}"; do adds+=(--add "$p"); done
"$GODOT_BIN" --headless --path . --import || true   # first import builds the class cache; may exit non-zero
rm -rf build/reports && mkdir -p build/reports        # a stale report must never vouch for this run
rc=0
"$GODOT_BIN" --headless --path . -s -d res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
  "${adds[@]}" --report-directory res://build/reports --ignoreHeadlessMode --continue || rc=$?
# GdUnit exits 0 when it finds no test: the run counts only if its report holds every expected case, none failed
python3 -I scripts/check_test_report.py build/reports "${paths[@]}" || { [ "$rc" -ne 0 ] || rc=1; }
exit "$rc"

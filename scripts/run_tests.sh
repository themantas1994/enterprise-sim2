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
"$GODOT_BIN" --headless --path . -s -d res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
  "${adds[@]}" --report-directory res://build/reports --ignoreHeadlessMode --continue

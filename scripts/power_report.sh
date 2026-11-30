#!/usr/bin/env bash
# Phase 9 power report: supply capacity, demand, utilisation, shed consumers and headroom per mode and warp factor, and the worst point of
# each scenario. Headless; prints the table and writes it to build/power_report.txt. Exit 0 only when the driver reached its last line.
# Usage: scripts/power_report.sh
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cd "$REPO_ROOT"
mkdir -p build
"$GODOT_BIN" --headless --path . --import >/dev/null 2>&1 || true   # builds the class cache; may exit non-zero
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
timeout 1500 "$GODOT_BIN" --headless --path . -s res://scripts/power_report.gd 2>&1 | tee "$log"
grep -q '^power_report: done$' "$log"
if grep -qE '^(SCRIPT ERROR|ERROR):' "$log"; then
  echo "power_report: the driver printed errors" >&2
  exit 1
fi

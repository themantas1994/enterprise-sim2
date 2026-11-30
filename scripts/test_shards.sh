#!/usr/bin/env bash
# Splits the GdUnit4 suite over parallel CI jobs. The whole suite is one serial run of about 24 minutes on a CI runner, and most of it
# is a handful of long simulated-hour runs, so the shards are balanced by measured duration (Phase 8, local run, seconds):
#   a  tests/systems/test_free_play_long.gd                          860   five 1-hour free-play runs, the longest single suite
#   b  tests/systems/test_free_play.gd + all of tests/scenarios      699   (348 + 351)
#   c  every other test file                                         744   (new test files land here automatically)
# Usage: scripts/test_shards.sh a|b|c   prints the res:// paths of that shard, one per line
#        scripts/test_shards.sh --check  fails unless the three shards together contain every test file exactly once
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

SHARD_A=(res://tests/systems/test_free_play_long.gd)
SHARD_B=(res://tests/systems/test_free_play.gd res://tests/scenarios)

all_files() { find tests -name 'test_*.gd' | sort | sed 's#^#res://#'; }
# A shard entry is a file or a directory; expand a directory to its test files.
expand() {
  local p
  for p in "$@"; do
    if [ -d "${p#res://}" ]; then find "${p#res://}" -name 'test_*.gd' | sort | sed 's#^#res://#'; else echo "$p"; fi
  done
}
covered_by_ab() { local f=$1 e; for e in "${SHARD_A[@]}" "${SHARD_B[@]}"; do [[ $f == "$e" || $f == "$e"/* ]] && return 0; done; return 1; }
shard_c() { local f; while read -r f; do covered_by_ab "$f" || echo "$f"; done < <(all_files); }

case "${1:-}" in
  a) printf '%s\n' "${SHARD_A[@]}" ;;
  b) printf '%s\n' "${SHARD_B[@]}" ;;
  c) shard_c ;;
  --check)
    for e in "${SHARD_A[@]}" "${SHARD_B[@]}"; do
      [ -e "${e#res://}" ] || { echo "test shards: $e does not exist" >&2; exit 1; }
    done
    got=$( { expand "${SHARD_A[@]}"; expand "${SHARD_B[@]}"; shard_c; } | sort)
    want=$(all_files)
    dups=$(echo "$got" | uniq -d)
    [ -z "$dups" ] || { echo "test shards: run twice: $dups" >&2; exit 1; }
    [ "$got" = "$want" ] || { echo "test shards: not every test file is in a shard:" >&2; diff <(echo "$want") <(echo "$got") >&2 || true; exit 1; }
    [ -n "$(shard_c)" ] || { echo "test shards: shard c is empty" >&2; exit 1; }
    echo "test shards: OK ($(echo "$want" | wc -l) test files, 3 shards)"
    ;;
  *) echo "usage: $0 a|b|c|--check" >&2; exit 2 ;;
esac

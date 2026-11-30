#!/usr/bin/env bash
# Phase 8 screenshots: the core cutaway and the flow map in the states cold, running, warp96, coolant_leak, injector_fault (lost injectors),
# breach_contained, reduced_motion (and degraded, containment_fault for the core view), at 1280x720 (desktop) and 2160x1080 (phone, density 2.5),
# phase held at 0.22. Windowed Godot under Xvfb with the Compatibility renderer (OpenGL, Mesa software GL here).
# The flow map is also shot scrolled to its bottom (_bottom) and, on the phone, the core readouts scrolled (_scrolled).
# Usage: scripts/shoot_anim.sh [output dir, default docs/screens/anim]. Exit 0 and the PNGs in the output dir on success.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cd "$REPO_ROOT"
out="${1:-docs/screens/anim}"
mkdir -p "$out"
"$GODOT_BIN" --headless --path . --import >/dev/null 2>&1 || true   # builds the class cache; may exit non-zero
for size in desktop phone; do
  case "$size" in
    desktop) res=1280x720 ;;
    phone) res=2160x1080 ;;
  esac
  xvfb-run -a -s "-screen 0 ${res}x24" "$GODOT_BIN" --path . --rendering-driver opengl3 --resolution "$res" \
    -s res://scripts/shoot_anim.gd -- "--size=$size" "--out=$out"
  # Phase 9: every state of every file in scripts/shots/ (skipped when the directory has none)
  if ls scripts/shots/*.gd >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 ${res}x24" "$GODOT_BIN" --path . --rendering-driver opengl3 --resolution "$res" \
      -s res://scripts/shoot_phase9.gd -- "--size=$size" "--out=$out"
  fi
done
count=$(find "$out" -maxdepth 1 -name '*.png' | wc -l)
echo "shoot_anim: $count PNG files in $out"
[ "$count" -ge 54 ]

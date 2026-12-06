#!/usr/bin/env bash
# Headless export of one preset (ENG-GODOT-006). The output directory must exist (created here).
# Usage: scripts/export.sh windows|linux|android [debug|release|--release]    (default: debug)
#   android debug     debug-signed APK (GODOT_ANDROID_KEYSTORE_DEBUG_* from scripts/setup_android.sh)
#   android --release signed release APK and store bundle (AAB), signed with the keystore given by the environment variables
#                     GODOT_ANDROID_KEYSTORE_RELEASE_PATH (file), GODOT_ANDROID_KEYSTORE_RELEASE_USER (key alias) and
#                     GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD. The script refuses to start without all three, never prints them, and
#                     masks them in the exporter's output. The keystore and its passwords stay with the owner; nothing is stored in the repo.
set -euo pipefail
set +x   # never trace: the signing variables must not reach a log
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cd "$REPO_ROOT"
platform="${1:?platform: windows|linux|android}"
mode="${2:-debug}"
[ "$mode" = "--release" ] && mode=release
[ "$mode" = debug ] || [ "$mode" = release ] || { echo "mode: debug|release|--release" >&2; exit 2; }
case "$platform" in
  windows) preset="Windows Desktop"; out="build/windows/enterprise-sim2.exe" ;;
  linux)   preset="Linux";           out="build/linux/enterprise-sim2.x86_64" ;;
  android)
    preset="Android"
    if [ "$mode" = release ]; then out="build/android/enterprise-sim2-release.apk"; else out="build/android/enterprise-sim2-debug.apk"; fi ;;
  *) echo "unknown platform" >&2; exit 2 ;;
esac

# Release signing: fail early and clearly, before any Godot run.
if [ "$platform" = android ] && [ "$mode" = release ]; then
  missing=()
  for v in GODOT_ANDROID_KEYSTORE_RELEASE_PATH GODOT_ANDROID_KEYSTORE_RELEASE_USER GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD; do
    [ -n "${!v:-}" ] || missing+=("$v")
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    echo "android release export: these environment variables are not set: ${missing[*]}" >&2
    echo "Set GODOT_ANDROID_KEYSTORE_RELEASE_PATH to your keystore file, ..._USER to the key alias and ..._PASSWORD to its password." >&2
    exit 2
  fi
  [ -s "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" ] || { echo "android release export: the keystore file is missing or empty (GODOT_ANDROID_KEYSTORE_RELEASE_PATH)" >&2; exit 2; }
fi

# Runs godot with its output filtered so that neither the key alias nor the password can appear in a log; keeps godot's exit status.
mask() {
  python3 -I -c '
import os, sys
secrets = [os.environ.get(k, "") for k in ("GODOT_ANDROID_KEYSTORE_RELEASE_USER", "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD", "GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD")]
secrets = [s for s in secrets if len(s) >= 4]
for line in sys.stdin:
    for s in secrets:
        line = line.replace(s, "***")
    sys.stdout.write(line)
'
}
run_export() {  # preset, out
  "$GODOT_BIN" --headless --path . "--export-$mode" "$1" "$2" 2>&1 | mask
  return "${PIPESTATUS[0]}"
}

mkdir -p "$(dirname "$out")"
{ "$GODOT_BIN" --headless --path . --import 2>&1 | mask; } || true   # masked too: project scripts run in this process with the signing variables set
run_export "$preset" "$out"
test -s "$out" || { echo "export produced no file: $out" >&2; exit 1; }

# The Antonio font travels with its copyright notice and the full OFL 1.1 text: packed in the executable (include_filter of the
# presets, proved by scripts/check_font_license.py) and, on desktop, also as readable files next to it.
if [ "$platform" != android ]; then
  mkdir -p "$(dirname "$out")/licenses"
  cp ui/themes/tng/fonts/OFL.txt "$(dirname "$out")/licenses/Antonio-OFL.txt"
  cp ui/themes/tng/fonts/FONT-NOTICE.txt "$(dirname "$out")/licenses/Antonio-NOTICE.txt"
fi

if [ "$platform" = android ] && [ "$mode" = release ]; then
  scripts/install_android_build_template.sh
  aab="build/android/enterprise-sim2-release.aab"
  run_export "Android Release AAB" "$aab"
  test -s "$aab" || { echo "export produced no file: $aab" >&2; exit 1; }
fi

#!/usr/bin/env bash
# Installs the Android Gradle build template (needed only for the .aab, ENG-GODOT-004) into android/build, from the export templates of the pinned
# Godot version, as the editor's "Install Android Build Template" does: unzip android_source.zip and write android/.build_version.
# Idempotent. android/ is git-ignored (generated). Usage: scripts/install_android_build_template.sh
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cd "$REPO_ROOT"
ver="${GODOT_VERSION}.stable"
zip="$TEMPLATES_DIR/android_source.zip"
[ -s "$zip" ] || { echo "missing $zip: run scripts/install_godot.sh first" >&2; exit 1; }
if [ -f android/.build_version ] && [ "$(cat android/.build_version)" = "$ver" ] && [ -f android/build/gradlew ]; then
  echo "android build template $ver already installed"
  exit 0
fi
rm -rf android/build
mkdir -p android/build
unzip -q "$zip" -d android/build
printf '%s' "$ver" > android/.build_version
touch android/build/.gdignore
test -f android/build/gradlew
echo "android build template $ver installed in android/build"

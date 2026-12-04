#!/usr/bin/env bash
# Installs the Android Gradle build template (needed only for the .aab, ENG-GODOT-004) into android/build, from the export templates of the pinned
# Godot version, as the editor's "Install Android Build Template" does: unzip android_source.zip and write android/.build_version.
# Idempotent. android/ is git-ignored (generated). Usage: scripts/install_android_build_template.sh
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cd "$REPO_ROOT"
ver="${GODOT_VERSION}.stable"
zip="$TEMPLATES_DIR/android_source.zip"
if [ ! -s "$zip" ]; then
  # install_godot.sh keeps only the non-Gradle templates, so fetch the templates package again (verified against the SHA512 pinned in
  # scripts/pins.env, as install_godot.sh does) and take android_source.zip out of it.
  tpz="Godot_v${GODOT_RELEASE_TAG}_export_templates.tpz"
  dl="$GODOT_HOME/download"
  mkdir -p "$dl" "$TEMPLATES_DIR"
  if ! echo "$GODOT_TEMPLATES_SHA512  $dl/$tpz" | sha512sum -c --status - 2>/dev/null; then
    echo "downloading $tpz"
    curl --proto '=https' --tlsv1.2 -fSL --retry 3 -o "$dl/$tpz" "$GODOT_BASE_URL/$tpz"
  fi
  echo "$GODOT_TEMPLATES_SHA512  $dl/$tpz" | sha512sum -c -
  unzip -oqj "$dl/$tpz" templates/android_source.zip -d "$TEMPLATES_DIR"
fi
[ -s "$zip" ] || { echo "missing $zip" >&2; exit 1; }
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
# Supply chain: the wrapper verifies the Gradle distribution against a pinned checksum, and the mutable snapshot repository (not needed for a stable
# Godot release) is removed from the Gradle build files. Dependencies from Maven Central and Google are not covered by a verification file.
props="android/build/gradle/wrapper/gradle-wrapper.properties"
grep -q "gradle-8.11.1-bin.zip" "$props" || { echo "unexpected Gradle version in $props: update GRADLE_DISTRIBUTION_SHA256 in scripts/pins.env" >&2; exit 1; }
grep -q '^distributionSha256Sum=' "$props" || printf 'distributionSha256Sum=%s\n' "$GRADLE_DISTRIBUTION_SHA256" >> "$props"
sed -i '/central.sonatype.com\/repository\/maven-snapshots/d' android/build/build.gradle android/build/settings.gradle
echo "android build template $ver installed in android/build"

#!/usr/bin/env bash
# Preflight of the signed Android release (run before any download or export): says exactly which signing input is missing
# or unusable, without ever printing a value. Reads KEYSTORE_B64 (the keystore file, base64), GODOT_ANDROID_KEYSTORE_RELEASE_USER
# (key alias) and GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD from the environment; in CI they are the secrets
# ANDROID_RELEASE_KEYSTORE_BASE64, ANDROID_RELEASE_KEYSTORE_USER and ANDROID_RELEASE_KEYSTORE_PASSWORD of the "release" environment.
# Checks: all three set and non-empty, the keystore decodes, opens with the password and holds the alias.
# Exit 0 ready, 2 not ready.
set -euo pipefail
set +x
umask 077
where="Settings > Environments > release > Environment secrets (or repository secrets)"
fail() {  # $1 title, $2 detail
  if [ "${GITHUB_ACTIONS:-}" = true ]; then echo "::error title=Android release signing::$1. $2"; else echo "android release signing: $1. $2" >&2; fi
  exit 2
}
problems=()
[ -n "${KEYSTORE_B64:-}" ] || problems+=("ANDROID_RELEASE_KEYSTORE_BASE64 (the keystore file, base64 encoded)")
[ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-}" ] || problems+=("ANDROID_RELEASE_KEYSTORE_USER (the key alias)")
[ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ] || problems+=("ANDROID_RELEASE_KEYSTORE_PASSWORD")
if [ "${#problems[@]}" -gt 0 ]; then
  list="$(printf '%s; ' "${problems[@]}")"
  fail "these secrets are empty or not set: ${list%; }" "A repo admin must add them under $where; the job reads them from the \"release\" environment, so a secret stored only in another environment is empty here. Nothing was exported."
fi
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
if ! printf '%s' "$KEYSTORE_B64" | base64 -d > "$tmp/ks" 2>/dev/null || [ ! -s "$tmp/ks" ]; then
  fail "ANDROID_RELEASE_KEYSTORE_BASE64 is not valid base64" "Store the keystore as one line: base64 -w0 release.keystore. Nothing was exported."
fi
export KS_PW="$GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD" KS_ALIAS="$GODOT_ANDROID_KEYSTORE_RELEASE_USER"
if ! keytool -list -keystore "$tmp/ks" -storepass:env KS_PW >"$tmp/list" 2>&1; then
  fail "the keystore does not open with ANDROID_RELEASE_KEYSTORE_PASSWORD" "Check the password and that the secret holds the keystore file itself (JKS or PKCS12). Nothing was exported."
fi
if ! keytool -list -keystore "$tmp/ks" -storepass:env KS_PW -alias "$KS_ALIAS" >/dev/null 2>&1; then
  fail "the keystore has no key with the alias in ANDROID_RELEASE_KEYSTORE_USER" "The aliases it holds: $(sed -n 's/^\([^,]*\), .*\(PrivateKeyEntry\|trustedCertEntry\).*/\1 (\2)/p' "$tmp/list" | tr '\n' ' ')"
fi
echo "android release signing: ready (keystore opens, alias present)"

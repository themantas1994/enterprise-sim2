#!/usr/bin/env bash
# Proves that the two data/purity checks really fail on bad input (and pass on good input).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
mkdir -p "$t/sim" "$t/ships"
printf 'extends RefCounted\nvar x := 1\n' > "$t/sim/ok.gd"
scripts/check_sim_purity.sh "$t/sim" >/dev/null
for bad in 'var c: Control' 'var t = Time.get_ticks_msec()' 'var n = get_tree()' 'var i = Input.is_key_pressed(1)' 'var r = randi()'; do
  printf 'extends RefCounted\n%s\n' "$bad" > "$t/sim/bad.gd"
  if scripts/check_sim_purity.sh "$t/sim" >/dev/null 2>&1; then echo "purity check missed: $bad" >&2; exit 1; fi
done
printf 'extends Node\n' > "$t/sim/bad.gd"
if scripts/check_sim_purity.sh "$t/sim" >/dev/null 2>&1; then echo "purity check missed extends Node" >&2; exit 1; fi
printf 'extends RefCounted\nvar r := RandomNumberGenerator.new()\nfunc f(): return r.randi()\n' > "$t/sim/bad.gd"
scripts/check_sim_purity.sh "$t/sim" >/dev/null   # seeded rng.randi() is allowed

echo '{"a": {"value": 1, "source": "D-X-001"}}' > "$t/ships/ok.json"
python3 -I scripts/check_ship_sources.py "$t/ships" - >/dev/null
echo '{"a": {"value": 1}}' > "$t/ships/bad.json"
if python3 -I scripts/check_ship_sources.py "$t/ships" - >/dev/null 2>&1; then echo "ship check missed missing source" >&2; exit 1; fi
echo '{"a": [{"value": 1, "source": ""}]}' > "$t/ships/bad.json"
if python3 -I scripts/check_ship_sources.py "$t/ships" - >/dev/null 2>&1; then echo "ship check missed empty source" >&2; exit 1; fi
printf '| id | v |\n|---|---|\n| D-X-001 | a | u | m | s | sec | by | 2026-11-28 | verified |\n| D-X-002 | a | u | m | s | sec | by | 2026-11-28 | unverified |\n| D-X-003 | a | u | m | s | sec | by | 2026-11-28 | estimate |\n| ENG-X-001 | a | u | m | s | sec | by | 2026-11-28 | verified |\n' > "$t/ledger.md"
echo '{"a": {"value": 1, "source": "D-X-001"}, "b": {"value": 2, "source": "D-X-001, estimate"}}' > "$t/ships/ok.json"
rm -f "$t/ships/bad.json"
python3 -I scripts/check_ship_sources.py "$t/ships" "$t/ledger.md" >/dev/null
echo '{"a": {"value": 1, "source": "D-X-999"}}' > "$t/ships/bad.json"
if python3 -I scripts/check_ship_sources.py "$t/ships" "$t/ledger.md" >/dev/null 2>&1; then echo "ship check missed unknown ledger id" >&2; exit 1; fi
echo '{"a": {"value": 1, "source": "D-X-001, D-X-002"}}' > "$t/ships/bad.json"
if python3 -I scripts/check_ship_sources.py "$t/ships" "$t/ledger.md" >/dev/null 2>&1; then echo "ship check missed unverified ledger id" >&2; exit 1; fi
echo '{"a": {"value": 1, "source": "D-X-003"}}' > "$t/ships/bad.json"
if python3 -I scripts/check_ship_sources.py "$t/ships" "$t/ledger.md" >/dev/null 2>&1; then echo "ship check missed an estimate row cited by id" >&2; exit 1; fi
echo '{"a": {"value": 1, "source": "ENG-X-001"}}' > "$t/ships/ok.json"; rm -f "$t/ships/bad.json"
python3 -I scripts/check_ship_sources.py "$t/ships" "$t/ledger.md" >/dev/null
if python3 -I scripts/check_ship_sources.py "$t/ships" "$t/nope.md" >/dev/null 2>&1; then echo "ship check missed a missing ledger" >&2; exit 1; fi
# provenance: bare numbers and malformed citations fail, structural fields stay bare (also with the ledger check skipped)
must_fail() {  # $1 label, $2 ship json
  echo "$2" > "$t/ships/bad.json"
  if python3 -I scripts/check_ship_sources.py "$t/ships" - >/dev/null 2>&1; then echo "ship check missed: $1" >&2; exit 1; fi
  rm -f "$t/ships/bad.json"
}
must_fail "a bare number" '{"a": 5}'
must_fail "a bare float in a section entry" '{"consumers": [{"id": "c", "demand": 4.5, "priority": {"value": 1, "source": "estimate"}}]}'
must_fail "bare numbers in a list" '{"a": [1, 2]}'
must_fail "a citation of only a comma" '{"a": {"value": 1, "source": ","}}'
must_fail "a citation of commas and spaces" '{"a": {"value": 1, "source": " , ,"}}'
must_fail "an empty item between ids" '{"a": {"value": 1, "source": "D-X-001,,estimate"}}'
must_fail "a trailing comma" '{"a": {"value": 1, "source": "D-X-001,"}}'
must_fail "a token that is not a ledger id" '{"a": {"value": 1, "source": "ID-1"}}'
must_fail "an estimate in other words" '{"a": {"value": 1, "source": "guess"}}'
echo '{"name": "S", "registry": "R-1", "ambient": {"value": 20, "source": "estimate"}, "producers": [{"id": "p", "reactor": true, "state": "cold", "max_output": {"value": 5, "source": "D-X-001, estimate"}}], "conduits": [{"id": "c", "from": "p", "to": "q", "capacity": {"value": 1, "source": "D-X-001"}}], "panels": {"msd": {"title": "T", "components": ["p"]}}, "systems": {"s": {"curve": {"value": [[0, 1], [1, 2]], "source": "estimate"}}}}' > "$t/ships/ok.json"
python3 -I scripts/check_ship_sources.py "$t/ships" - >/dev/null   # structural strings, ids, flags and values holding lists pass
python3 -I scripts/check_ship_sources.py ships >/dev/null          # the real ship file
# CI test runner: an empty, missing or incomplete GdUnit report must fail, a failing test must keep failing
rep="$t/reports"; mkdir -p "$rep/report_1"
want=$(grep -cE '^\s*func test_' tests/test_smoke.gd)
suite() {  # $1 case count, $2 extra attribute for the first case
  { echo '<testsuites>'; echo '<testsuite name="test_smoke">'
    for i in $(seq 1 "$1"); do
      n=$(grep -E '^\s*func test_' tests/test_smoke.gd | sed -n "${i}p" | sed -E 's/^\s*func (test_[A-Za-z0-9_]+).*/\1/')
      if [ "$i" = 1 ] && [ -n "${2:-}" ]; then echo "<testcase name=\"$n\"><$2/></testcase>"; else echo "<testcase name=\"$n\"/>"; fi
    done; echo '</testsuite></testsuites>'; } > "$rep/report_1/results.xml"
}
report_ok() { python3 -I scripts/check_test_report.py "$rep" res://tests/test_smoke.gd >/dev/null 2>&1; }
suite "$want"; report_ok || { echo "test report check rejected a complete report" >&2; exit 1; }
suite 0; if report_ok; then echo "test report check accepted a report with no case" >&2; exit 1; fi
if [ "$want" -gt 1 ]; then suite $((want - 1)); if report_ok; then echo "test report check accepted a missing case" >&2; exit 1; fi; fi
suite "$want" failure; if report_ok; then echo "test report check accepted a failing case" >&2; exit 1; fi
suite "$want" skipped; if report_ok; then echo "test report check accepted a skipped case" >&2; exit 1; fi
echo '<testsuites><testsuite name="test_other"><testcase name="test_x"/></testsuite></testsuites>' > "$rep/report_1/results.xml"
if report_ok; then echo "test report check accepted another suite" >&2; exit 1; fi
rm -rf "$rep/report_1"; if report_ok; then echo "test report check accepted a missing report" >&2; exit 1; fi
if python3 -I scripts/check_test_report.py "$rep" res://tests/no_such_dir_xyz >/dev/null 2>&1; then echo "test report check accepted an unknown path" >&2; exit 1; fi

# scripts/run_tests.sh end to end with a fake Godot: zero discovered cases fail, a failing test fails, a full pass passes
fake="$t/godot-home"; mkdir -p "$fake/bin"
cat > "$fake/bin/godot" <<'FAKE'
#!/usr/bin/env python3
import os, re, sys
if "--import" in sys.argv:
    sys.exit(0)
mode = os.environ["FAKE_MODE"]
names = re.findall(r"^\s*func (test_\w+)", open("tests/test_smoke.gd").read(), re.M)
if mode == "empty":
    names = []
os.makedirs("build/reports/report_1", exist_ok=True)
bad = "<failure message='x'/>" if mode == "fail" else ""
open("build/reports/report_1/results.xml", "w").write(
    "<testsuites><testsuite name='test_smoke'>" + "".join(f"<testcase name='{n}'>{bad}</testcase>" for n in names) + "</testsuite></testsuites>")
sys.exit(100 if mode == "fail" else 0)
FAKE
chmod +x "$fake/bin/godot"
run_tests() { GODOT_HOME="$fake" FAKE_MODE="$1" scripts/run_tests.sh res://tests/test_smoke.gd >/dev/null 2>&1; }
run_tests pass || { echo "run_tests.sh failed a complete passing run" >&2; exit 1; }
if run_tests empty; then echo "run_tests.sh passed a run that discovered no case" >&2; exit 1; fi
if run_tests fail; then echo "run_tests.sh hid a failing test" >&2; exit 1; fi
# the Antonio notice and the full OFL text must be inside an artifact (also inside a zip entry); anything less fails
fonts=ui/themes/tng/fonts
cat "$fonts/OFL.txt" "$fonts/FONT-NOTICE.txt" > "$t/with.bin"
python3 -I scripts/check_font_license.py "$t/with.bin" >/dev/null
head -c 500 "$fonts/OFL.txt" > "$t/partial.bin"
if python3 -I scripts/check_font_license.py "$t/partial.bin" >/dev/null 2>&1; then echo "font check accepted a partial licence" >&2; exit 1; fi
python3 -I -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED); z.writestr("assets/game.pck", open(sys.argv[2], "rb").read() + open(sys.argv[3], "rb").read())' "$t/ok.apk" "$fonts/OFL.txt" "$fonts/FONT-NOTICE.txt"
python3 -I scripts/check_font_license.py "$t/ok.apk" >/dev/null
python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED).writestr("assets/game.pck", b"no licence")' "$t/bad.apk"
if python3 -I scripts/check_font_license.py "$t/bad.apk" >/dev/null 2>&1; then echo "font check accepted an apk without the licence" >&2; exit 1; fi

# release signing preflight: names what is missing, accepts a good keystore (temporary one, never stored)
if command -v keytool >/dev/null; then
  export KS_PW="selftest-$RANDOM$RANDOM"
  keytool -genkeypair -keystore "$t/rel.keystore" -alias relkey -keyalg RSA -keysize 2048 -validity 2 -storepass:env KS_PW -keypass:env KS_PW -dname "CN=Selftest" >/dev/null 2>&1
  good="$(base64 -w0 "$t/rel.keystore")"
  signing() { env KEYSTORE_B64="$1" GODOT_ANDROID_KEYSTORE_RELEASE_USER="$2" GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$3" scripts/check_release_signing.sh; }
  signing "$good" relkey "$KS_PW" >/dev/null 2>&1 || { echo "signing preflight rejected a good keystore" >&2; exit 1; }
  for bad in "|relkey|$KS_PW" "$good||$KS_PW" "$good|relkey|" "$good|nokey|$KS_PW" "$good|relkey|wrong" "not base64!|relkey|$KS_PW"; do
    IFS='|' read -r b u p <<< "$bad"
    if signing "$b" "$u" "$p" >/dev/null 2>&1; then echo "signing preflight accepted: ${bad//$KS_PW/***}" >&2; exit 1; fi
  done
  out="$(signing "" "" "" 2>&1 || true)"
  for name in ANDROID_RELEASE_KEYSTORE_BASE64 ANDROID_RELEASE_KEYSTORE_USER ANDROID_RELEASE_KEYSTORE_PASSWORD; do
    printf '%s' "$out" | grep -q "$name" || { echo "signing preflight does not name $name" >&2; exit 1; }
  done
  unset KS_PW
fi
echo "selftest: OK"

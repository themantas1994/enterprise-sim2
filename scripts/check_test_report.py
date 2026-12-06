#!/usr/bin/env python3
"""Fails unless a GdUnit4 run left a valid JUnit report that holds exactly the test cases the run was asked for.

GdUnit exits 0 when it discovers no test (a wrong path, a script that does not parse), so the exit status alone proves
nothing. Usage: python3 -I scripts/check_test_report.py <reports dir> <res://path | path>...
Each path is a test file or a directory (searched for test_*.gd). Expected: every `func test_` of those files runs once,
each file reports as a suite of its own, and none fails, errors or is skipped. Exit 0 ok, 1 on any problem.
"""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

FUNC = re.compile(r"^\s*func (test_\w+)\s*\(", re.M)


def expected(paths):
    """{suite name: set of test function names} for the given files and directories."""
    out = {}
    for p in paths:
        p = Path(p[len("res://"):] if p.startswith("res://") else p)
        files = sorted(p.rglob("test_*.gd")) if p.is_dir() else [p]
        if not files:
            raise SystemExit(f"no test files under {p}")
        for f in files:
            if not f.is_file():
                raise SystemExit(f"no such test file: {f}")
            out[f.stem] = set(FUNC.findall(f.read_text(encoding="utf-8")))
    return out


def problems(reports, paths):
    want = expected(paths)
    xmls = sorted(Path(reports).glob("report_*/results.xml"), key=lambda x: int(re.search(r"report_(\d+)", str(x)).group(1)))
    if not xmls:
        return [f"no report_*/results.xml in {reports}: the run produced no report"]
    try:
        root = ET.parse(xmls[-1]).getroot()
    except ET.ParseError as e:
        return [f"{xmls[-1]} is not valid XML ({e})"]
    errs = []
    got = {}
    for suite in root.iter("testsuite"):
        cases = suite.findall("testcase")
        got[suite.get("name")] = {c.get("name") for c in cases}
        for c in cases:
            bad = [k for k in ("failure", "error", "skipped") if c.find(k) is not None]
            if bad:
                errs.append(f"{suite.get('name')}.{c.get('name')}: {', '.join(bad)}")
    total = sum(len(v) for v in got.values())
    if total == 0:
        errs.append("the report holds no test case: nothing was discovered or run")
    for name, funcs in want.items():
        if name not in got:
            errs.append(f"suite {name} is missing from the report")
        else:
            for f in sorted(funcs - got[name]):
                errs.append(f"{name}.{f} did not run")
            for f in sorted(got[name] - funcs):
                errs.append(f"{name}.{f} ran but is not a test function of the file")
    for name in sorted(set(got) - set(want)):
        errs.append(f"suite {name} ran but was not asked for")
    if not errs:
        print(f"test report: OK ({total} cases in {len(got)} suites, {xmls[-1]})")
    return errs


def main() -> int:
    if len(sys.argv) < 3:
        print(__doc__, file=sys.stderr)
        return 2
    errs = problems(sys.argv[1], sys.argv[2:])
    for e in errs:
        print("FAIL:", e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main())

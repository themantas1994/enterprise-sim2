#!/usr/bin/env python3
"""Builds the replica specification PDF of the whole simulator from the repository (build/spec/).

Everything that can be generated is generated from the real files, so the document cannot drift from the code:
ship data tables, per-system references (header docs, persisted variables, commands, events, tunables, snapshot
section), scenarios, UI, tests, ledger, history, build and CI files, and the full source listings. Hand-written
chapters (guide, rebuild procedure) are in GUIDE below.

Usage: python3 -I scripts/make_spec_pdf.py [--quick]     (--quick renders only a few chapters, for a layout check)
Needs: python3 with `markdown`, `pypdf`, `reportlab`, `PIL`; node with `playwright` (Chromium). Output:
build/spec/Enterprise_Simulator_Replica_Spec.pdf
"""
import html
import json
import re
import subprocess
import sys
from pathlib import Path

import markdown as mdlib
from PIL import Image
from pypdf import PdfReader, PdfWriter
from reportlab.pdfgen import canvas

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "build" / "spec"
HTML = OUT / "html"
PDFS = OUT / "pdf"
IMG = OUT / "img"
QUICK = "--quick" in sys.argv
TITLE = "Enterprise Engineering Simulator 2: replica specification"

CSS = """
@page { size: A4; }
body { font-family: 'DejaVu Sans', 'Liberation Sans', Arial, sans-serif; font-size: 8.6pt; line-height: 1.32; color: #111; }
h1 { font-size: 17pt; margin: 0 0 2mm 0; border-bottom: 1.5px solid #234; padding-bottom: 1.5mm; color: #123; }
h2 { font-size: 12.5pt; margin: 5mm 0 1.5mm 0; color: #234; break-after: avoid; }
h3 { font-size: 10.5pt; margin: 4mm 0 1mm 0; color: #345; break-after: avoid; }
h4 { font-size: 9.4pt; margin: 3mm 0 1mm 0; break-after: avoid; }
.part { font-size: 8pt; color: #678; text-transform: uppercase; letter-spacing: .08em; margin-bottom: 1mm; }
table { border-collapse: collapse; width: 100%; margin: 1.5mm 0 3mm 0; font-size: 7.2pt; }
th, td { border: 0.5px solid #99a; padding: 1px 3px; vertical-align: top; text-align: left; overflow-wrap: anywhere; }
th { background: #dde4ee; }
tr { break-inside: avoid; }
code, pre { font-family: 'DejaVu Sans Mono', 'Liberation Mono', monospace; }
code { font-size: 7.6pt; background: #f1f3f6; padding: 0 1px; }
pre { font-size: 6.6pt; line-height: 1.22; white-space: pre-wrap; overflow-wrap: anywhere; margin: 1mm 0 3mm 0; background: #fafbfc; border: 0.5px solid #ccd; padding: 1.5mm; }
pre.code { background: #fff; border: none; padding: 0; }
.file { font-family: 'DejaVu Sans Mono', monospace; font-size: 8.4pt; background: #234; color: #fff; padding: 1mm 2mm; margin: 4mm 0 1mm 0; break-after: avoid; }
.note { background: #fff7e0; border-left: 3px solid #d9a400; padding: 1.5mm 3mm; margin: 2mm 0; }
img { max-width: 100%; }
figure { margin: 2mm 0; break-inside: avoid; } figcaption { font-size: 7pt; color: #556; }
.cover { text-align: center; margin-top: 55mm; } .cover h1 { font-size: 26pt; border: none; }
.small { font-size: 7pt; color: #556; }
"""

chapters = []  # {part, title, body, landscape}


def esc(s):
    return html.escape(str(s), quote=False)


def md(text):
    return mdlib.markdown(text, extensions=["tables", "fenced_code", "sane_lists"])


def read(p):
    return (REPO / p).read_text(encoding="utf-8", errors="replace")


def add(part, title, body, landscape=False):
    chapters.append({"part": part, "title": title, "body": body, "landscape": landscape})


def table(headers, rows, cls=""):
    out = ["<table%s><tr>%s</tr>" % (' class="%s"' % cls if cls else "", "".join("<th>%s</th>" % esc(h) for h in headers))]
    for r in rows:
        out.append("<tr>%s</tr>" % "".join("<td>%s</td>" % (c if isinstance(c, _Raw) else esc(c)) for c in r))
    out.append("</table>")
    return "".join(out)


class _Raw(str):
    pass


def listing(path, text=None):
    text = read(path) if text is None else text
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    w = len(str(len(lines)))
    body = "\n".join("%*d  %s" % (w, i + 1, esc(l)) for i, l in enumerate(lines))
    return '<div class="file">%s  (%d lines)</div><pre class="code">%s</pre>' % (esc(path), len(lines), body)


# ---------------------------------------------------------------------------------------------------------------
# GDScript extraction helpers
# ---------------------------------------------------------------------------------------------------------------

def gd_header(src):
    """First run of top-level '##' doc lines."""
    out = []
    started = False
    for l in src.split("\n"):
        if l.startswith("##"):
            started = True
            out.append(l[2:].strip())
        elif started:
            break
    return out


def gd_func(src, name):
    """Source text of a top-level function (with its leading doc comments), or ''."""
    lines = src.split("\n")
    for i, l in enumerate(lines):
        if re.match(r"(static )?func %s\(" % re.escape(name), l):
            j = i + 1
            while j < len(lines) and (lines[j].startswith(("\t", " ")) or lines[j].strip() == ""):
                j += 1
            k = i
            while k > 0 and lines[k - 1].startswith("##"):
                k -= 1
            return "\n".join(lines[k:j]).rstrip()
    return ""


def gd_vars(src):
    rows = []
    for l in src.split("\n"):
        m = re.match(r"^(?:@export )?var (\w+)\s*(?::\s*([\w\[\], .]+?))?\s*(?::?=\s*(.+?))?\s*(?:#\s*(.*))?$", l)
        if m:
            rows.append((m.group(1), m.group(2) or "", (m.group(3) or "").strip(), m.group(4) or ""))
    return rows


def gd_consts(src):
    rows = []
    lines = src.split("\n")
    for i, l in enumerate(lines):
        m = re.match(r"^const (\w+)\s*(?::\s*[\w\[\]]+)?\s*:?=\s*(.*)$", l)
        if m:
            val = m.group(2)
            j = i
            depth = val.count("[") + val.count("{") + val.count("(") - val.count("]") - val.count("}") - val.count(")")
            while depth > 0 and j + 1 < len(lines):
                j += 1
                val += " " + lines[j].strip()
                depth += lines[j].count("[") + lines[j].count("{") + lines[j].count("(") - lines[j].count("]") - lines[j].count("}") - lines[j].count(")")
            rows.append((m.group(1), val[:400]))
    return rows


def tunes_used(src):
    return sorted(set(re.findall(r'tune\("(\w+)",\s*"(\w+)"\)', src)))


def events_used(src):
    return sorted(set(re.findall(r'event\("(\w+)"', src)))


def commands_handled(src):
    body = gd_func(src, "handle")
    cmds = set(re.findall(r'type\s*(?:==|!=)\s*"(\w+)"', body))
    for grp in re.findall(r'type\s+(?:not\s+)?in\s*\[([^\]]*)\]', body):
        cmds |= set(re.findall(r'"(\w+)"', grp))
    for l in body.split("\n"):
        m = re.match(r'^\t\t"(\w+)"(?:\s*,\s*"(\w+)")*\s*:', l)
        if m:
            cmds |= set(re.findall(r'"(\w+)"', l.split(":")[0]))
    return sorted(cmds)


# ---------------------------------------------------------------------------------------------------------------
# Ship data
# ---------------------------------------------------------------------------------------------------------------

SHIP = json.loads(read("ships/1701d.json"))


def vcell(v):
    if isinstance(v, dict) and "value" in v:
        src = v.get("source", "")
        return json.dumps(v["value"], ensure_ascii=False) + ("  [%s]" % src if src else "")
    if isinstance(v, (dict, list)):
        return json.dumps(v, ensure_ascii=False)
    return str(v)


def list_table(items, first=("id", "name")):
    keys = []
    for it in items:
        for k in it:
            if k not in keys:
                keys.append(k)
    keys = [k for k in first if k in keys] + [k for k in keys if k not in first]
    return table(keys, [[vcell(it.get(k, "")) for k in keys] for it in items])


def build_data_chapters():
    P = "Part 3: Ship data (ships/1701d.json)"
    meta = [(k, vcell(SHIP[k])) for k in ("name", "registry", "class", "power_unit", "alert", "mode", "ambient")]
    add(P, "3.1 Ship file overview", md("""
The ship is one JSON file, `ships/1701d.json`, read by `ShipData`/`ShipLoader` (see Part 2). **Every value that is a number
the simulation depends on is an object `{"value", "source", "reason"?}`**: `source` is a ledger id from `docs/sources.md`
(a *verified* row) or the word `estimate` with a one-line `reason`. `scripts/check_ship_sources.py` enforces this.
Counts: %d producers, %d stores, %d conduits, %d consumers, %d junctions, %d panels, %d system tunable groups.
The complete raw file is reproduced in Appendix C; the tables in this part show the same data field by field.
""" % (len(SHIP["producers"]), len(SHIP["stores"]), len(SHIP["conduits"]), len(SHIP["consumers"]), len(SHIP["junctions"]), len(SHIP["panels"]), len(SHIP["systems"])))
        + table(["field", "value"], meta) + "<h3>Notes</h3>" + md(SHIP["notes"]["text"]) + "<h3>Documented simplifications</h3>"
        + md("\n".join("- " + s for s in SHIP["notes"]["documented_simplifications"]) if isinstance(SHIP["notes"]["documented_simplifications"], list) else str(SHIP["notes"]["documented_simplifications"])))
    add(P, "3.2 Producers (reactors)", "<p>Reactors follow the finite-state machine of Part 2 (`ReactorFsm`). Field meanings: `max_output` hard cap, `rated` limit above which output is overload, `output` start setpoint, `breach_ticks` countdown from containment failure to breach, `heat_threshold`, `critical_temp`, `critical_integrity`, `breach_damage`, `cooling` (per tick), `overload_heat` (per unit of load above 1).</p>" + list_table(SHIP["producers"]), landscape=True)
    add(P, "3.3 Stores", list_table(SHIP["stores"]))
    add(P, "3.4 Conduits (45)", "<p>Power conduits connect nodes: `from`/`to` are component ids, `capacity` and `rated` in MW, `loss` is the fractional loss per conduit, `ledger` the source row.</p>" + list_table(SHIP["conduits"]), landscape=True)
    add(P, "3.5 Consumers (33)", "<p>`demand` in MW at full service, `priority` is an integer where a LOWER number is MORE important (served first).</p>" + list_table(SHIP["consumers"]))
    add(P, "3.6 Junctions (188)", "<p>Junctions are passive nodes (EPS nodes, injectors, coils, pods, tanks, zones, latches, shields, sensors ...). Extra fields describe the physical item (counts, sizes) and are used by the systems that own them.</p>" + list_table(SHIP["junctions"]), landscape=True)
    rows = [[pid, v["title"], ", ".join(v["components"])] for pid, v in SHIP["panels"].items()]
    add(P, "3.7 Panel to component map", "<p>Each UI panel reads exactly the components listed here (plus the `ship` snapshot sections). Ids are listed in panel order.</p>" + table(["panel id", "title", "components"], rows), landscape=True)
    for gname, g in SHIP["systems"].items():
        rows = []
        for k, v in g.items():
            if isinstance(v, dict) and "value" in v:
                rows.append([k, json.dumps(v["value"], ensure_ascii=False), v.get("source", ""), v.get("reason", "")])
            else:
                rows.append([k, json.dumps(v, ensure_ascii=False), "", ""])
        add(P, "3.8 Tunables: %s" % gname, table(["key", "value", "source", "reason"], rows), landscape=True)


# ---------------------------------------------------------------------------------------------------------------
# Systems, scenarios
# ---------------------------------------------------------------------------------------------------------------

def tune_value(g, k):
    v = SHIP["systems"].get(g, {}).get(k)
    if isinstance(v, dict) and "value" in v:
        return json.dumps(v["value"], ensure_ascii=False), v.get("source", ""), v.get("reason", "")
    return json.dumps(v), "", ""


def system_chapter(path, part):
    src = read(path)
    name = Path(path).stem
    h = gd_header(src)
    body = ["<h3>Purpose and rules (from the file's header comment)</h3>", md("\n".join(h)) if h else "<p>(no header comment)</p>"]
    cmds = commands_handled(src)
    if cmds:
        body.append("<h3>Commands handled</h3><p>" + ", ".join("<code>%s</code>" % esc(c) for c in cmds) + "</p>")
    v = gd_vars(src)
    if v:
        body.append("<h3>Persisted state (every script variable is saved and loaded; a changed shape rejects older saves)</h3>")
        body.append(table(["variable", "type", "default", "comment"], [list(r) for r in v]))
    cs = gd_consts(src)
    if cs:
        body.append("<h3>Constants</h3>" + table(["name", "value"], [list(r) for r in cs]))
    ev = events_used(src)
    if ev:
        body.append("<h3>Events emitted</h3><p>" + ", ".join("<code>%s</code>" % e for e in ev) + "</p>")
    tn = tunes_used(src)
    if tn:
        rows = []
        for g, k in tn:
            val, source, reason = tune_value(g, k)
            rows.append(["%s.%s" % (g, k), val, source, reason])
        body.append("<h3>Tunables read (ship file, systems group)</h3>" + table(["tunable", "value", "source", "reason"], rows))
    for fn in ("section", "sections"):
        f = gd_func(src, fn)
        if f:
            body.append("<h3>Snapshot section (function %s): the exact shape published to the UI</h3><pre>%s</pre>" % (fn, esc(f)))
    body.append("<p class='small'>Full source: Appendix A, %s.</p>" % esc(path))
    add(part, "%s (%s)" % (name, path), "".join(body), landscape=False)


def build_system_chapters():
    P = "Part 4: Systems reference"
    files = sorted((REPO / "sim/systems").glob("*.gd"))
    order = ["ship_runtime", "ship_system", "ship_data"] + [f.stem for f in files if f.stem not in ("ship_runtime", "ship_system", "ship_data")]
    for stem in order:
        system_chapter("sim/systems/%s.gd" % stem, P)


def build_catalogues():
    """Aggregated command and event catalogues, so a command or event can be found without knowing the system."""
    P = "Part 4: Systems reference"
    cmds, evs = {}, {}
    for f in sorted((REPO / "sim").rglob("*.gd")):
        src = f.read_text(encoding="utf-8")
        rel = str(f.relative_to(REPO))
        for c in commands_handled(src):
            cmds.setdefault(c, []).append(rel)
        for m in re.finditer(r'event\("(\w+)"(?:,\s*(\{[^\n]*\}))?', src):
            evs.setdefault(m.group(1), []).append((rel, m.group(2) or ""))
    core = ["set_allocation", "set_demand", "set_priority", "set_output", "damage", "repair", "cut_conduit", "restore_conduit", "add_heat", "reactor_start", "reactor_online", "reactor_shutdown", "reactor_eject"]
    rows = [[c, ", ".join(v)] for c, v in sorted(cmds.items())] + [[c + "  (core sim command)", "sim/core/sim.gd"] for c in core]
    add(P, "4.0a Command catalogue (every command and where it is handled)", "<p>All commands go through <code>ShipRuntime.send(cmd)</code> (validated, never coerced). Fields and rules are in the chapter of the handling system; the generic component commands are described in the header of <code>sim/core/sim.gd</code> (Part 2).</p>" + table(["command", "handled in"], rows))
    rows = [[k, ", ".join(sorted({a for a, _ in v})), _Raw("<br>".join(esc(b) for _, b in v[:3] if b))] for k, v in sorted(evs.items())]
    add(P, "4.0b Event catalogue (log and ship events with their first payloads)", "<p>Events are appended to the ship event list and the engineering log (<code>ShipRuntime.event</code>); the UI engineering log and the scenarios read them.</p>" + table(["event kind", "emitted in", "payload fields (as written in code)"], rows), landscape=True)


def build_tokens():
    P = "Part 6: User interface"
    for p, t in (("ui/themes/tng/tng_tokens.gd", "6.4 Theme tokens (colours, sizes, spacing)"), ("ui/ui_scale.gd", "6.5 Scale and layout constants")):
        src = read(p)
        h = gd_header(src)
        add(P, t, (md("\n".join(h)) if h else "") + table(["constant", "value"], [list(r) for r in gd_consts(src)]) + "<p class='small'>Full source: Appendix A, %s.</p>" % p, landscape=True)


def build_scenarios():
    P = "Part 5: Scenarios and free play"
    ids = re.findall(r'"(\w+)"', gd_func(read("sim/scenarios/scenario_registry.gd"), "ids"))
    add(P, "5.1 Scenario framework and list", md("""
Scenarios are objects derived from `ScenarioBase`; `ScenarioRegistry.ids()` lists them and `create(id)` builds one. A scenario
sets up faults and a goal, `step`s once per tick against the runtime, and returns a result (`running`, `won`, `lost`) with a
reason. Their numbers live in the ship file under the group of the same name (Part 3.8). Scenario ids (%d): %s.
""" % (len(ids), ", ".join("`%s`" % i for i in ids))))
    for p in ["sim/scenarios/scenario_base.gd", "sim/scenarios/scenario_registry.gd"] + ["sim/scenarios/scenario_%s.gd" % i for i in ids]:
        src = read(p)
        h = gd_header(src)
        tn = tunes_used(src)
        grp = Path(p).stem.replace("scenario_", "")
        body = md("\n".join(h)) if h else ""
        g = SHIP["systems"].get(grp)
        if g:
            rows = []
            for k, v in g.items():
                rows.append([k, json.dumps(v["value"] if isinstance(v, dict) and "value" in v else v, ensure_ascii=False), (v or {}).get("source", "") if isinstance(v, dict) else "", (v or {}).get("reason", "") if isinstance(v, dict) else ""])
            body += "<h3>Tunables (ship file, group %s)</h3>" % grp + table(["key", "value", "source", "reason"], rows)
        body += listing(p)
        add(P, "5.x %s" % p, body)


def build_tests_inventory():
    P = "Part 8: Tests and acceptance"
    rows = []
    total = 0
    for p in sorted((REPO / "tests").rglob("test_*.gd")):
        src = p.read_text(encoding="utf-8")
        fns = re.findall(r"^func (test_\w+)\(", src, flags=re.M)
        total += len(fns)
        rel = str(p.relative_to(REPO))
        rows.append([rel, str(len(fns)), _Raw("<br>".join(esc(f) for f in fns))])
    intro = md("""
The suite is GdUnit4 v6 (run headless by `scripts/run_tests.sh`; CI and `scripts/run_tests_parallel.sh` run the three shards of
`scripts/test_shards.sh`). **%d test functions in %d files**; the acceptance criterion for a replica is that every one of them passes
(the parallel runner fails unless the number of cases run equals the number of `func test_` definitions). Test files and their cases:
the exact assertions are in Appendix D. The helper layers are `tests/systems/ship_helpers.gd` (build a runtime, step it, send commands),
`tests/ui/fake_runtime.gd` and `tests/ui/ui_fixtures.gd`, `tests/ui/phase6_fixtures.gd` (a fake runtime with fixed snapshots for panel tests).
""" % (total, len(rows)))
    add(P, "8.1 Test inventory (all test functions)", intro + table(["file", "cases", "test functions"], rows), landscape=True)


# ---------------------------------------------------------------------------------------------------------------
# Markdown documents, ledger
# ---------------------------------------------------------------------------------------------------------------

def md_file(path, part, title, landscape=False):
    add(part, title, md(read(path)), landscape=landscape)


def build_docs():
    md_file("README.md", "Part 1: Product and architecture", "1.1 README", False)
    md_file("docs/PLAN.md", "Part 1: Product and architecture", "1.2 Plan (scope, source of truth, milestones)", True)
    for p in sorted((REPO / "docs/decisions").glob("*.md")):
        md_file("docs/decisions/" + p.name, "Part 1: Product and architecture", "1.3 Decision record: " + p.name, True)
    P = "Part 9: History, ledger and planning documents"
    # ledger: parsed to a table
    rows = []
    for l in read("docs/sources.md").split("\n"):
        if l.startswith("| ") and not l.startswith("| ---"):
            rows.append([c.strip() for c in l.strip().strip("|").split(" | ")])
    head = [r for r in rows if r and r[0] in ("ID", "Id", "id")]
    data = [r for r in rows if r and re.match(r"^(D|ENG)-", r[0])]
    cols = head[0] if head else ["id", "value", "unit", "meaning", "source", "location", "checked by", "date", "status"]
    # split the ledger in chunks of 120 rows so chapters stay a manageable size
    pre = read("docs/sources.md").split("\n| ")[0]
    add(P, "9.1 Source ledger: how to read it", md(pre))
    for i in range(0, len(data), 140):
        chunk = data[i:i + 140]
        add(P, "9.2 Source ledger rows %s to %s" % (chunk[0][0], chunk[-1][0]), table(cols, [[c for c in r + [""] * (len(cols) - len(r))] for r in chunk]), landscape=True)
    md_file("docs/progress.md", P, "9.3 Progress log (every phase, with verification)", True)
    add(P, "9.4 Power report (scripts/power_report.sh output)", "<pre>%s</pre>" % esc(read("docs/power_report.txt")))
    for p in sorted((REPO / "docs/superpowers").rglob("*.md")):
        md_file(str(p.relative_to(REPO)), P, "9.5 Planning document: " + p.name, True)


# ---------------------------------------------------------------------------------------------------------------
# Hand-written guide
# ---------------------------------------------------------------------------------------------------------------

def build_guide():
    P = "Part 0: Introduction"
    pins = read("scripts/pins.env")
    add(P, "0.1 How to use this document", md("""
# How to use this document

This document is a complete specification of the **Enterprise Engineering Simulator 2** (a Godot 4 / GDScript project): what it is, how it
is built, every number it uses and the exact source code. It is generated from the repository at the moment of printing, so the tables
and listings are the repository itself. Reading it should be enough to rebuild the project and to know when the rebuild is right.

| # | Content | Use it to |
|---|---|---|
| 0 | this guide, rebuild procedure, repository map | plan the work |
| 1 | README, plan, decision records | understand scope and the decisions behind the design |
| 2 | simulation core: tick pipeline, component model, power solver, thermal, reactor FSM | implement the engine |
| 3 | ship data tables (every component, panel map, every tunable with source) | create the data file |
| 4 | reference of every ship system (rules, state, commands, events, tunables, published snapshot) | implement each system |
| 5 | scenarios and free play | implement the game modes |
| 6 | UI: framework, theme, widgets, panels, animations, screenshots | implement the front end |
| 7 | saving, settings, audio, platform notes | persistence and options |
| 8 | test inventory and acceptance criteria | verify the rebuild |
| 9 | ledger of sources, progress log, planning documents | know where each number came from |
| A | source listings: sim, ui, scripts | the exact code |
| B | build, export, CI and project configuration | build for Linux, Windows and Android |
| C | the raw ship file | the exact data |
| D | the test sources | the executable acceptance tests |

Conventions: the unit of power is the megawatt; the simulation advances in ticks of 0.1 s (`Sim.DT`, 10 Hz); a LOWER priority number is
MORE important; an `estimate` source marks a game-sized number with a reason (the manual gives no value); a `verified` ledger row was checked
against the Technical Manual page image. Warp factors use the TNG scale; the rated maximum is 9.6, the overdrive reaches 9.975.
""" + "\n\n## Pinned tool versions (scripts/pins.env)\n\n```\n" + pins + "\n```\n"))
    add(P, "0.2 Rebuild procedure and acceptance checkpoints", md("""
# Rebuild procedure

Build in this order. Each step names what to read and the check that proves it.

1. **Project skeleton and tools** (Appendix B). Godot 4.7.2 (headless for tests and exports), GdUnit4 v6.2.3 in `addons/`, the scripts in
   `scripts/` (installers, `run_tests.sh`, `test_shards.sh`, `run_tests_parallel.sh`, `export.sh`), `project.godot` (autoloads, display and rendering
   settings), `export_presets.cfg` (Linux, Windows, Android), CI in `.github/workflows/build.yml`.
   *Check:* `scripts/selftest_checks.sh` and `scripts/check_sim_purity.sh` (the sim folder must not use any node, scene or UI class).
2. **Ship data** (Part 3, Appendix C). Create `ships/1701d.json` exactly. *Check:* `python3 -I scripts/check_ship_sources.py` exits 0; `tests/systems/test_ship_file.gd`.
3. **Simulation core** (Part 2, Appendix A `sim/core`): loader, component dictionaries, `PowerSolver`, `Thermal`, `ReactorFsm`, `Sim` (tick pipeline).
   *Check:* `tests/core/*`, `tests/sim/*`.
4. **Runtime and systems** (Part 4, Appendix A `sim/systems`): `ShipRuntime` creates every system, runs `setup`, then per tick `update` of each system in order,
   `Sim.step`, then `post`; commands are routed to `handle` of each system. Implement the systems in the order of Part 4 (the first three chapters are the framework).
   *Check:* `tests/systems/*` (one file per system plus the cross-system power audit tests).
5. **Scenarios and free play** (Part 5). *Check:* `tests/scenarios/*`, `tests/systems/test_free_play*.gd`.
6. **UI framework** (Part 6): tokens, theme, widgets (`TngKit`, buttons, gauges, sliders, frames), `UiScale`, `SimHost` (the only object that talks to the runtime),
   `PanelBase`, the station menu and status strip. *Check:* `tests/ui/test_ui_*`.
7. **Panels and animations** (Part 6, Appendix A `ui/panels`, `ui/anim`): one panel per station, pure view models (`*_model.gd`) with tests, drawing views. Compare with the screenshots in 6.6.
   *Check:* `tests/ui/*model*`, `tests/ui/test_ui_phase6.gd` (text must not clip at the three reference sizes), the animation tests.
8. **Persistence, options, audio** (Part 7). *Check:* save/load round-trip tests in `tests/systems` and `tests/ui`.
9. **Exports** (Appendix B). `scripts/export.sh linux|windows|android debug`. *Check:* the artefacts exist; the Android APK holds the manifest, `classes.dex`
   and the arm64-v8a and x86_64 native libraries.
10. **Whole-suite acceptance:** `scripts/run_tests_parallel.sh` exits 0 with the number of cases equal to the number of test functions (Part 8: %s).

## Design rules that run through the whole code (read before writing any system)

* **Sim purity:** everything under `sim/` is plain `RefCounted` code with no nodes; it is deterministic for a seed (`rng.seed = seed ^ 0x1701D`).
* **Systems pattern:** `ShipSystem` subclasses read the previous tick's snapshot, queue commands through the runtime and publish a section of `snapshot().ship`.
* **Commands are validated, never coerced:** wrong or missing fields are rejected with a reason; the UI shows the reason.
* **Persistence:** every script variable of a system (except `rt`, `_rt` and `_c_*`) is saved; a changed shape rejects older saves ("damaged save").
* **Data first:** numbers come from the ship file (`rt.tune(group, key)`); a missing tunable is recorded in `missing_tunes` and returns 0.0.
* **UI reads snapshots only** and sends commands through `SimHost`; panels never touch the sim objects.
* **Power convention:** consumers draw `demand * allocation`; the solver serves by (priority, order); the delivered fraction is `power / (demand*allocation)`.
""" % ("%d test functions" % sum(len(re.findall(r"^func test_", t.read_text(encoding="utf-8"), flags=re.M)) for t in (REPO / "tests").rglob("test_*.gd")))))
    # repo map
    rows = []
    for top in ["sim", "ui", "tests", "scripts", "ships", ".github", "docs", "."]:
        base = REPO / top
        if top == ".":
            files = [f for f in base.iterdir() if f.is_file()]
        else:
            files = [f for f in base.rglob("*") if f.is_file() and "/addons/" not in str(f) and "/screens/" not in str(f) and f.suffix not in (".uid", ".import")]
        for f in sorted(files):
            rel = str(f.relative_to(REPO))
            if rel.startswith("build/") or rel.startswith(".git/"):
                continue
            try:
                n = len(f.read_text(encoding="utf-8").split("\n"))
            except Exception:
                n = -1
            first = ""
            if f.suffix == ".gd":
                h = gd_header(f.read_text(encoding="utf-8"))
                first = h[0][:150] if h else ""
            rows.append([rel, str(n) if n >= 0 else "binary", first])
    add(P, "0.3 Repository map (every source file, its size and purpose)", table(["path", "lines", "first line of its header comment"], rows), landscape=True)
    # assets
    fonts = [str(p.relative_to(REPO)) + "  (%d bytes)" % p.stat().st_size for p in (REPO / "ui/themes/tng/fonts").glob("*")]
    add(P, "0.4 Binary assets and third-party pieces", md("""
The repository holds no other binary than these; all artwork is drawn in code.

* Fonts: %s (Antonio, SIL Open Font Licence; free from Google Fonts: download Antonio-Regular.ttf and place it at that path).
* `icon.svg` (the app icon, vector, in Appendix B).
* GdUnit4 (MIT licence), v6.2.3, installed by `scripts/install_gdunit4.sh` into `addons/gdUnit4`; not part of the project code.
* Godot 4.7.2 and its export templates, Android SDK/NDK and a JDK are installed by `scripts/install_godot.sh` and `scripts/setup_android.sh` (versions in `scripts/pins.env`).
* No audio files: `ui/ui_audio.gd` synthesises its tones in code.
""" % ", ".join(fonts)))


# ---------------------------------------------------------------------------------------------------------------
# UI chapters
# ---------------------------------------------------------------------------------------------------------------

def build_ui_chapters():
    P = "Part 6: User interface"
    add(P, "6.1 UI architecture", md("""
The front end is a single scene (`ui/main.tscn`, script `ui/main.gd`) with a **station menu** (stations/panels), a **status strip** (alert, buttons) and a
**panel area**. `SimHost` (`ui/sim_host.gd`) owns the `ShipRuntime`, steps it from `_process` with a fixed-timestep accumulator (`auto_start` false in tests), exposes
`snapshot()` data and `send(cmd)`, and names components in the unit of the ship (`MW`). Every panel derives from `PanelBase` (`ui/panels/panel_base.gd`): it builds
controls and readouts from helpers (`add_button`, `add_slider`, `add_bar`, `add_ro`, `add_seg`, `set_button`, `set_toggle`, `set_bar`, `set_ro`, `sync_slider`, `send_ctl`),
reads the snapshot each tick and never touches sim objects. Theme and widgets are the TNG kit (`ui/themes/tng`, `ui/widgets`); animations are in `ui/anim` as **pure
view models** (`*_model.gd`, tested without nodes) and drawing views (`*_view.gd`). Sizes: `UiScale` scales to the window and a phone; three reference sizes are tested
(desktop 1280x720, phone landscape, phone portrait with text scale 1.6). Colours and spacings are in `tng_tokens.gd`.
"""))
    # per panel summaries
    rows = []
    for p in sorted((REPO / "ui/panels").glob("panel_*.gd")):
        src = p.read_text(encoding="utf-8")
        h = gd_header(src)
        ctl = re.findall(r'add_(?:cmd_)?(?:button|slider)\("(\w+)",\s*"([^"]+)"', src)
        rows.append([p.stem, " ".join(h)[:700], ", ".join("%s (%s)" % (k, l) for k, l in ctl)[:600]])
    add(P, "6.2 Panels: purpose and controls", table(["panel script", "header comment", "controls (key, caption)"], rows), landscape=True)
    # themes and widgets headers
    rows = []
    for d in ("ui/themes/tng", "ui/widgets", "ui/anim", "ui/screens"):
        for p in sorted((REPO / d).glob("*.gd")):
            h = gd_header(p.read_text(encoding="utf-8"))
            rows.append([str(p.relative_to(REPO)), " ".join(h)[:500]])
    add(P, "6.3 Widgets, theme, animation and screen scripts: purpose", table(["file", "header comment"], rows), landscape=True)


def build_gallery():
    P = "Part 6: User interface"
    IMG.mkdir(parents=True, exist_ok=True)

    def small(src, w, q):
        dst = IMG / (src.name + ".jpg")
        if not dst.exists():
            im = Image.open(src).convert("RGB")
            if im.width > w:
                im = im.resize((w, int(im.height * w / im.width)))
            im.save(dst, "JPEG", quality=q)
        return dst

    figs = []
    for p in sorted((REPO / "docs/screens/1701d").glob("*.png")):
        if "scrolled" in p.name:
            continue
        figs.append('<figure><img src="file://%s"><figcaption>%s</figcaption></figure>' % (small(p, 900, 72), esc(p.name)))
    add(P, "6.6 Screenshots: every panel (docs/screens/1701d)", "<p>Reference renders of each panel at desktop 1280x720 and on a phone (text scale 1.6). Captions are file names.</p>" + "".join(figs))
    figs = []
    for p in sorted((REPO / "docs/screens/anim").glob("*desktop.png")):
        figs.append('<figure><img src="file://%s"><figcaption>%s</figcaption></figure>' % (small(p, 700, 66), esc(p.name)))
    add(P, "6.7 Screenshots: animated views and their states (docs/screens/anim)", "<p>Reference renders of the animated displays in every state.</p>" + "".join(figs))
    figs = []
    for p in sorted((REPO / "docs/design/phase8-mockups").glob("*.png")):
        figs.append('<figure><img src="file://%s"><figcaption>%s</figcaption></figure>' % (small(p, 900, 75), esc(p.name)))
    add(P, "6.8 Design mock-ups of the animated displays (docs/design/phase8-mockups)", "".join(figs))


# ---------------------------------------------------------------------------------------------------------------
# Source appendices
# ---------------------------------------------------------------------------------------------------------------

def group_listings(part, label, files, big=60, chunk_lines=1800):
    """One chapter per large file, small files of a folder grouped; huge groups split by lines."""
    small, cur, cur_lines = [], [], 0
    chs = []
    for f in files:
        n = len(read(f).split("\n"))
        if n >= big:
            chs.append(([f], n))
        else:
            small.append((f, n))
    grp, grp_n = [], 0
    for f, n in small:
        grp.append(f)
        grp_n += n
        if grp_n >= chunk_lines:
            chs.append((grp, grp_n))
            grp, grp_n = [], 0
    if grp:
        chs.append((grp, grp_n))
    for fl, n in chs:
        title = "%s: %s" % (label, fl[0] if len(fl) == 1 else "%s ... (%d small files)" % (fl[0], len(fl)))
        add(part, title, "".join(listing(f) for f in fl))


def files_of(pattern_dirs, exts):
    out = []
    for d in pattern_dirs:
        base = REPO / d
        if base.is_file():
            out.append(d)
            continue
        for p in sorted(base.rglob("*")):
            if p.is_file() and p.suffix in exts and "/addons/" not in str(p):
                out.append(str(p.relative_to(REPO)))
    return out


def build_sources():
    A = "Appendix A: Source listings (sim, ui, scripts)"
    group_listings(A, "sim core", files_of(["sim/core"], {".gd"}))
    group_listings(A, "sim systems", files_of(["sim/systems"], {".gd"}))
    group_listings(A, "sim scenarios", files_of(["sim/scenarios"], {".gd"}))
    group_listings(A, "ui root", [f for f in files_of(["ui"], {".gd", ".tscn"}) if f.count("/") == 1])
    for sub in ("themes", "widgets", "anim", "panels", "screens"):
        group_listings(A, "ui/" + sub, files_of(["ui/" + sub], {".gd", ".tscn", ".gdshader", ".json", ".tres"}))
    group_listings(A, "scripts", files_of(["scripts"], {".sh", ".py", ".gd", ".env", ".js"}))
    B = "Appendix B: Build, export, CI and project configuration"
    cfg = ["project.godot", "export_presets.cfg", ".github/workflows/build.yml", ".gitignore", "scripts/pins.env", "icon.svg", "LICENSE"]
    add(B, "B.1 Project and build configuration files", "".join(listing(f) for f in cfg))
    add("Appendix C: The raw ship file", "C.1 ships/1701d.json (verbatim)", listing("ships/1701d.json"))
    D = "Appendix D: Test sources"
    tfiles = files_of(["tests"], {".gd"})
    for d in sorted({str(Path(f).parent) for f in tfiles}):
        group_listings(D, d, [f for f in tfiles if str(Path(f).parent) == d], big=150, chunk_lines=2400)


# ---------------------------------------------------------------------------------------------------------------
# Assembly
# ---------------------------------------------------------------------------------------------------------------

def page_html(ch):
    return "<!doctype html><html><head><meta charset='utf-8'><style>%s%s</style></head><body><div class='part'>%s</div>%s%s</body></html>" % (
        CSS, "@page { size: A4 landscape; }" if ch["landscape"] else "", esc(ch["part"]), "" if ch["body"].lstrip().startswith("<h1") or ch["body"].lstrip().startswith("<div class=\"cover") else "<h1>%s</h1>" % esc(ch["title"]), ch["body"])


def render(items):
    (OUT / "manifest.json").write_text(json.dumps(items))
    r = subprocess.run(["node", str(REPO / "scripts/render_pdf.js"), str(OUT / "manifest.json")], cwd=str(OUT), check=True)


def main():
    for d in (HTML, PDFS, IMG):
        d.mkdir(parents=True, exist_ok=True)
    build_guide()
    build_docs()
    build_system_core_doc = None  # Part 2 is built from the headers of the core files below
    P2 = "Part 2: Simulation core"
    for p in ["sim/core/sim.gd", "sim/core/power_solver.gd", "sim/core/thermal.gd", "sim/core/reactor_fsm.gd", "sim/core/ship_loader.gd"]:
        src = read(p)
        h = gd_header(src)
        body = md("\n".join(h)) if h else ""
        cs = gd_consts(src)
        if cs:
            body += "<h3>Constants</h3>" + table(["name", "value"], [list(r) for r in cs])
        fn = re.findall(r"^(?:static )?func (\w+)\(([^)]*)\)(?: -> ([\w\[\]., ]+))?", src, flags=re.M)
        body += "<h3>Functions</h3>" + table(["function", "arguments", "returns"], [[a, b, c] for a, b, c in fn])
        body += "<p class='small'>Full source: Appendix A, %s.</p>" % p
        add(P2, "2.x %s" % p, body)
    build_data_chapters()
    build_catalogues()
    build_system_chapters()
    build_scenarios()
    build_ui_chapters()
    build_tokens()
    build_gallery()
    P7 = "Part 7: Saving, settings and platform"
    md_file("docs/decisions/0004-phase7-save-and-freeplay.md", P7, "7.1 Save format and free play (decision record 0004)", True)
    add(P7, "7.2 Settings, audio and scale scripts: purpose", table(["file", "header comment"], [[p, " ".join(gd_header(read(p)))[:900]] for p in ("ui/ui_settings.gd", "ui/ui_audio.gd", "ui/ui_scale.gd", "ui/screens/options_screen.gd", "ui/screens/save_load_screen.gd")]))
    build_tests_inventory()
    build_sources()
    def part_key(c):
        m = re.match(r"Part (\d+)", c["part"])
        if m:
            return (0, int(m.group(1)))
        m = re.match(r"Appendix (\w)", c["part"])
        return (1, ord(m.group(1)) if m else 99)
    chapters.sort(key=part_key)  # stable: the order inside a part is the order of creation
    if QUICK:
        keep = [c for c in chapters if c["part"].startswith(("Part 0", "Part 3")) or "propulsion" in c["title"]][:14]
        chapters[:] = keep
    # render the chapters (the table of contents comes first and is rendered after the counts are known)
    items = []
    for i, ch in enumerate(chapters):
        h = HTML / ("c%04d.html" % i)
        h.write_text(page_html(ch), encoding="utf-8")
        ch["pdf"] = PDFS / ("c%04d.pdf" % i)
        items.append({"html": str(h), "pdf": str(ch["pdf"]), "landscape": ch["landscape"]})
    cover = {"part": "", "title": TITLE, "landscape": False, "body": '<div class="cover"><h1>%s</h1><p>A complete specification of the NCC-1701-D engineering simulator: rules, data, code, tests and build.</p><p class="small">Generated from the repository by scripts/make_spec_pdf.py</p></div>' % esc(TITLE)}
    (HTML / "cover.html").write_text(page_html(cover), encoding="utf-8")
    items.insert(0, {"html": str(HTML / "cover.html"), "pdf": str(PDFS / "cover.pdf"), "landscape": False})
    render(items)
    counts = [len(PdfReader(str(PDFS / "cover.pdf")).pages)] + [len(PdfReader(str(c["pdf"])).pages) for c in chapters]
    # table of contents (iterate: its length does not depend on the numbers)
    toc_pages = 6
    for _ in range(3):
        start = counts[0] + toc_pages
        rows, part = [], None
        page = start
        for c, n in zip(chapters, counts[1:]):
            if c["part"] != part:
                part = c["part"]
                rows.append('<tr><td colspan="2"><b>%s</b></td></tr>' % esc(part))
            rows.append("<tr><td>&nbsp;&nbsp;%s</td><td style='text-align:right'>%d</td></tr>" % (esc(c["title"]), page + 1))
            page += n
        toc = {"part": "", "title": "Table of contents", "landscape": False, "body": "<table>%s</table>" % "".join(rows)}
        (HTML / "toc.html").write_text(page_html(toc), encoding="utf-8")
        render([{"html": str(HTML / "toc.html"), "pdf": str(PDFS / "toc.pdf"), "landscape": False}])
        n_toc = len(PdfReader(str(PDFS / "toc.pdf")).pages)
        if n_toc == toc_pages:
            break
        toc_pages = n_toc
    # merge, outline, page stamps
    writer = PdfWriter()
    order = [("cover", PDFS / "cover.pdf", "Cover"), ("toc", PDFS / "toc.pdf", "Table of contents")] + [("c", c["pdf"], c) for c in chapters]
    labels = []
    outline_parent = {}
    page_no = 0
    for kind, p, c in order:
        rd = PdfReader(str(p))
        first = len(writer.pages)
        for pg in rd.pages:
            writer.add_page(pg)
            labels.append(c if isinstance(c, str) else c["title"])
        if kind in ("cover", "toc"):
            writer.add_outline_item(c, first)
        else:
            if c["part"] not in outline_parent:
                outline_parent[c["part"]] = writer.add_outline_item(c["part"], first)
            writer.add_outline_item(c["title"], first, parent=outline_parent[c["part"]])
    total = len(writer.pages)
    ov_path = OUT / "overlay.pdf"
    cv = canvas.Canvas(str(ov_path))
    for i, pg in enumerate(writer.pages):
        w, h = float(pg.mediabox.width), float(pg.mediabox.height)
        cv.setPageSize((w, h))
        cv.setFont("Helvetica", 6.5)
        cv.setFillGray(0.35)
        cv.drawString(32, 18, ("%s  |  %s" % (TITLE, labels[i]))[:150])
        cv.drawRightString(w - 32, 18, "Page %d of %d" % (i + 1, total))
        cv.showPage()
    cv.save()
    ov = PdfReader(str(ov_path))
    for i, pg in enumerate(writer.pages):
        pg.merge_page(ov.pages[i])
        pg.compress_content_streams()  # merging decompresses the page content: without this the file is four times larger
    writer.compress_identical_objects(remove_duplicates=True, remove_unreferenced=True)  # the overlay merge copies the fonts per page
    final = OUT / "Enterprise_Simulator_Replica_Spec.pdf"
    writer.add_metadata({"/Title": TITLE})
    with open(final, "wb") as f:
        writer.write(f)
    print("PDF %s: %d pages, %.1f MB, %d chapters" % (final, total, final.stat().st_size / 1e6, len(chapters)))


if __name__ == "__main__":
    main()

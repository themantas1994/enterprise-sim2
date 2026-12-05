# Phase 9 design: power audit, nine more animated displays, signed release

Status: written 2026-11-30 from Paulo's answers D1 to D6 and the design questions (docs/progress.md, Phase 9 Decisions). Builds on ADR 0001, 0003, 0004,
0005 and the Phase 8 design (`2026-11-29-animated-engineering-displays-design.md`), whose rules all still hold. Plan: `../plans/2026-11-30-phase9.md`.

## Intent

1. "The ship feels underpowered. If that is canon it stays." Measure first, compare with the manual second, change last, and only with Paulo's answer.
2. More of the console moves: shields, core heating, fusion reactors and six extras, each driven by snapshots only.
3. A signed store build can be made by Paulo's own keystore, and a debug APK of the latest PR head is ready while CI runs.

Not in scope: LAN multi-station (D4 no), scenario editor (D5 no), any new gameplay beyond per-engine reactor state, any show artwork or manual text.

## Part P: power audit

- Two kinds of numbers, never compared with each other: graviton-source ratings (SIF 20 x 12 MW, IDF 12 x 0.5 MW, shields 12 x 32 MW, nav deflector sources)
  and stated loads (shields 1,152 MW at Cruise, D-SHLD-011; 2,688 MW continuous with 7 generators, D-SHLD-015; nav deflector 27 MW at normal impulse, D-NAVD-006).
- Generators (warp core, main impulse, saucer groups, aux fusion) are `estimate` rows: the manual gives a ratio for the core (about 10^6 times standard fusion,
  D-WARP-025) and 10^8 to 10^11 MW per impulse chamber (D-IMP-003, D-IMP-004), no absolute core output (D-CORE-004). Verdict for those: SCALED or MANUAL SILENT.
  The audit calls the core and impulse generators SCALED (game-sized, orders of magnitude below the manual's chambers), the loads canon-sized.
- Paulo's remembered episode value (Data in "True Q", about 12.75 billion GW) is unverified: one ledger row marked flavour only, never a sim value.
- Method: Iris R1a (generators, EPS, communications lead) and R1b (consumers and demands) check every number on the page image; I write the ledger changes and
  ADR 0006; `scripts/power_report.sh` measures (a headless GDScript driver, `scripts/power_report.gd`) supply, demand, utilisation, shed consumers and headroom per
  mode at Warp 1, 6 and 9 and the worst point per scenario; Nell (opus, high; unit and scale errors are easy to miss) reviews audit and any retune.
- Cause analysis answers: real supply shortage, shedding in normal play, panel readouts that look low (bar scaling, units, percent of what), or something else.
- Retune (D3 = B): contradictions are fixed at once; estimates change only after a before/after table (value, margin per mode, effect on each scenario) with
  the default "keep", one question per retuned group. Any retune keeps D-WARP-033, backup levels, the ratio curve, the failure ladder and all scenario paths.
- `tests/systems/test_power_budget.gd` pins the margins. A changed `ships/1701d.json` changes the ship-data hash: older saves are refused once.

## Part A: the animations

Reused as they are: `AnimClock`, `PerfGuard`, `FlowIcons`, `FlowLine`, `FlowModel`, `FlowMap`, `CoreView`. New: a small base `AnimView` (host connection, clock,
PerfGuard, live reduced-motion switch, visibility, still recipe) for the new views; `CoreView` is extended, not rewritten.

| id | animation | model (pure) | view | where it appears | snapshot input (all exist unless marked new) |
|---|---|---|---|---|---|
| A1 | shields | `ShieldModel` | `ShieldView` | Shields panel (strip), Master Systems Display (compact, with ripples) | `shields.levels` per facing and its change since `prev`, `frequency`, `modulation`, `active_generators`, `backup_units_used`, `compensation_ok`, `borg`, `propulsion.coupling_loss_pct` |
| A2 | core heating | `CoreHeatModel` (reads `FlowModel.core`) | extends `CoreView`, `FlowMap` | core cutaway, Warp core panel strip, flow map coolant layer | core `temp`, `warp.field_pct`, `warp.breach`, `warp.setpoint`/`cap` against rated, `coolant.*` flow, level, leak |
| A3 | fusion reactors | `ReactorModel` | `ReactorView` | Impulse panel (strip) | component `state`, `power`; **new** `ship.reactors` (below) |
| A4 | EPS overload sparks, conduit heat | `EpsHeatModel` (reads `FlowModel.conduit`) | extends `FlowLine`, `FlowMap` | flow map EPS layer | conduit `load`, `temp`, state |
| A5 | SIF and IDF field | `FieldModel` | `FieldView` | SIF/IDF panel (strip) | `sif_idf.*` (strength, lost, ladder, `degraded_hulls`, backups left) |
| A6 | nacelles, injectors, warp field | `NacelleModel` | `NacelleView` | Nacelles panel (strip) | `nacelles.port/stbd` (coils_ok, inj_hz, inj_open_ns, plasma_flow, coil_heat), `propulsion.warp` |
| A7 | navigational deflector beam | `DeflectorBeamModel` | `DeflectorView` | Deflector panel (strip) | `deflector.*` (output_pct, steer_deg, blind), `fuel.bussard_*` |
| A8 | phaser and torpedo charge | `WeaponsModel` | `WeaponsView` | Weapons panel (strip) | `weapons.phasers`, `weapons.torpedoes.*` (loaded change = shot) |
| A9 | antimatter pod containment | `PodModel` | `PodView` | Fuel panel (strip) | `fuel.containment`, `fuel.pods_ejected`, `antimatter_pod_*` states |

Rules for every model: a `static func view(snap, prev) -> Dictionary` that never throws and returns a valid still picture for an empty snapshot. States mapped and
tested: idle, normal, stressed, failed, lost, hidden, reduced motion, degraded. Every state also shows by shape (chevrons, hatching, outline, icons), never by
colour alone. Each view is a collapsible strip like the compact core view (open by default on desktop and phone landscape, collapsed in portrait on a phone),
so no new panel is added and the panel key lists do not change. Embedded views read ship sections and only the component ids of the host panel's `panels` entry.
Budgets (Paulo: same scale as Phase 8, ledger rows `D-ANIM-022` onward): full view 24 particles, compact view 10; shaders, lines and shapes elsewhere; the flow map keeps
0. `PerfGuard` runs on every view with particles. The Master Systems Display shield view is compact (10); it has no ship drawing today (PLAN.md calls it a cutaway
that does not exist), so a shield silhouette with four facings is drawn at the top of the tiles.

### Per-engine reactor state (sim, interface note; Kit owns every key)

Paulo: per-engine state, group output scales with working engines, spares and aux generators get a state, no new random free-play fault.
- New ship-file components, junctions with integrity like the nacelle coils (ADR 0003 section 1): `impulse_main_eng_1..4`, `impulse_saucer_1_eng_1..2`,
  `impulse_saucer_2_eng_1..2`, `spare_chamber_1..4`. Source for the counts: D-IMP-009; spare modules: D-IMP-014; scaling rule and states: new `estimate` rows `D-REACT-###`.
- New system `ReactorBankSystem` (class in `sim/systems/`, registered like the others): each tick, `working = engines with integrity > 0` per group, then
  `rt.set_scale(group, "engines", working / total)`; a group with no working engine produces nothing. Chambers (3 per engine) are not tracked one by one: the view draws
  three lamps per engine that share the engine's state (documented simplification `per_engine_impulse_output` is rewritten, not removed).
- Spare modules: state only (`standby`, `hot_standby`, `failed`); no supply, so the power budget does not change. They show `hot_standby` while the backup rule
  keeps the saucer groups at hot standby (Yellow: spares 1 and 2, Red: all four), mirroring `backup_reactor_naming`.
- Snapshot `ship.reactors` = `{ impulse_main, impulse_saucer_1, impulse_saucer_2: {engines: Array of {id, state, integrity, ok}, working int, total int, scale 0..1,
  state String (group fsm state), output_mw float, rated_mw float}, spares: Array of {id, state, integrity}, aux: {aux_fusion_1, aux_fusion_2: {state, output_mw, rated_mw}} }`.
  Engine `state` is `cold`, `starting`, `online`, `standby`, `overload` (group above its rated output), `failed`. Damage, repair and damage-control teams use the
  existing component commands on the engine ids.
- Owners: Kit writes `sim/`, `ships/`, `tests/systems` for it; Lyra reads `ship.reactors` in `ReactorModel` from a fixture first and from the real snapshot after Kit's merge.
  The ship-data hash changes (older saves refused once, same reason message). A debug-only `engine_fault {target, amount}` hook is added for tests and screenshots.

## Part X and E3

- X: after the PR head is final (and after each later push) build `scripts/export.sh android debug`, verify and deliver the APK, while CI runs; state it is debug-signed.
- E3 (store): release signing from environment variables (names below), AAB needs `gradle_build/use_gradle_build=true` and the Android build template; the preset's
  package name becomes `io.github.themantas1994.enterprisesim2` (Paulo, fixed for debug and release); `scripts/export.sh android --release` builds AAB and APK,
  refuses to run without the variables, never echoes a secret; the CI `release-android` job runs only on `main` with repository secrets. Nora reviews. The keystore stays with Paulo.

## Calls I made (for Paulo to check)

- C1 Strips inside existing panels instead of new panels: no new panel ids, no panel-list test change, and each animation sits beside the controls that drive it.
- C2 Per-engine state uses junction components so damage control and the existing damage and repair commands work without new command types.
- C3 Spare modules have no supply: they are state only, so the power audit and the scenarios are not changed by them.
- C4 The Master Systems Display gets a compact shield silhouette, because it has no ship drawing to put an outline on.
- C5 A breach countdown cue uses `warp.field_pct` falling from 40 toward 15 percent (D-CORE-002) and the `breach` state; no new sim field.

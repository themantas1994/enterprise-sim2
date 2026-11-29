# Animated Engineering Displays Implementation Plan

> **Execution (Paulo, Q1 A, 2026-11-29):** inline by Orson, Tasks 1 to 8 and 10; Mae (sonnet, medium) does the Task 9 screenshots; Greta (sonnet, high, G1) reviews at the end. Workflow plugins are off (AGENTS.md rule 5). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an animated warp core cutaway and a ship-wide EPS, coolant and plasma flow map to the 1701-D console, driven only by simulation snapshots.

**Architecture:** Pure `FlowModel` functions turn a snapshot into per-line and per-core view models. Scene nodes (`FlowLine` with a flow shader, `CoreView` with a reaction shader and particles, `FlowMap`) render them. One `AnimClock` supplies the animation phase, frozen under reduced motion, when hidden, or when a test holds it. `sim/` is untouched.

**Tech Stack:** Godot 4.7.2, GDScript, `gl_compatibility` renderer, GdUnit4, existing TNG kit (`ui/themes/tng/`, `ui/widgets/`).

**Spec:** `docs/superpowers/specs/2026-11-29-animated-engineering-displays-design.md` (approved). Look reference: `docs/design/phase8-mockups/` (core.png, flow.png, states.png). The mockups are concept art: values are made up and the map is abbreviated.

## Global Constraints

- Godot 4.7.2, renderer `gl_compatibility` (desktop and mobile); no engine or addon change.
- `scripts/check_sim_purity.sh` stays green: nothing under `sim/` changes or imports `ui/`. Views read `SimHost.snapshot` and `prev` only; commands still go through `SimHost.send`.
- `UiSettings.reduced_motion`, `text_scale`, and the Phase 7 rebuild on resize and rotation are honoured. Reduced motion shows a still picture: chevrons for direction, hatching, outlines; never motion or colour alone.
- Every shader takes its phase as a uniform set from script, never `TIME`. Emitters are seeded and stoppable.
- Every new tuning value is a ledger row `D-ANIM-###` (`estimate`) in `docs/sources.md`. The ledger checker does not detect duplicate ids: check by hand (`grep -o "^| D-ANIM-[0-9]*" docs/sources.md | sort | uniq -d` prints nothing).
- Workflow plugins are off in these sessions (claude-config AGENTS.md rule 5): execute the tasks directly, in order, and ignore the header's sub-skill line.
- Artwork is original (PLAN.md section 10): no show images, text or screenshots.
- Test runs: workers run one directory at a time (`scripts/run_tests.sh res://tests/ui`); the full suite runs once on the final tree (35 minutes or more). 0 orphans.
- Android emulator needs `/dev/kvm`: phone performance is reported "not verified" unless it exists.
- Paulo's answers (spec C7) amend Tasks 2 and 5 to 9 below: green coolant, `PerfGuard`, panel order, collapsible compact core view, details card.
- The `panels` map is part of `ships/1701d.json`, whose hash is stored in saves: adding the two panels makes older saves refuse to load with the existing reason message. Expected, documented in Task 8.

## Review Focus

Inputs the spec implies but no feature task would otherwise exercise, most likely first:

1. A snapshot with a missing section, no runtime, or a just-changed scenario: both views draw an empty valid picture with no script error (tested in Tasks 4, 6, 7).
2. A conduit, coolant loop or nacelle id in the layout but not in the ship data, or the reverse: the layout-coverage test names it (Task 7).
3. Core ejected or ship destroyed (`breach == "uncontained"`): reaction effects stop, the picture freezes, no flow on dead lines (Tasks 4, 6).
4. Reduced motion switched on and off while a view is open, and rapid panel switching or rotation while animating: freezes at once, resumes, leaves no orphan nodes (Task 8).
5. Text scale 1.6 and the phone portrait size: no clipped or truncated label on either view (Task 8).

---

### Task 1: Progress entry with acceptance criteria

**Files:**
- Modify: `docs/progress.md` (append a "Phase 8" entry, same layout as the Phase 7 entry)

- [ ] **Step 1:** Write the Phase 8 entry: goal, the acceptance list from the spec's "Acceptance" section, and the exact check commands (`scripts/install_godot.sh`, `scripts/install_gdunit4.sh`, `scripts/check_sim_purity.sh`, `python3 -I scripts/check_ship_sources.py`, `scripts/selftest_checks.sh`, `scripts/run_tests.sh`, `scripts/setup_android.sh`, `scripts/export.sh linux|windows|android`, `scripts/shoot_anim.sh`), each with "exit 0 expected".
- [ ] **Step 2: Commit** `Phase 8: progress entry and acceptance criteria`.

### Task 2: Compatibility spike and ADR 0005

**Files:**
- Create: `docs/decisions/0005-phase8-animation.md` (at most 60 lines)
- Scratch only (not committed): a throwaway scene and driver under the scratchpad directory

**Interfaces:**
- Produces: the ADR's three decisions, used by Tasks 5 and 6: (a) CPU or GPU particles, (b) per-view particle budget numbers, (c) the Xvfb frame-time baseline. The `PerfGuard` limits (33 ms average over 3 s) are Paulo's (Q8 B), not measured; the baseline only says how close software GL is to them.

- [ ] **Step 1:** In scratch, build one `Line2D` with a ShaderMaterial (uniform `phase`) and one emitter, run it windowed under `xvfb-run -a godot --path <scratch> --rendering-driver opengl3` with `gl_compatibility`, and save a screenshot at a fixed phase.
- [ ] **Step 2:** Try `GPUParticles2D` (fixed seed, `preprocess` set) and `CPUParticles2D` (fixed `randomness` seed). Keep GPU only if it renders in the screenshot and two runs at the same phase give identical images; otherwise CPU.
- [ ] **Step 3:** Measure mean frame time over 300 frames with 24 and 48 particles. Record the numbers as a baseline, not a target (software GL).
- [ ] **Step 4:** Write the ADR: decisions, the numbers, and the budgets chosen (default expectation: CPU particles, at most 24 in the full core view, 10 in the compact one, 0 on the flow map). Commit `Phase 8: ADR 0005 animation rendering`.

### Task 3: AnimClock

**Files:**
- Create: `ui/anim/anim_clock.gd`
- Test: `tests/ui/test_anim_clock.gd`

**Interfaces:**
- Produces: `class_name AnimClock extends RefCounted` with
  `const LOOP_SECONDS := 2.4`, `var phase: float` (0.0 to under 1.0), `var hold: bool` (tests and screenshots),
  `func advance(delta: float) -> void`, `func set_phase(p: float) -> void`, `func is_moving() -> bool`.
  Moving means `not hold and not UiSettings.reduced_motion`.

- [ ] **Step 1: Write the failing tests** (`UiSettings.isolate(path)` in `before_test`, as in `test_ui_phase7.gd`):
  - `test_advance_and_wrap`: new clock; `advance(1.2)` gives `phase == 0.5`; then `advance(1.3)` gives `phase` within 1e-6 of `0.5 + 1.3/2.4 - 1.0`.
  - `test_reduced_motion_freezes`: `UiSettings.set_reduced_motion(true)`; `advance(1.0)` leaves `phase == 0.0`; `is_moving()` is false; back to false, `is_moving()` is true.
  - `test_hold_and_set_phase`: `hold = true`; `advance(1.0)` leaves phase; `set_phase(0.22)` gives exactly `0.22`; `set_phase(1.25)` gives `0.25`.
- [ ] **Step 2:** Run `scripts/run_tests.sh res://tests/ui/test_anim_clock.gd`; expect FAIL (class missing).
- [ ] **Step 3:** Implement `AnimClock`. `LOOP_SECONDS` becomes ledger row D-ANIM-001 in Task 9.
- [ ] **Step 4:** Run the same command; expect 3 cases, 0 failures, 0 orphans.
- [ ] **Step 5: Commit** `Phase 8: AnimClock`.

### Task 4: FlowModel (snapshot to view models)

**Files:**
- Create: `ui/anim/flow_model.gd`, `tests/ui/anim_fixtures.gd`
- Test: `tests/ui/test_flow_model.gd`

**Interfaces:**
- Consumes: snapshot shape from `PanelBase`: `snap["components"][id]` with `state`, `power`, `load`; `snap["ship"]["warp" | "coolant" | "nacelles" | "propulsion"]` (key names as in `warp_core_system.gd` `section()`, `coolant_system.gd` `section()`, `nacelle_system.gd` `section()` with sides `port` and `stbd`).
- Produces: `class_name FlowModel extends RefCounted`, all static:
  - `const S_OK := "ok"`, `S_OVERLOAD := "overload"`, `S_DEAD := "dead"`, `S_LEAK := "leak"`, `S_ISOLATED := "isolated"`.
  - `conduit(snap: Dictionary, id: String) -> Dictionary` returning `{dir: int (-1, 0, 1), rate: float, state: String}`.
  - `coolant(snap: Dictionary, loop_id: String) -> Dictionary` returning `{rate: float, level: float, state: String}`.
  - `core(snap: Dictionary) -> Dictionary` returning `{view: String, lit: int, intensity: float, matter: float, anti: float, field: float, pulse_k: int, misalign: float, fault: bool}`; `view` is one of `cold, startup, running, fault, contained, lost, ejected`.
  - `plasma(snap: Dictionary) -> Dictionary` returning `{rate: float, port: float, stbd: float}`.
  - `topology(ship: Dictionary) -> Array[Dictionary]` returning `{id, from, to}` for every entry of the ship file's `conduits`.
  - `node_flow(snap: Dictionary, topo: Array[Dictionary], id: String) -> float` (Paulo, Q7b C): the power leaving junction `id`, the sum of the positive flow of its outgoing conduits (`power > 0` for conduits whose `from` is `id`, `power < 0` for those whose `to` is `id`); 0.0 for an unknown id or an empty snapshot. Hubs and nodes show it in the ship's power unit; they have no rating, so no percentage and no overload colour.
- `anim_fixtures.gd` produces: `static func snap(over: Dictionary = {}) -> Dictionary`, a minimal valid snapshot (healthy running core at Warp 9.0) with `over` merged in per key.

- [ ] **Step 1: Write the failing tests** with these exact expectations:
  - `test_conduit_states`: `power 2000, load 0.53, state ok` gives `{dir 1, rate 0.53, state "ok"}`; `power -2000` gives `dir -1`; `load 1.12` gives `state "overload"`, `rate 1.12`; `state "cut"` and `state "destroyed"` each give `state "dead"`, `dir 0`; an id missing from `components` gives `{dir 0, rate 0.0, state "dead"}` without error.
  - `test_coolant_states`: `leak_rate 0.0` gives `"ok"`, `rate` equal to `flow`; `leak_rate 0.5` gives `"leak"`; `isolated true` gives `"isolated"` and `rate 0.0` even when leaking; missing loop gives `"dead"`.
  - `test_core_views`: table over `warp` fields: stage `cold` gives view `cold`, lit 0, intensity 0.0, field 0.0; stage `startup` gives `startup` with `lit == clampi(step, 0, 6)`; `online` with ratio near target gives `running`, lit 6, intensity equal to `cap`; `fault_active true` gives `fault` and `misalign > 0`; `breach "contained"` gives `contained`; `breach "uncontained"` gives `lost` with intensity 1.0 and matter 0.0, anti 0.0; stage `ejected` gives `ejected`, lit 0, intensity 0.0. `matter` and `anti` equal `matter_usable / 6.0` and `antimatter_usable / 3.0` clamped to 1.0 (counts from the ship file's injectors; confirm the totals there).
  - `test_plasma_follows_nacelles`: `plasma_flow` 0.7 port and 0.0 stbd give `port 0.7`, `stbd 0.0`, `rate` the larger of the two; no `nacelles` section gives all 0.0.
  - `test_empty_snapshot`: every function given `{}` returns its zero value with no error.
  - `test_topology_matches_ship_file`: `topology(ShipData.read_file(SHIP))` has the same ids as the file's `conduits` (44 at the time of writing: assert equality with the file, not the number).
- [ ] **Step 2:** Run `scripts/run_tests.sh res://tests/ui/test_flow_model.gd`; expect FAIL.
- [ ] **Step 3:** Implement `FlowModel`. Mapping notes the tests do not fix: view priority is `ejected`, `lost`, `contained`, `fault`, then by stage (`cold`, `startup` or `standby`, `online` or `overload` as `running`); `containment_failing` counts as `fault`; `pulse_k` is 2 normally, 3 in `fault`.
- [ ] **Step 4:** Run the same command; expect all green, 0 orphans.
- [ ] **Step 5: Commit** `Phase 8: FlowModel and snapshot fixtures`.

### Task 5: Flow shader and FlowLine

**Files:**
- Create: `ui/anim/flow_line.gd`, `ui/anim/flow_line.gdshader`
- Test: `tests/ui/test_flow_line.gd`

**Interfaces:**
- Consumes: `AnimClock` (Task 3), `FlowModel` constants (Task 4), `TngTokens` colours. Kind colours: EPS `PEACH`, coolant `GREEN` (Paulo, Q7a), plasma `AMBER`.
- Produces: `class_name FlowLine extends Line2D` with
  `const KIND_EPS := "eps"`, `KIND_COOLANT := "coolant"`, `KIND_PLASMA := "plasma"`,
  `func configure(pts: PackedVector2Array, kind: String, width: float) -> void`,
  `func apply(model: Dictionary, clock: AnimClock) -> void`,
  `func shader_state() -> int` (0 ok, 1 overload, 2 dead, 3 leak, 4 isolated), `func is_still() -> bool`.
  Shader uniforms: `phase`, `speed_k`, `state`, `still`, `color`.

- [ ] **Step 1: Write the failing tests:** `test_apply_sets_state` (model state `overload` gives `shader_state() == 1`; `dead` gives 2); `test_dir_reverses_speed` (`dir -1` gives negative `speed_k`, `dir 0` gives `0.0`); `test_still_under_reduced_motion` (`UiSettings.set_reduced_motion(true)`; `apply` gives `is_still()` true and shader `still == true`); `test_phase_is_script_driven` (clock `hold`, `set_phase(0.22)`; `apply` gives shader `phase == 0.22`; same input twice gives equal parameters); `test_empty_model_is_dead` (`apply({}, clock)` gives state 2, no error).
- [ ] **Step 2:** Run `scripts/run_tests.sh res://tests/ui/test_flow_line.gd`; expect FAIL.
- [ ] **Step 3:** Implement `FlowLine` and the shader: base line at 28 percent opacity plus moving dashes (period 16 px, offset from `phase * speed_k`); still mode draws a solid line with direction chevrons; overload adds red with amber hatching; dead draws a hollow outline; isolated draws dotted; leak is the normal look (the drip icon belongs to `FlowMap`, Task 7). Dash speed per kind and overload boost become ledger rows (Task 9).
- [ ] **Step 4:** Run the same command; expect green.
- [ ] **Step 5: Commit** `Phase 8: FlowLine and flow shader`.

### Task 6: CoreView

**Files:**
- Create: `ui/anim/core_view.gd`, `ui/anim/core_view.tscn`, `ui/anim/core_reaction.gdshader`
- Test: `tests/ui/test_core_view.gd`

**Interfaces:**
- Consumes: `FlowModel.core` and `FlowModel.conduit` (Task 4), `FlowLine` (Task 5), `AnimClock` (Task 3), `host.snapshot_ready` (SimHost).
- Produces: `class_name PerfGuard extends RefCounted` with `const FRAME_LIMIT_MS := 33.0`, `const WINDOW_SECONDS := 3.0`, `var degraded: bool`,
  `func feed(delta: float) -> void` (sliding window of the last 3 s of frame deltas; `degraded` latches true when the window is full and its mean
  exceeds the limit), `func reset() -> void`.
- Produces: `class_name CoreView extends Control` with
  `var host: Node`, `var clock: AnimClock`, `var perf: PerfGuard`, `var compact := false`, `func degraded() -> bool`,
  `func apply(snap: Dictionary) -> void`,
  `func view_state() -> String`, `func lit_count() -> int`, `func stream_active(kind: String) -> bool` (`"matter"` or `"anti"`), `func particles_emitting() -> bool`, `func field_alpha() -> float`.
  It connects to `host.snapshot_ready` when `host` is set, advances `clock` in `_process` only while `is_visible_in_tree()`, and sets every shader phase from the clock.

- [ ] **Step 1: Write the failing tests** (`tests/ui/test_perf_guard.gd`: `test_fast_frames_never_degrade` (60 fps for 10 s), `test_slow_window_degrades_and_latches` (40 ms frames for 3 s trip it, 16 ms frames afterwards do not clear it), `test_short_hitch_does_not_trip` (one 500 ms frame among 60 fps), `test_reset_clears`; in `test_core_view.gd`: `test_degraded_drops_particles` (`perf.degraded = true`: `particles_emitting()` false, `view_state()` and `lit_count()` unchanged, streams still flow), `test_guard_counts_only_moving_frames` (clock `hold`, reduced motion or hidden: slow `_process` deltas never trip it); snapshots from `AnimFixtures.snap`): table over the seven views checking `view_state()`, `lit_count()`, `stream_active("matter")`, `stream_active("anti")`, `particles_emitting()`, `field_alpha()`: cold (0, false, false, false, 0.0), startup step 2 (2, true, false, true, below 1.0), running (6, true, true, true, 1.0), fault (6, true, true, true, 1.0), contained (6, true, true, true, 1.0), lost (6, false, false, false, 0.0), ejected (0, false, false, false, 0.0). Also: `test_lost_freezes` (after `apply` of a lost snapshot, `clock.advance(1.0)` leaves the shader phase unchanged); `test_compact_has_smaller_budget` (`compact = true` gives fewer emitting particles than full, per ADR 0005); `test_hidden_does_not_advance` (`visible = false`, `_process(1.0)` leaves `clock.phase`); `test_empty_snapshot_draws_cold` (`apply({})` gives view `cold`, no error).
- [ ] **Step 2:** Run `scripts/run_tests.sh res://tests/ui/test_core_view.gd`; expect FAIL.
- [ ] **Step 3:** Implement `PerfGuard`, then build the scene to match `docs/design/phase8-mockups/core.png`: central channel, left and right frame stacks of 6 pills above and below the chamber (lit outward from the chamber), 3 matter tabs on top and 3 antimatter tabs below, two `FlowLine` streams, a chamber `ColorRect` with `core_reaction.gdshader` (uniforms `intensity`, `phase`, `pulse_k`, `flicker`, `tint`), a ring of dashed `FlowLine`s for the forcefield, particles per ADR 0005, and the plasma exit as `FlowLine` into two trunk lines. Fault flickers the failing injector tab and thins the anti stream. `contained` tints the chamber red and thickens the field. `lost` whites out and sets `clock.hold = true`. `_process` feeds `perf` only while the clock is moving; when `perf.degraded` the view stops its emitters and flicker (flow and glow stay).
- [ ] **Step 4:** Run the same command; expect green, 0 orphans.
- [ ] **Step 5: Commit** `Phase 8: CoreView and reaction shader`.

### Task 7: FlowMap and layout

**Files:**
- Create: `ui/anim/flow_map.gd`, `ui/anim/flow_layout_1701d.json`
- Test: `tests/ui/test_flow_map.gd`

**Interfaces:**
- Consumes: `FlowModel.topology/conduit/coolant/plasma` (Task 4), `FlowLine` (Task 5), `AnimClock` (Task 3).
- Produces: `class_name FlowMap extends Control` with
  `var host: Node`, `var clock: AnimClock`,
  `func build(ship: Dictionary, layout: Dictionary) -> void`,
  `func apply(snap: Dictionary) -> void`,
  `func set_layer(layer: String, on: bool) -> void` (`"eps"`, `"coolant"`, `"plasma"`),
  `func line_state(id: String) -> String`, `func select_id(id: String) -> void`, `signal component_selected(id: String)`,
  `static func layout_gaps(ship: Dictionary, layout: Dictionary) -> Array[String]`.
- Layout file: `{ "size": [w, h], "nodes": {id: {x, y, w, h, label}}, "routes": {conduit_id: [[x, y], ...]}, "coolant": {loop_id: [[x, y], ...]}, "plasma": {"port": [[x, y], ...], "stbd": [[x, y], ...]} }` in design units.

- [ ] **Step 1: Write the failing tests:** `test_layout_covers_ship_data` (`layout_gaps(ship, layout) == []` for the real files: every conduit id has a route and a node for each endpoint); `test_gap_names_missing_route` (delete one route from a copy; the result contains that conduit id; add a route for an id not in the ship data; the result contains it too); `test_states_from_snapshot` (overloaded `eps_sub_nacelle`, cut `ld_bussard_collector_stbd`, leaking `coolant_eps`: `line_state` gives `"overload"`, `"dead"`, `"leak"`); `test_layer_toggle` (`set_layer("coolant", false)` hides coolant lines only); `test_select_emits_once` (`select_id("eps_trunk_a")` emits `component_selected` once with that id); `test_empty_snapshot` (`apply({})` leaves every line `"dead"`, no error).
- [ ] **Step 2:** Run `scripts/run_tests.sh res://tests/ui/test_flow_map.gd`; expect FAIL.
- [ ] **Step 3:** Implement. Topology comes from `FlowModel.topology`; coordinates only from the layout file. Author the layout in the LCARS style of `docs/design/phase8-mockups/flow.png` but for all conduits: two columns of consumer pills, a design-space width of 1120 and whatever height fits (target at most 960), orthogonal routes with rounded elbows. Coolant routes shadow the trunks; plasma routes run from the core to each nacelle node. Coolant routes are drawn in `GREEN` (Paulo, Q7a). Add a drip icon on leaking coolant lines and a hit area per line and node for `select_id` (tap or click). Hubs and nodes show their name and `FlowModel.node_flow` in the ship's power unit (Paulo, Q7b C: no percentage, they have no rating); the details card (read-only: id, load against rated, state, heat, one-line hint) is part of the map and does not send commands. Desktop: the map scrolls vertically inside the panel; phones: fit to width with pan and zoom.
- [ ] **Step 4:** Run the same command; expect green.
- [ ] **Step 5: Commit** `Phase 8: FlowMap and 1701-D layout`.

### Task 8: Panels, registration and warp core embed

**Files:**
- Create: `ui/panels/anim_panel.gd`, `ui/panels/panel_core_cutaway.gd`, `ui/panels/panel_core_cutaway.tscn`, `ui/panels/panel_flow_map.gd`, `ui/panels/panel_flow_map.tscn`
- Modify: `ships/1701d.json` (`panels`: add `core_cutaway` and `flow_map` with `title` and `components`), `ui/sim_host.gd` (`PANEL_ORDER`: `core_cutaway` right after `warp_core`, `flow_map` right after `eps`; Paulo, Q3 B), `ui/panels/panel_warp_core.gd` (embed a compact `CoreView` of about 160 dp in `_build_extra` with a collapse toggle: expanded on desktop and landscape, collapsed by default on a phone in portrait; Paulo, Q6 B), `ui/panels/station_menu.gd` only if the menu does not follow `SimHost.panel_ids()`
- Test: `tests/ui/test_ui_phase8.gd`

**Interfaces:**
- Consumes: `CoreView` (Task 6), `FlowMap` (Task 7), `AnimClock` (Task 3), `UiSettings`, `UiScale`; panel scenes load as `res://ui/panels/panel_<id>.tscn` with `host`, `kit` set before entering the tree (see `ui/main.gd`).
- Produces: `class_name AnimPanel extends Control` with `var host: Node`, `var kit: WidgetKit`, `var panel_id: String`, `func capture_state() -> Dictionary`, `func restore_state(d: Dictionary) -> void`, `func restore_scroll(d: Dictionary) -> void`. Mirror what `main.gd` calls on `PanelBase` for rebuild; panel ids are `core_cutaway` (title "Core cutaway") and `flow_map` (title "Flow map").

- [ ] **Step 1: Write the failing tests** (patterns from `test_ui_phase7.gd`: `P6`, `FakeRuntime`, `SIZES`, `SubViewport`): `test_station_menu_lists_new_panels` (`host.panel_ids()` contains both ids with the titles above); `test_panels_instantiate_at_all_sizes` (each panel at `desktop`, `landscape`, `portrait`: no script error, no clipped or truncated caption using the same checks as the Phase 7 tests); `test_text_scale_1_6_no_clipping` (the same at `UiSettings.set_text_scale(1.6)`); `test_reduced_motion_live` (open flow map, `set_reduced_motion(true)`: shader `still` true and `clock.phase` unchanged after `_process(1.0)`; set false: phase advances); `test_rebuild_keeps_state` (flow map: layer off and a selected id survive `capture_state` then a fresh instance's `restore_state`); `test_no_orphans_after_switching` (switch between all panels 20 times, free, GdUnit reports 0 orphans); `test_panel_order` (`host.panel_ids()` has `core_cutaway` directly after `warp_core` and `flow_map` directly after `eps`); `test_warp_core_panel_embeds_compact_core` (`CoreView` found in the warp core panel with `compact == true`, about 160 dp high; the toggle collapses and expands it; default collapsed in phone portrait, expanded at desktop and landscape sizes); `test_flow_map_details_card` (select an id: the card shows id, load, state, heat and a hint, and sends no command); `test_old_save_refused_with_reason` (a save whose `data_hash` is from the previous ship file fails `load_slot` with `load_error` non-empty, running game untouched).
- [ ] **Step 2:** Run `scripts/run_tests.sh res://tests/ui/test_ui_phase8.gd`; expect FAIL.
- [ ] **Step 3:** Implement the panels (each builds its view, sets `host`, owns one `AnimClock`), edit the `panels` map (components of `core_cutaway` are the warp core, injector, constrictor and dilithium ids of the `warp_core` entry; of `flow_map`, the ids of every conduit endpoint), and embed the compact core view. Fix any Phase 7 test that pins the old data hash or the old panel count.
- [ ] **Step 4:** Run `scripts/run_tests.sh res://tests/ui` (whole directory); expect 0 failures, 0 orphans. Run `scripts/check_sim_purity.sh` and `python3 -I scripts/check_ship_sources.py`; expect OK.
- [ ] **Step 5: Commit** `Phase 8: core cutaway and flow map panels`.

### Task 9: Ledger rows and screenshot driver

**Files:**
- Modify: `docs/sources.md` (rows `D-ANIM-001` onward, columns as `D-UI-001`)
- Create: `scripts/shoot_anim.sh`, `scripts/shoot_anim.gd`
- Create: `docs/screens/anim/` (PNG output)

- [ ] **Step 1:** Add one ledger row per tuning value used in code: `LOOP_SECONDS` 2.4, dash period 16 px, dash speed per kind, overload speed boost, lit-frame mapping, particle budgets (full, compact, map) from ADR 0005, pulse rates, pause-when-hidden, `PerfGuard` limit 33 ms and window 3 s, compact core strip height 160 dp. Status `estimate`, source "none (game design)". Run the duplicate check from Global Constraints; expect no output.
- [ ] **Step 2:** `shoot_anim.gd` is a `SceneTree` script that loads the panels with the fixture runtime, sets `AnimClock.hold` and phase 0.22, applies a named state, waits 3 frames and saves the viewport; `shoot_anim.sh` runs it under `xvfb-run -a` for both views at 1280x720 and 2160x1080 (density 2.5 via `UiScale.set_override`) in these states: cold, running, Warp 9.6, coolant leak, injector fault, breach contained, reduced motion, degraded (guard tripped).
- [ ] **Step 3:** Run `scripts/shoot_anim.sh`; expect exit 0 and the PNGs in `docs/screens/anim/`; open every PNG and look at it; fix and re-shoot what is clipped, overlapping or blank.
- [ ] **Step 4: Commit** `Phase 8: ledger rows, screenshot driver and screenshots`.

### Task 10: Final verification, review and PR

- [ ] **Step 1:** Run each command with `set -o pipefail`, its own log file and the real exit status: `scripts/install_godot.sh`, `scripts/install_gdunit4.sh`, `scripts/check_sim_purity.sh`, `python3 -I scripts/check_ship_sources.py`, `scripts/selftest_checks.sh`, `scripts/run_tests.sh` (full suite), `scripts/setup_android.sh`, `scripts/export.sh linux`, `windows`, `android`. Record the table in the Phase 8 entry of `docs/progress.md` with "Not verified" items (emulator, phone performance, Windows and Android runtime) and the Xvfb frame-time baseline.
- [ ] **Step 2:** One fresh reviewer on `git diff main...HEAD` (code-review skill, high effort); fix confirmed findings; re-run the changed directories and the full suite on the final tree.
- [ ] **Step 3:** Push, open the PR against `main`, subscribe to its activity, and make CI green. Final report: changes, commands with results, blockers, "not verified" list.

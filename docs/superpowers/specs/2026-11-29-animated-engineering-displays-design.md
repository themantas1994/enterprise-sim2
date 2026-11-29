# Animated engineering displays: design

Status: approved by Paulo, 2026-11-29 (plan: `docs/superpowers/plans/2026-11-29-animated-engineering-displays.md`). Becomes the main work of Phase 8; the optional extras (LAN
multi-station mode, scenario editor, signed Android release) move to an optional Phase 9.

## Intent and why

Every panel today is rows, bar gauges and readouts. The only motion is the alert banner blink. Paulo wants the
engineering console to feel alive: to see plasma, EPS power and coolant moving through the ship, and to see the
warp core itself working, including the matter/antimatter reaction. The animation must also be readable: a leak,
an overloaded conduit or a faulty injector has to show in the picture, not only in a number.

Two new displays, both wanted:

1. **Core cutaway**: the warp core, fully animated.
2. **Flow map**: a ship-wide view of EPS, coolant and plasma flow.

Look reference (Paulo's image): vertical core of stacked pills with a bright ring at its centre, a horizontal beam
leaving the ring, peach and tan conduits with rounded elbows, blue and lavender readout blocks, numbers down the
side. It sets the layout language only. All artwork is drawn from scratch (PLAN.md section 10: no show images).

## Goals

- G1 Core cutaway: matter and antimatter injector streams converge on the reaction chamber; the chamber glow, the
  dilithium frame, the forcefield ring and the plasma exit toward the EPS trunks all follow the sim state: cold,
  start-up stages, running, stalled, injector fault, breach contained, breach uncontained, ejected.
- G2 Flow map: the ship's EPS network from producers through trunks, hubs and nodes to consumers; the coolant
  loops; the nacelle plasma feed. Layers can be switched on and off.
- G3 Flow is readable: direction, rate and trouble (overload, leak, dead line, isolated loop) each show in the
  picture. Tapping a line or node selects that component, as in the other panels (dropped if it proves costly).
- G4 Reduced motion shows a still picture that carries the same information by shape (direction chevrons, line
  width, hatching, outline style), not by motion or colour alone.
- G5 Works at 1280x720, on a 6-inch phone in landscape and portrait, at text scale 0.8 to 1.6, and survives the
  resize and rotation rebuild of Phase 7.
- G6 `sim/` behaviour is unchanged. Both views read snapshots only (`SimHost.snapshot` and `prev`).

## Non-goals

- No new gameplay, faults or sim values. No simulated plasma network (see "Calls I made", C1).
- No 3D, no video, no show artwork, no new audio.
- No flow strips inside the existing EPS and coolant panels in this phase; they can reuse the same pieces later.

## Anti-goals

- Pretty but unreadable: animation that hides numbers or makes states harder to tell apart.
- A picture that disagrees with the sim (flow shown on a dead conduit, reaction glow with the core off).
- Screenshot and test flakiness from free-running particles and shaders.
- Frame drops on phones that make the console harder to use.

## Constraints

- Godot 4.7.2, `gl_compatibility` renderer (desktop and mobile), GDScript, existing TNG theme and widget kit
  (`ui/themes/tng/`, `ui/widgets/`, tokens in `TngTokens`).
- `scripts/check_sim_purity.sh` stays green; no `sim/` import of UI.
- `UiSettings.reduced_motion`, `text_scale` and the rebuild on resize and rotation are honoured.
- Every new tuning value is a ledger row (`estimate`, ids `D-ANIM-###`; check duplicate ids by hand, the checker
  does not find them). All checks, tests and CI stay green.
- The Android emulator needs /dev/kvm, which cloud sessions lack: phone performance is "not verified" and must be
  reported so.

## Approaches considered

1. Code-drawn views (`_draw()` controls). Sharp at any size, theme-token friendly, trivially deterministic; a lot
   of drawing code.
2. **Scene nodes with particles and shaders** (Line2D, particles, flow shader). **Chosen by Paulo.** Richer glow,
   sparks and flowing light; harder to test headless, less repeatable in screenshots, heavier on phones.
3. Hybrid of 1 with one glow shader. Not chosen.

Risks accepted with option 2, and how the design contains them:

- Repeatability: every shader takes its animation phase as a uniform set from script (never `TIME`); particle
  emitters use a fixed seed and can be paused and stepped. Tests and screenshots set the phase explicitly.
- Phones: a particle budget per view (set by the builder, ledger row), emitters stop when the panel is not
  visible, particles are off under reduced motion, and the Xvfb software-GL frame time is reported as a proxy.
- Compatibility renderer: the builder first runs a small spike (one flow line, one emitter) under Compatibility
  and picks CPU or GPU particles from the result.

## The design

Scenes and code live in `ui/anim/` (new); view-model logic is separate from nodes so it can be tested headless.

- **`FlowModel`** (pure functions, no nodes): snapshot (and `prev`) to a view model. Per EPS conduit: direction from
  the sign of `power`, rate from `load`, state from component state and heat. Per coolant loop: `flow`, `level`,
  `leak_rate`, `isolated`, `refilling`. Per core: stage, `ratio` against `ratio_target`, `chamber_k`,
  `pressure_kpa`, `forcefield`, `alignment`, `matter_usable`, `antimatter_usable`, `fault_active`, `breach`.
- **`FlowLine`** scene: a Line2D with a flow shader (scrolling dashes, speed and density from the model, phase from
  script), direction chevrons that stay under reduced motion, overload hatching, a leak icon.
- **`CoreView`** scene: the cutaway. Injector columns left and right with streams that converge on the chamber,
  a pulsing chamber glow shader (intensity from core load, pulse rate from pressure, flicker from misalignment or
  fault), dilithium frame segments that light by stage, forcefield ring, coolant jackets, and the plasma exit
  feeding two trunk lines. Breach shows a warning state; uncontained breach whites out and freezes.
- **`FlowMap`** scene: built from `ShipData` conduits (`from`, `to`), so topology follows `ships/1701d.json`.
  Coordinates come from a hand-authored layout file `ui/anim/flow_layout_1701d.json` with orthogonal routes and
  rounded elbows in the LCARS style. A test fails when a conduit or consumer has no route.
- **Layers**: EPS (all conduits), COOLANT (loops, level, leaks), PLASMA (core to nacelles; presentation only).
- **Panels**: two new station-menu entries, "Core cutaway" and "Flow map", on the usual `PanelBase`. The Warp core
  panel also shows a compact `CoreView` at the top (one scene, used twice).
- **Animation clock**: one phase accumulator advanced in `_process`, scaled by model values and eased toward the
  latest snapshot over the tick interval; frozen under reduced motion and when the panel is hidden.
- **Portrait and phone**: the map keeps its layout, fits to width and can be panned and zoomed; layer buttons sit
  above it. Labels stay legible at the minimum text scale.

## Acceptance (for the plan to turn into checks)

- Headless tests for `FlowModel` (state tables for the core stages, a leaking loop, an overloaded and a dead
  conduit) and for scene instantiation without errors; the layout-coverage test; reduced motion yields frozen
  phase and visible chevrons.
- Xvfb screenshots (frozen phase) of both views at 1280x720 and 2160x1080, in these states: cold, running, Warp
  9.6, coolant leak, injector fault, breach contained, reduced motion; all viewed.
- `check_sim_purity.sh`, `check_ship_sources.py`, `selftest_checks.sh`, `run_tests.sh`, exports for linux,
  windows and android, CI green.

## Calls I made (for Paulo to check)

- C1 The plasma layer is presentation only: the sim has no plasma network, so plasma flow is derived from warp
  factor, injector state and the nacelle section. Simulating one would change gameplay and is out of scope.
- C2 Extras move to an optional Phase 9; PLAN.md sections 4 and 8 and the Phase 8 prompt are amended after approval.
- C3 No flow strips in existing panels; tapping a flow line selects its component (droppable).
- C4 Performance bar: 60 fps desktop, 30 fps or better on a mid-range phone; the second is not verifiable here.
- C5 Reduced motion is the only effects switch the player sees; no separate quality setting. Amended 2026-11-29 (Paulo, Q8 B): the core view
  also downgrades itself, see C7.
- C6 The two new panels are added to the `panels` map in `ships/1701d.json`, which changes the ship-data hash stored in
  saves: saves made before this phase are refused once, with the existing reason message. No sim value changes.

- C7 Paulo's answers of 2026-11-29 (progress.md, Phase 8 Decisions): inline execution; panels in the ship data (old saves refused once);
  `core_cutaway` after `warp_core` and `flow_map` after `eps` in the station order; every consumer drawn by name (map scrolls on desktop,
  fit to width with pan and zoom on phones); tap selects and shows a read-only details card; the compact core view in the Warp core panel
  has a collapse toggle (collapsed by default on a phone in portrait); coolant lines are green, not pale blue; a core-view readout without a
  sim source is dropped only after asking Paulo (hubs and nodes: Q7b C, they show the power passing through them in the ship's power unit, not a percentage); automatic downgrade: when the core view's average frame time stays above 33 ms for
  3 seconds it drops to flow only (no particles, no flicker) and stays there until the view is rebuilt. The map has no particles and is
  not downgraded. Particle budgets come from ADR 0005.

## Left to the builder

Particle counts and budgets, shader code, node structure, exact colours from the token palette, easing constants,
panel and file names inside `ui/anim/`, the layout file's coordinates, CPU or GPU particles after the spike.

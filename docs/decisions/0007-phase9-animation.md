# ADR 0007: Phase 9 animated strips (AnimView, models, shot files, budgets)

Status: accepted 2026-11-30 for Phase 9, part A. Builds on ADR 0005 (CPU particles, fixed seed, AnimClock phase, PerfGuard) and the Phase 8 design.
Paulo's answers (progress.md, Phase 9 Decisions): nine animations plus the shields on the Master Systems Display, same particle scale as Phase 8.

## Decisions
1. **Strips inside existing panels, no new panel ids.** Each view sits in an `AnimStrip` (collapsible, open on desktop and phone landscape, collapsed in portrait,
   state kept through the rebuild) above the controls that drive it: Shields (A1), Warp core and Core cutaway (A2, existing views), Impulse (A3), Flow map (A4,
   existing), SIF/IDF (A5), Nacelles (A6), Deflector (A7), Weapons (A8), Fuel (A9), Master Systems Display (compact shields). The panel key lists do not change.
2. **Model and view are separate.** A pure `<Name>Model` (static `view(snap, prev) -> Dictionary`, never throws, valid for `{}`) is tested without nodes; the view is an
   `AnimView` subclass that implements `compute`, `paint` and `wants_particles`. `FlowModel` stays the source for conduit and core values (A2 and A4 extend it).
3. **Code-drawn shapes, not new shaders.** The new views paint with `_draw()` from the model and the `AnimClock` phase (lines, arcs, polygons, text). No shader reads
   `TIME`; a still picture is the same code with the clock held. Particles only through `AnimView.make_particles` (CPUParticles2D, seed 1701, 30 fps, preprocess = lifetime).
4. **Budgets (Paulo: same scale as Phase 8).** At most 24 particles in a full view and 10 in a compact strip (ledger D-ANIM-022, D-ANIM-023); a model without particles
   uses 0. Every strip is compact; the Core cutaway and Flow map keep their Phase 8 budgets (24, 0). `PerfGuard` runs in every `AnimView` (33 ms over 3 s drops particles and
   flicker, latches until the view is rebuilt). Software-GL frame time says nothing about phones: "not verified".
5. **Change between snapshots is the only event source.** A ripple, a shot or a failover is detected as `snap` against `prev`; the sim gets no animation field. Where
   the sim lacks a value (per-engine reactor state) it is added to `sim/` with a test first (ADR 0003 pattern, `ship.reactors`, design spec).
6. **Every state also by shape**: outline weight and style (solid, dashed, hollow), hatching, chevrons, icons and text, never colour alone; Antonio and the LCARS tokens.
7. **Screenshots** come from `scripts/shots/*.gd` entries (state name, panel, snapshot patch, optional previous patch, reduced motion, degraded) run by
   `scripts/shoot_phase9.gd` inside `scripts/shoot_anim.sh`; adding a state never touches the driver.

## Ledger id ranges (parallel workers, no collisions)
D-ANIM-022..029 base (Orson); 030..059 shields, SIF/IDF, nacelles (Lyra-1); 060..089 deflector, weapons, pods (Lyra-2); 090..109 core heating and EPS heat (Orson);
110..119 reactors. Workers write their rows to `docs/ledger_pending_<name>.md`; Orson appends them to `docs/sources.md` when merging and deletes the file.

## Consequences
- Seven new strip views and nine models; tests per model for idle, normal, stressed, failed, lost, hidden, reduced motion and degraded.
- The compact core strip of the Warp core panel keeps its own code (not converted to AnimStrip) to avoid a risky rewrite; a note in `core_view.gd` stays.

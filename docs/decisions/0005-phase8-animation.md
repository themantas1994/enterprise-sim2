# ADR 0005: Phase 8 animation rendering (particles, shaders, budgets)

Status: accepted 2026-11-29 for Phase 8. Builds on ADR 0001 (Godot 4.7.2, Compatibility renderer). Engine facts are ledger rows
ENG-GODOT-034 to 037 (measured in the spike below); tuning values become `D-ANIM-###` rows in Task 9.

## Spike (Task 2)
A scratch project (not committed) ran windowed under `xvfb-run` with `--rendering-driver opengl3`, `gl_compatibility`, Mesa 25.2.8
llvmpipe (software GL, OpenGL 4.5 core), 1280x720, vsync off. It had 40 `Line2D` with a `canvas_item` shader (uniform `phase` set from
script) and one emitter.
- Shader on `Line2D`: works. `UV.x` needs `Line2D.texture` set and `texture_mode = LINE_TEXTURE_STRETCH`; then it runs 0..1 along the
  line, so the shader takes the line length in px as a uniform (ENG-GODOT-034). Dashes beside a 4 px jog looked slanted: Task 5 checks it.
- Particles: `CPUParticles2D` and `GPUParticles2D` both render. With `use_fixed_seed`, `seed`, `fixed_fps 30`, `preprocess`,
  `speed_scale 0` and `restart()`, two runs of each gave byte-identical screenshots (ENG-GODOT-036). `amount` 0 is an error: stop an
  emitter with `emitting = false`.
- Free-running particles are not repeatable between runs, as expected; stills must use the frozen recipe above.

## Decisions
1. **CPUParticles2D, fixed seed.** GPU particles also passed the plan's two conditions, but those only allow GPU, they do not require
   it. CPU wins: the budgets are small (at most 24 particles), the CPU simulation does not depend on the GPU driver, and GPU particles
   in the Compatibility renderer on phones cannot be tested here (no /dev/kvm). Frame time did not separate them (below).
   Recipe for stills (tests and screenshots): `use_fixed_seed = true`, `seed` constant, `fixed_fps = 30`, `preprocess` set,
   `speed_scale = 0` then `restart()`. Running views use `speed_scale = 1`.
2. **Particle budgets per view** (ledger rows in Task 9): full core view 24, compact core view 10, flow map 0. All emitters stop
   under reduced motion, when the view is hidden, when the core is cold or ejected, when the core is lost (frozen), and when the
   `PerfGuard` has tripped.
3. **Baseline, not a target** (ENG-GODOT-037; mean of 300 frames, two runs each, ms):

   | case | CPU particles | GPU particles |
   |---|---|---|
   | 40 lines, 0 particles | 5.0, 5.1 | 5.0, 5.1 |
   | 40 lines, 24 particles | 4.6, 5.1 | 4.9, 5.2 |
   | 40 lines, 48 particles | 5.3, 5.2 | 5.3, 5.1 |
   | 0 lines, 0 particles | 3.4 | |
   | 44 lines, 0 particles (map size) | 5.3 | |

   Software GL is fill-bound here, so the particle cost is inside run-to-run noise (about 0.5 ms). The number says only that a
   cheap scene is far below 33 ms on this machine; it says nothing about a phone.
4. **Automatic downgrade (Paulo, Q8 B, amends design decision C5).** `PerfGuard` keeps the last 3 s of frame deltas; when the window is
   full and the mean is above 33 ms, the core view (full and compact) stops its emitters and flicker and keeps flow and glow. It counts
   only frames in which the clock is moving, latches until the view is rebuilt, and is not used on the flow map. The limits (33 ms, 3 s)
   are Paulo's choice, not measured values. Under Xvfb the guard is not expected to trip; the screenshot driver forces it for the
   "degraded" state.

## Consequences
- Phone performance is not verified: no emulator and no device. The guard is the runtime safeguard; the report says "not verified".
- Shaders never read `TIME`; the phase is a uniform set from `AnimClock` (ENG-GODOT-035), so tests and screenshots are repeatable.
- If a later device test shows CPU particles too slow, the budget rows are the first lever, then GPU particles behind the same API.

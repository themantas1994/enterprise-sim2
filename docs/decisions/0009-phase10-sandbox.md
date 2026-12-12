# ADR 0009: Phase 10 engineering sandbox (Free Play options, clock, selection, trends)

Status: accepted 2026-12-06 for Phase 10. Builds on ADR 0004 (save format, Free Play), ADR 0005 and ADR 0007 (animation rules). Paulo's brief: make Free Play the
main way to play: choose the start, set your own goals, run the equipment, watch the ship respond. Scope is Free Play only; the nine scenarios are untouched.

## Decisions
1. **The options belong to the sim, the clock does not.** `ShipRuntime.start_free_play(seed, config, fault_mode)` takes a starting configuration
   (`cruise`, `cold_aux`, `warp_ready`) and a fault mode (`seeded`, `quiet`, `manual`); `FreePlaySystem` keeps both (`start_config`, `fault_mode`), so a reset
   after a save and a load repeats the same experiment. Pause, step and the 1x/2x/4x speed live in `SimHost` and are never saved: the sim only ever sees its fixed
   0.1 s step, so the same commands at the same ticks give the same ship at any speed (tested at 1x, 4x and a mixed pause-and-resume plan).
2. **Configurations reuse what exists.** `cruise` is the ordinary start. `cold_aux` applies `ScenarioColdStartAux.prepare()` and its auxiliary deuterium supply without
   keeping the scenario object, so the dark ship is playable with no objectives, timer or defeat (the three start-up steps are the ordinary commands). `warp_ready`
   is `cruise` with `core_set_mode warp`; the player still sets the warp factor.
3. **Fault modes.** `seeded` is the old behaviour bit for bit (default arguments change nothing; checked by test). `quiet`: no fault is ever raised, normal rules still
   apply. `manual`: no random faults, the player injects. Injection is accepted in `manual` and `seeded`, refused in `quiet` with a reason. The mode can be changed on a running
   sandbox (`sandbox_fault_mode`).
4. **Manual faults are ordinary free-play faults.** `sandbox_fault {kind, target}` (a player command, logged as an order) creates a normal fault record with no warning lead
   and the next update applies it through the same `_apply` as a seeded fault: `coolant_leak` = the free-play leak damage on `coolant_core`; `nacelle_injector` = the free-play
   injector rate on one nacelle; `eps_conduit_cut` = `damage 100` on one intact conduit (as the generator and computer-core faults). The same preconditions apply, the
   same resolution and second-warning tracking run, and a refusal says why. The random draw keeps its own `FAMILIES` list and generator, so manual faults never shift a seeded sequence.
5. **No new game-tuning value.** Nothing is added to `ships/1701d.json` (that would change `ship_sig` and orphan every save, panels included). The injections reuse the
   existing `free_play.*` estimates (D-FREE-003, D-FREE-007; the conduit cut uses the loss amount of D-FREE-004). The speeds 1/2/4, the per-frame wall budget, the trend
   sampling (every 5 ticks, 300 samples, 60 markers) and the 10 percent allocation step are presentation values, not ship values, and need no ledger row.
6. **Save compatibility.** `FreePlaySystem.load_state` fills `fault_mode` and `start_config` with their defaults when a save lacks them (tested by stripping them from a
   real save); version 2 saves stay version 2.
7. **UI state stays out of the sim.** `SimHost` owns the clock, the `TrendStore` (history and markers; cleared by any new run or load) and the selection. The shell gets
   a `SandboxBar` (visible while Free Play runs or the game is paused) and a `Sandbox` screen; the Sandbox panel is not a ship panel (the panel map is part of ship data).
8. **One selection dock, two homes.** `SelectionDock` shows delivered against requested power, integrity and temperature, the conduits that feed the selection, the loads
   behind it and the idle routes that could take over (`FlowModel.relations`, pure), a power and a temperature trend with markers (triangle: your command, cross: fault,
   bar: warning, ring: resolved), and the controls: isolate or restore a conduit, allocation and priority of a consumer, and the way to the owning station. Commands go through
   `host.send`, so the sim validates them and refuses with a reason. The flow map panel carries the dock with commands; the station panels (MSD, EPS and the others) carry it
   without the commands that their inspectors already have. The map halos the same relations: thick blue = feeds, thick peach = loads, thin lavender = idle route.
   Available and carrying are told apart by the solver's conduit power (a usable conduit with no power is "idle route"); cut and destroyed conduits are never offered.
9. **Animation.** The EPS flow, the stopped (dead) conduit, the backup route picking up, the coolant levels, leaks and isolation, and the separate port and starboard nacelles
   already animate from snapshots (ADR 0005, 0007). Phase 10 adds the grid power per nacelle (panel readout and model fields) and the warp limit (`NacelleModel.limit`:
   plasma purge with its countdown, throttleback to the sustainable warp, falling stress) as words in the nacelle view and a panel readout, so a still picture and reduced motion
   carry the same facts. No new particles or shaders.

## Not done, on purpose
No separate trend screen, no per-component trend export, no new fault families (generator, computer core and fire stay random-only), no sound for the clock.

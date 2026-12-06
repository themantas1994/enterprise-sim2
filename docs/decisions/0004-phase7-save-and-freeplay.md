# ADR 0004: Phase 7 save, load and free-play interface (sim/ and ui/)

Status: proposed 2026-11-29 for Phase 7 (Kit writes sim/ and ships/, Lyra writes ui/). Builds on ADR 0001 and 0003. If this
file and the code disagree on a mechanic, the code wins; report the conflict in two lines. Decisions D6 to D8 are Paulo's
(progress.md, Phase 7). 1 tick = 0.1 s (10 per second). Every rate, time and threshold below is an `estimate` ledger row
(D-FREE-001..008, added to docs/sources.md and ship data `systems.free_play.*`, source "estimate" with a reason); none is a
manual value. Ledger ids cited from the manual (D-MODE-*, D-DEST-*, D-FIRE-*, D-SIF-*) were checked to exist in docs/sources.md.

## 1. Save format

`ShipRuntime.save() -> Dictionary` and `static ShipRuntime.from_save(d: Dictionary, ship_data_raw: Dictionary = {}) -> ShipRuntime`
(`ship_data_raw` empty = load `DEFAULT_SHIP`, as `create`). The dictionary is JSON-safe; floats are bit-exact because all state
travels in one base64 `var_to_bytes` blob, as in `Sim.save` (seed and rng states are strings, 64-bit safe).

| key | content |
|---|---|
| `version` int (2), `kind` "ship_runtime", `ship_id` (ship file `registry`), `ship_sig` (SHA-256 of the flattened ship data with sorted keys: source notes cannot change it) | null on any mismatch; `ShipRuntime.load_error` starts with `unsupported save` (another version, another ship, changed ship data) or `damaged save` (corrupt or hostile). Version 1 (`data_hash` of the raw file) is carried over by `SaveMigration`: a save of the current ship definition is relabelled, a save made with the ship file of main at 14bc813 is laid over a fresh current ship (new components and system variables start fresh), any other version-1 save is unsupported |
| `seed`, `rng_seed`, `rng_state` | strings: `seed_value`, `rt.rng.seed` (= `seed_value ^ 0x1701D` at a start), `rt.rng.state` |
| `tick` int, `sim` | `sim.save()` of the core (its own version, ship dict and rng); `tick` must equal `sim.tick` |
| `state` | base64 blob of one Dictionary with the members below |

Blob members: `systems` {script class name: `save_state()` of each ShipSystem incl. the new `free_play` system}; `setpoints`,
`sent_out`, `sent_demand`, `sent_priority`, `scales`, `managed_demands`, `destroyed`, `destroyed_reason`, `ship_events`,
`log_entries`, `missing_tunes`, and `scenario` (null, or `{id, vars}`; `vars` = every script variable of
the scenario object except `_rt`). Free-play state is the `free_play` system's variables (section 2). Ship data (components,
tunings, panels) is never saved: it comes from the ship file, so a ship file edit between save and load is the player's risk,
checked only by `ship_id` and by `Sim.from_save` (component set must match what the ship data builds).

- Generic persistence: `ShipSystem.save_state() -> Dictionary` and `load_state(d) -> bool` use the script property list
  (`PROPERTY_USAGE_SCRIPT_VARIABLE`), skipping `rt`, `_rt` and every name starting `_c_`. A static helper does the same for
  scenarios. Values must be variant-encodable (no Object); `load_state` checks each key exists and `typeof` equals the
  default's, else false. Part B renames existing cache variables (references, lookups, `_snap` copies) to `_c_*`.
- Rebuild after load: `from_save` builds a fresh runtime with `create_from_data` (systems and `_defs` from the ship file),
  replaces `sim` with `Sim.from_save(d.sim)`, overlays each system's `load_state`, sets `_snap = sim.snapshot()`, then calls
  `after_load(snap)` (new no-op hook on ShipSystem) so a system rebuilds its `_c_*` caches. The scenario is recreated with
  `ScenarioRegistry.create(id)`; `prepare()` IS replayed on a copy of the ship data (so the runtime's component definitions match the scenario's start state) and `setup()` is NOT (its effect is in the sim state and the saved
  variables); `_rt` is set to the runtime.
- Failure: any malformed, wrong-version, wrong-`ship_id`, changed-ship-data or wrong-shape save returns null (types and keys of fixed structures, finite numbers, ids that exist, dynamic structures checked by `validate_state`); the half-built runtime is
  `dispose()`d; `from_save` is static and never touches an existing runtime or `SimHost`.
- Invariant (tested for the nine scenarios and for free play, several seeds): run a command log to tick N, `save()`, load,
  step M more with the same remaining commands: every `snapshot()` equals (`==`) the uninterrupted run's, also when the save
  passes through `JSON.stringify` and `JSON.parse_string` first.

## 2. Free play

`ShipRuntime.start_free_play(seed_value: int = -1) -> bool` resets the ship exactly like `start_scenario` (state rebuilt from
the ship file, no scenario), sets `rt.rng.seed` to `seed_value` (-1 keeps the current `seed_value`), activates the system
`FreePlaySystem` (a ShipSystem, inactive until started) and returns false, touching nothing, on an invalid runtime.
Why a system and not a scenario class: a scenario has win, lose and a timer, free play has none; a ShipSystem gets
`update/post`, `section()` and the generic save for free, and `snap.ship.scenario` stays `{}`. `start_scenario` ends free play.

Fault draws use the free-play generator only (seeded `seed ^ 0xF4EE`, state saved in `fp_state`; `rt.rng` is not used, so a diagnostic or Borg draw cannot shift the faults), the same number of draws per decision whether or not a family is eligible (order: family,
target, gap), so the same seed and the same commands give the same faults; the generator state is saved. At most
one unresolved fault at a time (hard-coded, D-FREE-002); first fault after `grace_ticks`; gap = `min_gap + exponential(mean_gap)`.
Each fault is two-stage: a `free_play_warning` ship event `{id, family, target, lead_ticks, text}` at `warned_tick`, the effect
at `raised_tick = warned_tick + lead`, then, if the existing state crosses the escalation threshold unanswered, one
`free_play_escalation` event (the second warning) before anything destructive can happen. Ids `fp_001`, `fp_002`, ...

| family (D8) | raised by | precondition | warning lead (ticks) | survival response (player commands) | estimate and reason |
|---|---|---|---|---|---|
| coolant leak | `damage {target coolant_core, amount leak_damage 25}` (the scenario hook, smaller) | warp core online, `coolant_core` integrity 100 | 300 | `assign_team` on `coolant_core` and `coolant_refill` (do NOT isolate the core loop: it stops the cooling flow and the core passes 150 about 30 ticks after the effect, measured); within 600 ticks of the effect; second warning when core temp passes `esc_core_temp` 90 | D-FREE-003: slower than the 2 min of D-CORE-001 so the player has a margin |
| SIF/IDF generator loss | `damage {target, amount 100}` at the effect tick on one random healthy `sif_gen_*` or `idf_gen_*` | at least 2 generators of that set healthy | 300 | backup engages (D-SIF-025); `assign_team` on the lost generator within 1500 ticks, ladder stays below 3; never two sets lost at once | D-FREE-004: repair time is `dc` base, no manual value |
| computer core loss | `damage {target computer_core_p1, _p2 or _e1, amount 100}` at the effect tick | all three cores healthy | 300 | the survivors cover (D-COMP-006); `assign_team` on the core within 1500 ticks; secondary functions may drop meanwhile | D-FREE-005 |
| fire | `fire_ignite {zone, level 0.15}` (zone drawn from the three) | that zone level 0, not vented | 100 | `fire_contain {zone}` within 400 ticks (D-FIRE-001); second warning at level 0.5, `fire_isolate` (D-FIRE-002); vent only after `shelter_order` (D-FIRE-003) | D-FREE-006: D-FIRE-005 has no rates |
| nacelle injector fault | `nacelle_fault {target port or stbd, rate 0.0006}` (coil heat per tick) | nacelle attached, `injectors_closed` false | 600 (the `inj_alarm` flag shows later) | `set_warp 0` (a nacelle below half power only drops out of warp, D6), `nacelle_injector_set {value false}` within 600 ticks; FreePlaySystem then calls `inject_fault(side, 0)`; second warning at coil heat 0.6 | D-FREE-007: never a nacelle loss without both warnings |

No family raises a nacelle loss or a core breach itself; the only paths to them are the existing sim rules after an ignored
fault, and each such path passes the second warning (coil heat 0.6, core temp 90, fire 0.5) at least
600 ticks before the destructive state (D-FREE-008: guaranteed by the tuning and checked by the probe tests, not enforced in code); generator and computer faults raise a second warning after `slow_esc_ticks` 1200. Pacing: D-FREE-001 `grace_ticks` 3000, `mean_gap` 6000 (about 4 faults in
a simulated hour), `min_gap` 1800, D-FREE-002 one fault at a time. A fault whose target is no longer eligible when the lead ends (zone vented, injectors closed) is cancelled; a leak restores the coolant reserve to 60 percent (D-FREE-010). All are tuning starting points; Part B
may change them, never the testable rules below.

Measured in Part B (probe runs, ship flying Warp 5, scripted player; `tests/systems/test_free_play.gd`): the answer windows in
the table are the latest delays after the effect that still resolve the fault without destruction. Unanswered, the leak drains the
loop to 0 in about 1600 ticks, the core overheats (second warning at 90, about 1000 ticks after the effect; isolating the loop instead overheats it in about 30) and the existing D1
rule ejects it (no breach, no destruction in 3000 ticks); an unanswered fire reaches level 0.5 at +90 (second warning) and 1.0 by
+400 and destroys nothing in 3000 ticks (a fire has no destructive path in the current sim; its second warning is an urgency signal only); an unanswered injector fault (probes in `test_free_play_fixes.gd`) warns at +956 and loses the nacelle, and so
the ship at warp, at +2013 (Warp 5, cold nacelle); +673 and +1730 (Warp 5, warm); +234 and +1075 (Warp 9.6 at full core output, warm nacelle): at least 840 ticks between the warnings and the loss; generator and computer faults destroy
nothing. The player answers 100 ticks after the effect by default. A Warp 5 to 0 drop took about 100 ticks.

"Survivable" (tests): (a) every `raised_tick` has a `free_play_warning` at least its lead earlier; (b) for each family a
probe run with no response shows no destruction before `raised_tick + 600` and a `free_play_escalation` event before
any destruction at all; (c) a scripted player that applies the table's response (100 ticks after the effect) never sees `destroyed` in 36000
ticks (1 simulated hour) for each of 5 seeds (`test_free_play_long.gd`, about 2.5 minutes per seed, one test case each); (d) same seed twice gives equal fault logs.
A fault is `resolved` when its target is restored: leak = loop integrity 100 and no leak; generator or core = component
integrity 100; fire = zone level 0; injector = fault rate 0.

## 3. Snapshot keys (under `snap.ship`, always present, inactive defaults outside free play)

| path | type | notes |
|---|---|---|
| `freeplay` | `{active bool, seed int, faults_raised int, next_fault_ticks int, active_faults Array, facts {elapsed_ticks int, resolved int, last_warning String}}` | `next_fault_ticks` -1 while a fault is active or free play is off |
| `freeplay.active_faults[]` | `{id String, family String (coolant_leak, sif_idf_loss, computer_core_loss, fire, nacelle_injector), target String, raised_tick int (-1 until the effect), warned_tick int, resolved bool}` | the last 20, newest last; unresolved ones never drop out |
| `log` | existing | one line per raise: kind `free_play_fault`, id the fault id; warnings and escalations are events (and log lines) |
| `scenario` | `{}` | free play never fills it |

## 4. Carry-over items (Kit, sim/ and ships/; each removes its `documented_simplifications` entry)

| item | rule (ledger) | lives in | trace for the UI |
|---|---|---|---|
| Level 3/4 diagnostics | Yellow: Level 4 on primary and tactical systems (D-MODE-002); Red: Level 3 on warp propulsion at the start (D-MODE-006), Level 4 repeated every 5 minutes = 3000 ticks (D-MODE-007) | ModeSystem queues `diag_run` through ComputerSystem on alert change and a repeat timer (targets `systems.alert_auto.*`, D-MODE-028) | `computer.diag.running/last/queue_ids`, log kind `diag_auto` |
| torpedo priming | Yellow: one torpedo primed, launchers partial standby (D-MODE-019); Red: one per launcher armed with 1.5 kg (D-MODE-020), only if loaded | WeaponsSystem each tick while the effective mode is yellow or red (launchers need a loaded torpedo) | `weapons.torpedoes.<l>.primed/armed`, log kind `torpedo_auto` |
| Level 5 in Reduced Power | Level 5 analysis at the start of Reduced Power (D-MODE-027) | ModeSystem on entering `reduced_power` | `computer.diag`, log kind `diag_auto` |
| cold core at alert | a core in `cold` begins the 3-step start-up by itself at Yellow (20 percent) or Red (75 percent) and goes online when step 3 is done (D-WARP-032, D-WARP-033) | ModeSystem sends the existing `reactor_start`, `core_inject`, `core_pressurize` as each stage ends | `warp.step`, event `core_start_auto` |
| auto-destruct authority | the captain starts, the first officer (`xo`) confirms (D-DEST-001, D-DEST-002); `xo` may start only while the captain is unavailable, `ops` only while captain and `xo` are; `ops` confirms only while `xo` is unavailable or started it; an unavailable officer cannot act | WeaponsSystem `_autodestruct`; new command `officer_available {officer, value bool}` | `weapons.autodestruct.auth {started_by, confirmed_by, unavailable Array}`; a rejection `reason` names the order |

Entries removed from `documented_simplifications`: `alert_diagnostics`, `alert_torpedo_readiness`, `cold_core_at_alert`,
`autodestruct_authority`, `save_load_phase6`; `reduced_power_details` stays unchanged (it never listed Level 5). A new entry
`free_play_faults` records that fault rates are estimates. ADR 0003 section 7 (hooks, cold core, save) is superseded by this note.

## 5. Ownership

| owner | paths and duties | may not touch |
|---|---|---|
| Kit | `sim/`, `ships/`, all `snap.ship.*` keys, the save format, `FreePlaySystem`, free-play rules, ledger rows D-FREE-* in docs/sources.md, tests/systems, tests/scenarios, tests/*.gd | `ui/`, tests/ui |
| Lyra | `ui/`, tests/ui: file I/O for saves (`user://saves/<slot>.json`, JSON text of `save()` written to a temp file, then renamed), options file `user://settings.cfg` (`master_volume` 0..1, `muted`, `reduced_motion`, `alert_shapes`, `text_scale` 0.8..1.6, all UI-side only, never in a save), SimHost wrappers `save_slot(name)`, `load_slot(name)`, `start_free_play()`, audio, resize and rotation rebuild | `sim/`, `ships/`, tests/systems, tests/scenarios |

SimHost contract: `load_slot` calls `ShipRuntime.from_save`, swaps the runtime only when the result is non-null and returns
false otherwise (the running game is untouched); `start_free_play()` calls the runtime method and re-publishes the snapshot.
A change to a key or command listed here needs both owners; ask through the main session.

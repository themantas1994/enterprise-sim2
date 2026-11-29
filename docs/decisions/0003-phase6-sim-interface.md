# ADR 0003: Phase 6 sim interface (ids, snapshot keys, commands, panels, scenarios)

Status: implemented for Phase 6 (interface note 2026-11-28, amended with the implementation and the fix round 2026-11-29). Builds on ADR 0001 and 0002. If this file and `sim/core/sim.gd` or the header of
`sim/systems/ship_runtime.gd` disagree on a mechanic, the code wins; report the conflict in two lines. UI reads only the keys
below and writes only through `SimHost.send(cmd)`. "existing" = already in the snapshot or commands today. Values are `estimate`
(reason in the ship file) unless a ledger id is cited. Decisions D1 to D5 are Paulo's (progress.md, Phase 6).

## 1. Component ids (new; ship file junction, consumer or store; `hull` field saucer|battle for separation, cited as D-SEP-015)

| group | ids | ledger |
|---|---|---|
| nacelle coils | `nacelle_coil_port_01`..`_18`, `nacelle_coil_stbd_01`..`_18` (junction; injectors modelled per nacelle, not as ids) | D-NAC-001, D-NAC-012, D-NAC-017 |
| nacelle release | `nacelle_latches_port`, `nacelle_latches_stbd` (junction, 10 latches each) | D-NAC-009, D-NAC-010, D-NAC-015 |
| pod ejection | none new: ejection power is `warp_core_aux` (existing, `ship.warp.eject_ready`) | D-SAFE-005, D-SAFE-010 |
| SIF, IDF, shields per hull | existing `sif_grid`, `idf_grid`, `shield_grid` are now the saucer (primary hull) grids at `eps_node_saucer`; new consumers `sif_grid_battle`, `idf_grid_battle`, `shield_grid_battle` at `eps_node_engineering`; the generators and backups carry a `hull` by deck (`p` saucer; `s`, `e`, `np`, `ns` Battle Section) | D-SIF-001, D-SIF-002, D-IDF-001, D-IDF-002, D-SHLD-001..005, D-SEP-015 |
| Bussard | `bussard_collector_port`, `bussard_collector_stbd` (consumer), `bussard_tank` (store, Battle Section) | D-BUSS-002..006, D-BUSS-007 |
| RCS | `rcs_quad_p1`..`p4`, `rcs_quad_e1`, `rcs_quad_e2` (consumer) | D-RCS-001..003, D-RCS-007, D-RCS-009 |
| deflector, sensors | `nav_deflector` (existing consumer); `navdef_gen_1`..`_3` (junction); `navdef_saucer_1`..`_4`; `sensor_subspace`, `sensor_gravimetric`, `sensor_longrange` | D-NAVD-001..004, D-NAVD-010, D-NAVD-011, D-NAVD-014, D-NAVD-015 |
| tractor | `tractor_fore`, `tractor_aft`, `tractor_dorsal` (consumer) | D-TRAC-001..004, D-TRAC-008, D-TRAC-009 |
| separation | `latch_01`..`latch_18` (junction, 9 pairs), `sep_umbilicals`; the saucer EPS link `eps_sub_saucer` (existing) is cut at separation, so the graph splits in two (the interface conduits of the first draft were dropped: parallel links would defeat the cut) | D-SEP-001, D-SEP-006, D-SEP-010, D-SEP-014, D-SEP-015 |
| computer | `computer_core_p1`, `_p2`, `_e1` (existing); `computer_bridge_main`, `computer_bridge_battle` (junction) | D-COMP-001..003, D-COMP-006, D-COMP-007, D-COMP-011, D-COMP-014 |
| weapons | `phaser_array` (existing); `phaser_arr_01`..`_12` (junction); `torpedo_launcher_fwd` (Deck 25), `_aft` (Deck 35), `_saucer` (consumer) | D-PHAS-001..003, D-PHAS-013, D-TORP-002, D-TORP-003, D-TORP-010, D-TORP-013 |
| environment | `life_support` (existing); `env_primary_a`, `env_primary_b`, `env_reserve`, `gravity_saucer_1`, `_2`, `gravity_battle_1`, `_2` (junction); `shelters`, `contingency_modules` (junction) | D-ENVS-001, D-ENVS-004, D-ENVS-007, D-ENVS-009, D-ENVS-010, D-ENVS-012 |
| fire | `fire_zone_saucer`, `fire_zone_engineering`, `fire_zone_nacelles` (junction) | D-FIRE-001..003, D-FIRE-005 |
| generation | `antimatter_generator`, `deuterium_tank_main`, `deuterium_aux_saucer`, `antimatter_pod_*` (existing) | D-FUEL-013..016, D-FUEL-021 |

## 2. Snapshot keys (all under `snap.ship`; new sections beside the existing `warp`, `fuel`, ...; `detail[id]` for per-id extras)

| path | type, unit, range | notes |
|---|---|---|
| `modes.mode` | String | existing; now also `external_support`, `separated_flight`; set_alert and the SIF ladder change only the alert while the ship is separated or docked |
| `modes.load_pct_cruise` | float % 0..200 | new, delivered power over the Cruise reference of 1,830 MW (D-MODE-014); `modes.docked` bool new; `modes.reduced_advised` bool true below 26 % |
| `modes.restricted` | Array[String] | new, Reduced Power restricted systems (D-MODE-025..027); `modes.env_limit` 0.5..1 |
| `propulsion.warp, impulse, nav_deflector_mw, nacelle_power` | float | existing; `nav_deflector_mw` follows the curve `propulsion.nav_curve` of the ship file |
| `propulsion.impulse_main_state` | `active`/`hot_standby`/`off` | new, D4: `hot_standby` while the core carries warp, `active` again on core loss or ejection (event `impulse_takeover`) |
| `propulsion.coupling_loss_pct` | float % 0..32 | new; `shields.compensation` bool (D3, on by default) and `shields.compensation_ok` bool new; loss only if not ok |
| `warp.*` | existing keys incl. `eject_ready`, `breach`, `forcefield_on` | new `warp.step` int 0..3 (cold start step, D-WARP-032; 3 once the core is up), `warp.auto_eject` bool (D1, latched) |
| `fuel.*` | existing (`antimatter_m3`, `deuterium_main_m3`, `containment`, `pods_ejected`, `generator_on`) | new `fuel.bussard_on` bool, `fuel.bussard_rate_m3h` float, `fuel.bussard_tank_m3` float, `fuel.generator_rate_m3h` float 0..0.08 (D-FUEL-013), `fuel.burn_m3h` float (D-FUEL-021) |
| `nacelles.port`, `.stbd` | `{attached bool, coils_ok int 0..18, inj_hz float 0..50, inj_open_ns float 0..50, inj_alarm bool, injectors_closed bool, plasma_flow 0..1, coil_heat 0..1, wear 0..1}` | new; Hz and ns follow the warp band (30-40/25-30 at warp 1-4, 40-50/30-40 at 5-7, 50/40-50 flattening at 8-9.9; D-NAC-002..008), inside the band by factor (estimate, D-NAC-017); `inj_alarm` when the open time passes 53 ns (D-NAC-007); `injectors_closed` true when the injectors are shut (nacelle_injector_set) |
| `nacelles.shape` | `intact`/`altered`/`torn` | new; `torn` = D2 loss; `nacelles.retune` `none`/`retuning`/`done`: after separation the controller retunes for 10 s and the warp factor cannot be changed meanwhile (D-NAC-014) |
| `deflector` | `{gens_on int 0..3, output_pct 0..100, mw float, steer_deg -7.2..7.2, saucer_units_on int 0..4, sensor_mode narrow/wide, blind bool}` | new; `output_pct` = draw over the rating of running generators (D-NAVD-006, -008, -011) |
| `deflector.sensors.<id>` | `{usable bool, quality 0..1}` for `subspace`, `gravimetric`, `longrange` | new; `subspace` and `gravimetric` unusable above 55 % (wide) or 70 % (narrow, estimate); `longrange` is never blind (the array sees through the field mesh) (D-NAVD-010, D-NAVD-015) |
| `tractor` | `{emitters:{fore,aft,dorsal:{on bool, mw float}}, held bool, range_km float, mass_t float, capacity_t float, draw_mw float}` | new; capacity falls with range from 7.5e6 t under 1 km to about 1 t at 20,000 km (D-TRAC-007, interpolation D-TRAC-009) |
| `rcs` | `{quads_on int 0..6, thrust_n float, fuel_m3 float, active bool}` | new; sublight only (D-RCS-008) |
| `separation` | `{state docked/preparing/separated/rejoining, latches int 0..18, failed_pairs int 0..9, umbilicals_safe bool, battle_crewed bool, warp_decay_s float 0..120, started_at_warp bool, sides:{saucer,battle:{supply_mw, load_mw, ratio 0..1, sif 0..1, idf 0..1, shield 0..1}}}` | new; D-SEP-001, -004, -008, -011, -012, -015, -016; `ratio` counts the essential loads (saucer: life support, cores p1 and p2, its SIF, IDF and shield grids; battle: its three grids, core e1, core aux, containment); `sif`, `idf`, `shield` are the delivered share of that hull's grid |
| `computer` | `{cores:{p1,p2,e1:{state ok/failed/offline, load_pct 0..100, serving primary/battle/backup}}, failover_s float (only when both primary cores are gone: one failing is covered with no interruption, D-COMP-006), secondary_shed bool, bridge_main_ok bool, bridge_battle_ok bool}` | new; D-COMP-006, -007, -011, -014 |
| `computer.diag` | `{running:{level 1..5, target String, left_s}, last:{level, target, found Array[id], at_tick, finished bool}, queue_ids Array[id]}` | new; `{}` when idle; D-DIAG-001..009 |
| `weapons.phasers` | `{standby cold/partial/full, arrays_on int 0..12, mw float, charge 0..1}` | new; D-PHAS-009, D-MODE-017 (at least 5 of 12 arrays ready at cold standby, 0 in Reduced Power), D-MODE-019, D-MODE-020 |
| `weapons.torpedoes.<fwd,aft,saucer>` | `{usable bool, loaded int 0..10, primed bool, armed bool, reload_s float}`; `weapons.torpedoes.stock int 0..275` | new; D-TORP-002..005, -008, -010, -013 |
| `weapons.autodestruct` | `{state idle/started/confirmed/counting/aborted/done, kind primary/secondary, left_s}` | new; D-DEST-001..003, D-DEST-005, D-DEST-007 |
| `environment` | `{class "M", kpa 0..120, temp_c, o2_pct, quality 0..1, support_pct 0..100, active_system a/b, cycle_h_left, reserve_on bool, reserve_h_left, gravity_g {saucer,battle}, gravity_sync bool, gravity_h_left, evacuating bool (true from `shelter_order true` until the evacuation completes or `shelter_order false`), evacuated bool, shelter_h_left}` | new; D-ENVS-002..012 (26 C, 101 kPa, 24 h reserve, 240 min gravity) |
| `environment.fire.<zone>` | `{level 0..1, contained bool, isolated bool, vented bool}` for `saucer`, `engineering`, `nacelles` | new; D-FIRE-001..003, D-FIRE-005 |
| `sif_idf.sif_standby_mw`, `.idf_standby_mw` | float MW | new, D5: 20 % of rated per backup generator at hot standby in Yellow and Red (D-SIF-027, D-IDF-022 estimate rows) |
| `log` | Array of `{tick, kind, id, text}` (last 200) | new; orders, events and `rejected` commands for `engineering_log`; the per-tick `events` stay (a rejected command also adds a `rejected` ship event) |
| `scenario` | existing `{id, title, status, reason, tick, time_left}` plus `facts` Dictionary (section 5) and `objectives` Array of `{id, text, done bool}` | `{}` when none; `time_left` is in ticks (10 per second) |
| `destroyed`, `destroyed_reason` | existing | new reasons: `nacelle_loss_at_warp`, `core_breach`, `autodestruct`, `saucer_breakup` |

## 3. Commands (`{type=..., ...}`; accepted results `{accepted=true}`; a rejected result carries `reason` and adds a `rejected` event)

Every command checks its payload (shared helpers `chk_bool`, `chk_str`, `chk_num`, `chk_int` in `ShipSystem`): a missing or wrongly typed `value`, `target`, `level`, `zone`, `by` or number is rejected, never coerced (`env_reserve_set {value:"off"}`, a bare `shelter_order {}`).

| command | effect | rejected when |
|---|---|---|
| `nacelle_eject {target: port\|stbd}` | fires the 10 latches, nacelle leaves at 30 m/s (D-NAC-009, -010, -015). Docked at warp: `shape` becomes `torn`, ship destroyed (D2, D-NAC-014). The same after separation while any hull holds warp (the manual gives no way out, D-NAC-014); at sublight the ship survives with `shape` `altered` | target unknown, already ejected, ejection power below `eject_ready` |
| `nacelle_injector_set {target, value bool}` | closes or opens a nacelle's injectors (maintenance, D-NAC-016) | warp above 0 |
| `pods_eject {}` | sequential ejection of the pod assembly (D-SAFE-010) | `eject_ready` false (D1: nothing fires), pods already ejected |
| `reactor_eject {target: warp_core}` (existing) | manual core ejection; D1 adds the automatic one when `forcefield` fails and `eject_ready` | existing rules |
| `bussard_set {value bool}` | collectors on or off (D-BUSS-004, -005); they switch off by themselves when the tank is full or the deflector stops | no running deflector generator, a collector lost, `bussard_tank` full |
| `deflector_set {gens: 0..3}` | number of running generators (D-NAVD-011 sets the minimum: 2 above warp 8, 3 above 9.2); the output share follows the speed curve (27 MW at impulse, 80 percent at Warp 8) | below the minimum at the current warp |
| `sensor_mode_set {value narrow\|wide}` | picks the blind threshold (D-NAVD-010) | unknown value |
| `rcs_set {value bool}` | RCS on or off (D-RCS-008) | warp above 0 |
| `tractor_engage {emitter, range_km, mass_t}` | holds a target (D-TRAC-007) | emitter unpowered, `sif_grid` degraded (D-TRAC-008), warp above 0, mass above `capacity_t` |
| `tractor_release {emitter}` | releases | none held |
| `sep_crew_battle_bridge {value bool}` | assigns crew to the Battle Bridge (D-SEP-008) | separated already |
| `sep_start {}` | runs the sequence (D-SEP-010): 10 ticks at warp (the latches retract at once), 120 ticks at sublight (the saucer reactors reach hot standby); the saucer then decays its warp field for 120 s (D-SEP-011, -012); sets mode `separated_flight`. A saucer whose reactors are not at hot standby (Red Alert, D-MODE-008) breaks up when it separates at warp | not crewed, `umbilicals_safe` false (D-SEP-009), already separated |
| `sep_abort {}` | cancels while `preparing`; not at warp (D-SEP-011) | not preparing, warp above 0 |
| `sep_rejoin {manual bool}` | re-docks at sublight, latches seat 9 pairs; automatic seating fails a pair with a small chance, manual seats every working pair, slower (D-SEP-004, -005) | not separated, warp above 0 or `warp_decay_s` above 0, speed above docking limit |
| `computer_core_set {target: p1\|p2\|e1, value bool}` | core offline or online; failover delay `failover_s` only when both primary cores are gone (D-COMP-006, -014) | unknown target |
| `diag_run {level: 1..5, target}` | runs a check (D-DIAG-001..005); level 1 takes a consumer target out of service while running (D-DIAG-001); found faults enter the repair queue; faster levels find fewer (D-DIAG-008, -009) | busy, target unknown |
| `diag_cancel {}` | stops the run | none running |
| `phaser_standby_set {value cold\|partial\|full}` | array power (D-MODE-017..020) | reduced_power (D-MODE-027) |
| `torpedo_load {launcher, count: 1..10}` / `torpedo_prime {launcher}` / `torpedo_fire {launcher}` | load, prime 1.5 kg (D-TORP-005), fire after 1.02 s arming (D-TORP-008) | stock empty, over 10, unprimed, launcher unpowered, `saucer` launcher while docked (D-TORP-010) |
| `autodestruct_start {by: captain\|xo\|ops, seconds: 10..3600}` / `autodestruct_confirm {by}` / `autodestruct_abort {by}` | start, second authority confirms (different person), abort before T-0 (D-DEST-001..003). `done` destroys the ship (reason `autodestruct`) | same person twice, wrong authority, abort after T-0 |
| `env_system_set {value a\|b}` / `env_reserve_set {value bool}` / `env_limit_set {value 0.5..1}` | switch primary, reserve (D-ENVS-003, -004), supply limit (D-MODE-025) | target system failed |
| `shelter_order {value bool}` | evacuation to shelters (D-ENVS-006, -010) | none |
| `fire_contain {zone}` / `fire_isolate {zone, value bool}` / `fire_vent {zone}` | forcefield, doors, vacuum (D-FIRE-001..003) | vent: `evacuated` false and no `co_order=true` |
| `shield_compensation_set {value bool}` | D3 toggle | none |
| `dock_set {value bool}` | hard dock with umbilical support; `set_mode external_support` needs it (D-MODE-023) | speed or warp above 0 |
| `set_warp {value}` (existing) | also rejected while `nacelles.retune` is `retuning` | |

The generic commands are unchanged. `set_mode` also accepts `external_support` and `separated_flight`. `set_warp` with a non-integral value is rejected in `reduced_power` (D-MODE-026). New numeric `set_*` reject the same bad values as the sim does.

## 4. Panel map (ids are keys of the ship file `panels` object; the station menu adds them after the ADR 0002 panels)

| panel | reads (snapshot paths and ids) | may send |
|---|---|---|
| `nacelles` | `nacelles`, `nacelle_coil_*`, `nacelle_latches_*`, `warp_nacelle_*`, `fuel` (Bussard, generator, pods), `antimatter_pod_*`, `antimatter_generator`, `bussard_*`, `warp.eject_ready`, `warp.auto_eject`, `separation.state` | `nacelle_eject`, `nacelle_injector_set`, `pods_eject`, `reactor_eject`, `antimatter_generator_set`, `bussard_set`, `shield_compensation_set` |
| `deflector` | `deflector`, `nav_deflector`, `navdef_*`, `sensor_*`, `tractor`, `tractor_*`, `rcs`, `rcs_quad_*`, `propulsion.warp` | `deflector_set`, `sensor_mode_set`, `tractor_engage`, `tractor_release`, `rcs_set`, `set_allocation` |
| `weapons` | `weapons`, `phaser_arr_*`, `torpedo_launcher_*`, `phaser_array`, `eps_sub_weapons`, `separation.state`, `modes.mode` | `phaser_standby_set`, `torpedo_load`, `torpedo_prime`, `torpedo_fire`, `autodestruct_start`, `autodestruct_confirm`, `autodestruct_abort` |
| `environment` | `environment`, `life_support`, `env_*`, `gravity_*`, `shelters`, `contingency_modules`, `fire_zone_*` | `env_system_set`, `env_reserve_set`, `env_limit_set`, `shelter_order`, `fire_contain`, `fire_isolate`, `fire_vent` |
| `computer` | `computer`, `computer.diag`, `computer_core_*`, `computer_bridge_*`, `sif_grid*`, `idf_grid*`, `shield_grid*` (diagnostics targets), `damage_control.queue`, `separation.sides` | `computer_core_set`, `diag_run`, `diag_cancel`, `sep_crew_battle_bridge`, `sep_start`, `sep_abort`, `sep_rejoin`, `assign_team` |
| `engineering_log` | `log`, `ship.events`, `scenario`, `modes`, `alert`, `destroyed_reason` | `set_alert`, `set_mode`, `dock_set` |

## 5. Scenarios (`ship.scenario.facts` keys; win and lose; one command sequence each; `reason` text names the cause)

All thresholds and timers are `estimate` under `systems.<id>` in the ship file; same seed, same run. Fixed duration `time_left` s.

| id | facts | win | lose | win sequence / lose sequence |
|---|---|---|---|---|
| `pod_containment_loss` | `containment`, `pods_ejected`, `eject_ready`, `antimatter_m3` | pods ejected with the ship intact (by hand, or by the automatic ejection of D1 when the ejection system is powered), or `containment` back above 0.8 for 10 s | the containment reaches zero with `eject_ready` false (nothing fires, D1): `antimatter_breach`; or the time runs out | win: `pods_eject`, or `restore_conduit ld_antimatter_containment`. lose: `cut_conduit ld_warp_core_aux`, wait (the scenario starts with `ld_antimatter_containment` cut) |
| `sif_idf_cascade` | `sif_lost`, `idf_lost`, `ladder`, `backup_units_left`, `accel_ratio` | the time ends (1,700 ticks) with `ladder` below 3 and the ship intact | `ladder` 3 (all 5 SIF generators lost) or `destroyed` | win: `assign_team` to each failed `sif_gen_*` as it fails (repair takes about 370 ticks), or `diag_run {level 1, target sif_grid}` at the start (finds the faults still to come). lose: no command (latent faults break the 5 generators at ticks 200, 500, 800, 1100, 1400) |
| `saucer_separation_warp` | `nacelle_heat`, `shape`, `warp_decay_s`, `saucer_ratio`, `battle_crewed`, `started_at_warp` | the separation was started at warp, the saucer is back at sublight (`warp_decay_s` 0) and SIF, IDF and shield power is delivered at 0.8 or more on both ships (`separation.sides.*.sif/idf/shield`), not a shield setting | the ship is destroyed (`nacelle_loss_at_warp` also after separation, `saucer_breakup` below ratio 0.5, D-SEP-016) or the time runs out (3,000 ticks); a separation started after dropping out of warp does not win | win: `sep_crew_battle_bridge true`, `sep_start` (the scenario starts at warp 6 with the saucer reactors at hot standby), wait about 1,400 ticks. lose: `nacelle_eject port`, or damage the saucer sources |
| `cold_start_aux` | `step`, `chamber_k`, `aux_ok`, `loads_mw` | `warp.stage` online and warp at least 1 before time ends; the ship starts dark with the core and impulse reactors cold, only `aux_fusion_*` running on 3 m3 of auxiliary deuterium | the auxiliary deuterium is gone before the core is online, or the time runs out | win: `reactor_start warp_core`, `core_inject`, `core_pressurize` (each when the stage is ready), `reactor_online warp_core`, `core_set_mode warp`, `set_warp 1`. lose: no command, or `cut_conduit ld_warp_core_aux` after `reactor_start`. The aux fusion generators are plain producers (no reactor state): they run from the start and are not started with `reactor_start` |
| `bussard_refuel` | `deuterium_main_m3`, `bussard_tank_m3`, `deflector_ok`, `bussard_on` | main tank at or above 300 m3 before time ends (starts at 120 m3, burn scaled up by the scenario) | tank empty (`impulse` and core starve) or time ends | win: `set_warp 4`, `bussard_set true` (the deflector runs by default). lose: `deflector_set 0` (`bussard_set true` is then rejected), wait |
| `reduced_power_survival` | `load_pct_cruise`, `supply_ratio`, `env_pct`, `core_on` | `mode` `reduced_power`, `supply_ratio` at or above 0.98, `env_pct` at or above 45 for 30 s | `supply_ratio` under 0.7 for 30 s, or the time runs out | win: `set_mode reduced_power`, `phaser_standby_set cold`, `env_limit_set 0.5`. lose: stay in `cruise` with all loads |

## 6. Tests (all written and passing; headless GdUnit4)

`tests/systems`: `test_nacelles`, `test_fuel_pods_bussard`, `test_modes_phase6` (cold start steps, D1, D3, D4, D5, alerts and cold cores, external support, reduced power, separated flight), `test_deflector_tractor_rcs` (curve, sensors at Warp 1, 5, 8, RCS refill), `test_separation` (split grids, alerts during the decay, fatal nacelle loss, retune lock), `test_computer_diag`, `test_weapons`, `test_environment_fire` (also the log), `test_command_validation` (wrong types and missing fields for every command, debug-only hooks), `test_phase6_ship_file` (ids, hulls, panels, citations, tunings, simplifications).
`tests/scenarios`: one file per new scenario with its win, its lose and the same-seed replay; `test_scenario_timeouts` for the timers.

## 7. Implementation notes

- Hooks that are not player commands (send_debug only, rejected through `send()`): `fire_ignite {zone, level}`, `latent_fault {target, amount, at}`, `nacelle_fault {target, rate}`, plus the existing `damage`, `repair`, `add_heat`.
- The aux fusion generators are plain producers without a reactor state: `reactor_start aux_fusion_1` is rejected, they run from the `output` setpoint (`set_output`). Scenarios that need them set it in `prepare`.
- Containment power is cut with `cut_conduit ld_antimatter_containment` (a consumer with allocation 0 counts as satisfied).
- D4 rule: the main impulse engine goes to `hot_standby` while warp is above 0, the core is online in warp mode and its setpoint times the capacity factors covers every consumer demand (5 percent headroom to enter); at the default Warp 6 preset the core does not (measured cap factor 0.88), so it stays `active` until the core setpoint is raised (for example `set_output warp_core 5000`).
- D1 trigger: core in `containment_failing`, field at or below 20 percent (D-SAFE-013), annular forcefield not holding, ejection system powered.
- Alerts bring a core with a finished start-up (state standby) online at 20 or 75 percent (D-MODE-001, D-MODE-005, D-WARP-033); a cold core is started by the alert itself since Phase 7 (ADR 0004 section 4; the simplification `cold_core_at_alert` is gone).
- Nacelles below half power still drop the ship out of warp (field collapse); only a lost nacelle is fatal.
- The saucer reactors are bigger than in the first draft (800 MW each) so that the saucer carries its SIF, IDF and shields alone (D-MODE-010).

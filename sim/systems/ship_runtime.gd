class_name ShipRuntime
extends RefCounted
## The only object the host talks to (ADR 0002). Owns the generic Sim, the NCC-1701-D ship systems and the
## active scenario. Deterministic: one seed, one command log, one run.
##
## API: create(ship_path, seed), create_from_data(raw_ship_dict, seed), step(), snapshot(), send(cmd),
## start_scenario(id), scenario_ids(), panel_components(panel_id).
##
## snapshot() = the core snapshot (Sim.snapshot) plus `ship`:
##   alert (green|yellow|red), mode (cruise|yellow_alert|red_alert|reduced_power), destroyed, events (this tick),
##   scenario {id, title, status, reason, tick, time_left} ({} when none),
##   warp, fuel, coolant, shields, sif_idf, propulsion, modes, damage_control (one section per system),
##   detail {id: extra fields} (levels of tanks and pods, generator availability, team tasks, ...).
## The generic sim stores of tanks, pods and coolant keep their ship-file values; the live levels are in
## `ship.detail[id].level` (junction-like components carry no charge).
##
## send(cmd) rejects raw repair, damage and add_heat ("not a player command"); send_debug(cmd) accepts them (tests,
## scenario set-up). start_scenario resets the ship in place. send(cmd) returns {accepted: bool, reason?: String, queued?: bool} at once. Commands the runtime cannot judge
## alone (value ranges the sim checks) are queued; a sim rejection arrives as a `rejected` event next tick.
## Generic sim commands (sim/core/sim.gd): set_allocation, set_priority, set_output (setpoint, see below),
##   cut_conduit, restore_conduit, reactor_start, reactor_online, reactor_shutdown,
##   reactor_eject. set_demand is rejected for demands the systems manage. set_alert {value green|yellow|red} and
##   set_mode {value cruise|yellow_alert|red_alert|reduced_power} go through the alert system.
## set_output sets the SETPOINT of a producer; the ship applies setpoint x system scale factors (injector
## redundancy, fuel, drain) to the sim.
## Ship commands, by system (details in each system file header):
##   warp core: core_inject, core_pressurize, core_set_ratio {value}, core_auto_ratio {value bool}, core_align,
##     core_set_mode {value power|warp}, injector_set {target, value bool}, containment_field {value bool};
##     reactor_start on warp_core starts the start-up sequence.
##   propulsion: set_warp {value 0..9.6}, set_impulse {value 0..1}
##   fuel: antimatter_generator_set {value bool}
##   coolant: coolant_isolate {target, value bool}, coolant_refill {target, value bool}
##   shields: shield_set {frequency, modulation}, shield_set_weights {fore, aft, port, stbd}, shield_set_level {value}
##   damage control: assign_team {team, target}, recall_team {team}
##   Phase 6 (ADR 0003): nacelle_eject {target}, nacelle_injector_set {target, value}; pods_eject, bussard_set {value};
##     deflector_set {gens}, sensor_mode_set {value}, rcs_set {value}, tractor_engage {emitter, range_km, mass_t},
##     tractor_release {emitter}; sep_crew_battle_bridge {value}, sep_start, sep_abort, sep_rejoin {manual};
##     computer_core_set {target, value}, diag_run {level, target}, diag_cancel; phaser_standby_set {value},
##     torpedo_load {launcher, count}, torpedo_prime {launcher}, torpedo_fire {launcher}, autodestruct_start {by, seconds},
##     autodestruct_confirm {by}, autodestruct_abort {by}; env_system_set {value}, env_reserve_set {value},
##     env_limit_set {value}, shelter_order {value}, fire_contain {zone}, fire_isolate {zone, value}, fire_vent {zone,
##     co_order}; shield_compensation_set {value}; dock_set {value}. set_mode also takes external_support and
##     separated_flight. Raw hooks for tests and scenarios (send_debug only): fire_ignite {zone, level},
##     latent_fault {target, amount, at}, nacelle_fault {target, rate}. Phase 7 (ADR 0004): save(), from_save(d,
##     ship_raw), start_free_play(seed), officer_available {officer, value}.
## Phase 9 (K1): ship.reactors = per-engine state of the impulse groups, spare modules and auxiliary generators (ReactorBankSystem);
##   a group's output scales with its engines whose integrity is above 0 (ids impulse_main_eng_N, impulse_saucer_G_eng_N, spare_chamber_N).
## snapshot().ship also has nacelles, deflector, tractor, rcs, separation, computer, weapons, environment and `log`.

const DEFAULT_SHIP := "res://ships/1701d.json"
const SAVE_VERSION := 2   # 2: `ship_sig` (see ship_sig) replaces `data_hash`; version-1 saves go through SaveMigration
const LEGACY_SAVE_VERSION := 1
const ALERTS := ["green", "yellow", "red"]
const MODES := ["cruise", "yellow_alert", "red_alert", "reduced_power", "external_support", "separated_flight"]
const GENERIC := [
	"set_allocation", "set_demand", "set_priority", "set_output", "damage", "repair", "cut_conduit",
	"restore_conduit", "add_heat", "reactor_start", "reactor_online", "reactor_shutdown", "reactor_eject",
]

var sim: Sim
var raw: Dictionary = {}
var data: Dictionary = {}
var valid: bool = false
var errors: Array = []
var rng := RandomNumberGenerator.new()
var seed_value: int = 0
var tick: int = 0
var scenario: ScenarioBase = null
var destroyed: bool = false
var destroyed_reason: String = ""
var setpoints: Dictionary = {}  # producer id -> MW requested by the player or the alert profile
var ship_events: Array = []
var missing_tunes: Array = []

var modes: ModeSystem
var warp: WarpCoreSystem
var fuel: FuelSystem
var coolant: CoolantSystem
var sif_idf: SifIdfSystem
var shields: ShieldSystem
var propulsion: PropulsionSystem
var dc: DamageControlSystem
var nacelles: NacelleSystem
var reactor_bank: ReactorBankSystem
var deflector: DeflectorSystem
var separation: SeparationSystem
var computer: ComputerSystem
var weapons: WeaponsSystem
var comms: CommsSystem
var environment: EnvironmentSystem
var free_play: FreePlaySystem
var systems: Array = []
var log_entries: Array = []

var _snap: Dictionary = {}
var _defs: Dictionary = {}
var _scales: Dictionary = {}
var _sent_out: Dictionary = {}
var _sent_demand: Dictionary = {}
var _sent_priority: Dictionary = {}
var managed_demands: Dictionary = {}


static func create(ship_path: String, seed_value_in: int) -> ShipRuntime:
	return create_from_data(ShipData.read_file(ship_path), seed_value_in)


## Builds a runtime from a raw (wrapper) ship dictionary; tests use it to adjust the ship before a run.
static func create_from_data(raw_data: Dictionary, seed_value_in: int) -> ShipRuntime:
	var r := ShipRuntime.new()
	r.seed_value = seed_value_in
	r.raw = raw_data
	r.data = ShipData.flatten(raw_data)
	var probe := Sim.new(r.data, seed_value_in)
	r.valid = probe.valid and r.data.has("systems")
	r.errors = probe.errors.duplicate()
	r.sim = probe
	if r.valid:
		r._build_state()
	return r


## (Re)builds the whole ship state from the ship data: sim, systems, setpoints, rng. Same object, same seed.
func _build_state() -> void:
	dispose()
	rng = RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x1701D
	sim = Sim.new(data, seed_value)
	tick = 0
	destroyed = false
	destroyed_reason = ""
	ship_events = []
	setpoints = {}
	_defs = {}
	_scales = {}
	_sent_out = {}
	_sent_demand = {}
	_sent_priority = {}
	managed_demands = {}
	scenario = null
	for section: String in ShipLoader.SECTIONS:
		for def: Dictionary in data.get(section, []):
			_defs[def["id"]] = def
			if section == "producers":
				setpoints[def["id"]] = float(def.get("output", def["max_output"]))
	_snap = sim.snapshot()
	modes = ModeSystem.new()
	warp = WarpCoreSystem.new()
	fuel = FuelSystem.new()
	coolant = CoolantSystem.new()
	sif_idf = SifIdfSystem.new()
	shields = ShieldSystem.new()
	propulsion = PropulsionSystem.new()
	dc = DamageControlSystem.new()
	nacelles = NacelleSystem.new()
	reactor_bank = ReactorBankSystem.new()
	deflector = DeflectorSystem.new()
	separation = SeparationSystem.new()
	computer = ComputerSystem.new()
	weapons = WeaponsSystem.new()
	comms = CommsSystem.new()
	environment = EnvironmentSystem.new()
	free_play = FreePlaySystem.new()
	log_entries = []
	systems = [modes, computer, warp, fuel, coolant, sif_idf, shields, nacelles, reactor_bank, deflector, separation, propulsion, weapons, comms, environment, dc, free_play]
	for s: ShipSystem in systems:
		s.setup(self)


## Breaks the reference cycles between the runtime and its systems; call when a run is finished.
func dispose() -> void:
	for s: ShipSystem in systems:
		if s != null:
			s.rt = null
	systems = []
	scenario = null


# ---- helpers for the systems --------------------------------------------------------------------------------

func tune(group: String, key: String) -> Variant:
	var g: Variant = data["systems"].get(group, {})
	if typeof(g) != TYPE_DICTIONARY or not g.has(key):
		missing_tunes.append("%s.%s" % [group, key])
		return 0.0
	return g[key]


func def(id: String) -> Dictionary:
	return _defs.get(id, {})


func comp(id: String) -> Dictionary:
	return _snap["components"].get(id, {})


## Delivered fraction of a consumer's wanted power (1 when it wants nothing).
func pf(id: String) -> float:
	var c := comp(id)
	if c.is_empty():
		return 0.0
	var want: float = c["demand"] * c["allocation"]
	if want <= 1e-9:
		return 1.0
	return clampf(c["power"] / want, 0.0, 1.0)


## Share of the full demand of `id` that its grid delivers. Unlike `pf`, a low allocation counts as a shortfall (the part
## still needs what it needs); 1 only when it needs nothing.
func delivered(id: String) -> float:
	var c := comp(id)
	if c.is_empty():
		return 0.0
	var d: float = c["demand"]
	if d <= 1e-9:
		return 1.0
	return clampf(c["power"] / d, 0.0, 1.0)


func components() -> Dictionary:
	return _snap["components"]


func alive(id: String) -> bool:
	return comp(id).get("integrity", 0.0) > 0.0


func panel_components(panel_id: String) -> Array:
	return data.get("panels", {}).get(panel_id, {}).get("components", [])


func cmd(c: Dictionary) -> void:
	sim.submit(c)


func event(kind: String, extra: Dictionary = {}) -> void:
	var e := {"type": kind, "tick": sim.tick}
	e.merge(extra, true)
	ship_events.append(e)
	_log(kind, str(e.get("id", e.get("target", e.get("zone", "")))), str(e.get("reason", e.get("text", ""))))


func _log(kind: String, id: String, text: String) -> void:
	log_entries.append({"tick": sim.tick, "kind": kind, "id": id, "text": text})
	while log_entries.size() > 200:
		log_entries.pop_front()


func set_demand(id: String, mw: float) -> void:
	managed_demands[id] = true
	var prev: float = _sent_demand.get(id, comp(id).get("demand", -1.0))
	if absf(prev - mw) > 1e-6:
		cmd({"type": "set_demand", "target": id, "value": mw})
		_sent_demand[id] = mw


## Demand of a consumer as set during this tick (before the sim step applies it).
func demand_now(id: String) -> float:
	return float(_sent_demand.get(id, comp(id).get("demand", 0.0)))


func set_priority(id: String, p: int) -> void:
	if _sent_priority.get(id, comp(id).get("priority", -1)) != p:
		cmd({"type": "set_priority", "target": id, "value": p})
		_sent_priority[id] = p


func set_scale(id: String, source: String, value: float) -> void:
	if not _scales.has(id):
		_scales[id] = {}
	_scales[id][source] = value


func scale_of(id: String) -> float:
	var f := 1.0
	for v: float in _scales.get(id, {}).values():
		f *= v
	return f


func destroy_ship(reason: String) -> void:
	if not destroyed:
		destroyed = true
		destroyed_reason = reason
		event("ship_destroyed", {"reason": reason})


# ---- step, snapshot, commands -----------------------------------------------------------------------------

func step() -> void:
	ship_events = []
	for s: ShipSystem in systems:
		s.update(_snap)
	_flush_outputs()
	sim.step()
	tick = sim.tick
	_snap = sim.snapshot()
	for s: ShipSystem in systems:
		s.post(_snap)
	if scenario != null and scenario.status == ScenarioBase.RUNNING:
		scenario.tick += 1
		if destroyed:   # the ship is gone: no victory condition is evaluated (a final status is never changed)
			scenario.lose("ship destroyed: " + destroyed_reason)
		else:
			scenario.update(self)


func _flush_outputs() -> void:
	for id: String in setpoints:
		var eff := minf(setpoints[id] * scale_of(id), float(_defs[id]["max_output"]))
		if absf(eff - _sent_out.get(id, -1.0)) > 0.01:
			cmd({"type": "set_output", "target": id, "value": eff})
			_sent_out[id] = eff


func snapshot() -> Dictionary:
	if not valid:
		var bad := sim.snapshot()
		bad["ship"] = {"valid": false, "errors": errors.duplicate(), "scenario": {}}
		return bad
	var s := _snap.duplicate(true)
	var detail := {}
	var ship := {
		"alert": modes.alert if modes != null else "green",
		"mode": modes.mode if modes != null else "cruise",
		"destroyed": destroyed, "destroyed_reason": destroyed_reason,
		"events": ship_events.duplicate(true),
		"scenario": {},
	}
	for sys_name: String in ["warp", "fuel", "coolant", "sif_idf", "shields", "propulsion", "modes", "dc"]:
		var sys: ShipSystem = get(sys_name)
		var key := "damage_control" if sys_name == "dc" else sys_name
		ship[key] = sys.section()
		detail.merge(sys.id_detail(), true)
	for s2: ShipSystem in systems:
		ship.merge(s2.sections(), true)
	ship["detail"] = detail
	ship["log"] = log_entries.duplicate(true)
	if scenario != null:
		ship["scenario"] = {
			"id": scenario.id, "title": scenario.title, "status": scenario.status, "reason": scenario.reason,
			"tick": scenario.tick, "time_left": scenario.time_left(),
			"facts": scenario.facts(), "objectives": scenario.objectives(),
		}
	s["ship"] = ship
	return s


func scenario_ids() -> Array:
	return ScenarioRegistry.ids()


## Rebuilds the ship state from the ship data, applying the scenario's prepare() to a copy first (never to the file).
func _build_for(sc: ScenarioBase) -> void:
	var base := data
	data = base.duplicate(true)
	if sc != null:
		sc.prepare(data)
	_build_state()
	data = base


## Resets the ship in place (same object and seed, state rebuilt from the ship file) and starts the scenario.
## Returns false, touching nothing, for an unknown id or an invalid runtime.
func start_scenario(id: String) -> bool:
	if not valid:
		return false
	var sc := ScenarioRegistry.create(id)
	if sc == null:
		return false
	_build_for(sc)
	scenario = sc
	sc.setup(self)
	return true


## Resets the ship like start_scenario and starts free play (ADR 0004 section 2, ADR 0009 for the sandbox options).
## seed_value < 0 keeps the current seed. `config` is the starting configuration (FreePlaySystem.CONFIGS: "cruise" is the
## ordinary start, "cold_aux" the dark ship of the cold-start scenario without its objectives, "warp_ready" the cruise ship
## with the core in warp mode), `fault_mode` one of FreePlaySystem.MODES. Returns false, touching nothing, for an invalid
## runtime or an unknown option.
func start_free_play(seed_in: int = -1, config: String = "cruise", fault_mode: String = "seeded") -> bool:
	if not valid or not FreePlaySystem.CONFIGS.has(config) or not FreePlaySystem.MODES.has(fault_mode):
		return false
	if seed_in >= 0:
		seed_value = seed_in
	_build_for(ScenarioColdStartAux.new() if config == "cold_aux" else null)   # the scenario object only lends its prepare()
	if config == "cold_aux":
		fuel.set_level(FuelSystem.AUX_TANK, float(tune("cold_start_aux", "aux_m3")))
	elif config == "warp_ready":
		_dispatch({"type": "core_set_mode", "value": "warp"})
	free_play.start(seed_value)
	free_play.fault_mode = fault_mode
	free_play.start_config = config
	return true


# ---- save and load (ADR 0004 section 1) --------------------------------------------------------------------

static func _sys_key(s: ShipSystem) -> String:
	return str(s.get_script().get_global_name())


## Complete state as a JSON-safe Dictionary; floats are bit-exact (one base64 variant blob, like Sim.save).
func save() -> Dictionary:
	var sys := {}
	for s: ShipSystem in systems:
		sys[_sys_key(s)] = s.save_state()
	var sc: Variant = null
	if scenario != null:
		sc = {"id": scenario.id, "vars": ShipSystem.vars_save(scenario)}
	var state := {
		"systems": sys, "setpoints": setpoints, "sent_out": _sent_out, "sent_demand": _sent_demand,
		"sent_priority": _sent_priority, "scales": _scales, "managed_demands": managed_demands,
		"destroyed": destroyed, "destroyed_reason": destroyed_reason, "ship_events": ship_events,
		"log_entries": log_entries, "missing_tunes": missing_tunes, "scenario": sc,
	}
	return {
		"version": SAVE_VERSION, "kind": "ship_runtime", "ship_id": str(raw.get("registry", "")),
		"ship_sig": ship_sig(raw), "seed": str(seed_value), "rng_seed": str(rng.seed), "rng_state": str(rng.state), "tick": tick,
		"sim": sim.save(), "state": Marshalls.raw_to_base64(var_to_bytes(state)),
	}


## Identifies the simulation data of a ship: SHA-256 of the flattened ship data with sorted keys. Source notes
## (`source`, `reason`) are stripped by the flattening, so editing them never changes it.
static func ship_sig(raw_data: Dictionary) -> String:
	return JSON.stringify(ShipData.flatten(raw_data), "", true, true).sha256_text()


## Why the last from_save returned null ("" after a success). It starts with "unsupported save" (a readable save of
## another version, ship or ship data: nothing is wrong with the file) or "damaged save" (corrupt or hostile).
static var load_error: String = ""


static func _fail(why: String) -> ShipRuntime:
	load_error = why
	return null


## Rebuilds a runtime from save() output (also after a JSON round trip). Returns null, touching nothing, for a
## malformed, wrong-version, wrong-ship, changed-ship-data or wrong-shape save (reason in `load_error`).
## `ship_data_raw` empty = the default ship file.
static func from_save(d: Dictionary, ship_data_raw: Dictionary = {}) -> ShipRuntime:
	load_error = ""
	var raw_data := ship_data_raw if not ship_data_raw.is_empty() else ShipData.read_file(DEFAULT_SHIP)
	if raw_data.is_empty():
		return _fail("the ship file cannot be read")
	if _is_num(d.get("version")) and float(d["version"]) == float(LEGACY_SAVE_VERSION):
		d = SaveMigration.upgrade_v1(d, raw_data)
		if d.is_empty():
			return _fail(SaveMigration.error)
	var bad := _header_error(d, raw_data)
	if bad != "":
		return _fail(bad)
	var blob_raw := Marshalls.base64_to_raw(d["state"])
	if blob_raw.is_empty():
		return _fail("damaged save: state block")
	var st: Variant = bytes_to_var(blob_raw)
	if typeof(st) != TYPE_DICTIONARY or not _blob_ok(st):
		return _fail("damaged save: state block")
	var loaded := Sim.from_save(d["sim"])
	if loaded == null or loaded.tick != int(d["tick"]):
		return _fail("damaged save: core state")
	var sc: ScenarioBase = null
	var sc_state: Variant = st["scenario"]
	if sc_state != null:
		sc = ScenarioRegistry.create(sc_state["id"])
		if sc == null:
			return _fail("damaged save: unknown scenario")
	var r := create_from_data(raw_data, String(d["seed"]).to_int())
	if not r.valid:
		r.dispose()
		return _fail("the ship file is not valid")
	r._build_for(sc)
	var sys: Dictionary = st["systems"]
	var ok := sys.size() == r.systems.size()
	for s: ShipSystem in r.systems:
		var key := _sys_key(s)
		if not ok or typeof(sys.get(key)) != TYPE_DICTIONARY or not s.load_state(sys[key]):
			ok = false
			break
	if ok and sc != null:
		ok = ShipSystem.vars_load(sc, sc_state["vars"])
		sc.set("_rt", r)
		r.scenario = sc
	if ok:
		ok = r._maps_ok(st)
	if not ok:
		r.dispose()
		return _fail("damaged save: system state")
	r.sim = loaded
	r.tick = loaded.tick
	r.rng.seed = String(d["rng_seed"]).to_int()
	r.rng.state = String(d["rng_state"]).to_int()
	r.setpoints = st["setpoints"]
	r._sent_out = st["sent_out"]
	r._sent_demand = st["sent_demand"]
	r._sent_priority = st["sent_priority"]
	r._scales = st["scales"]
	r.managed_demands = st["managed_demands"]
	r.destroyed = st["destroyed"]
	r.destroyed_reason = st["destroyed_reason"]
	r.ship_events = st["ship_events"]
	r.log_entries = st["log_entries"]
	r.missing_tunes = st["missing_tunes"]
	r._snap = loaded.snapshot()
	for s: ShipSystem in r.systems:
		s.after_load(r._snap)
	return r


static func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


static func _is_int_str(v: Variant) -> bool:
	return typeof(v) == TYPE_STRING and String(v).is_valid_int()


## "" when the header fits this ship data, else the reason.
static func _header_error(d: Dictionary, raw_data: Dictionary) -> String:
	var v: Variant = d.get("version")
	if not _is_num(v):
		return "damaged save: version"
	if float(v) != float(SAVE_VERSION):
		return "unsupported save: from another version (%s, this game reads %d and %d)" % [str(v), LEGACY_SAVE_VERSION, SAVE_VERSION]
	if typeof(d.get("kind")) != TYPE_STRING or d["kind"] != "ship_runtime" or typeof(d.get("ship_id")) != TYPE_STRING:
		return "damaged save: header"
	if d["ship_id"] != str(raw_data.get("registry", "")):
		return "unsupported save: for another ship (%s)" % d["ship_id"]
	if typeof(d.get("ship_sig")) != TYPE_STRING:
		return "damaged save: ship_sig"
	if d["ship_sig"] != ship_sig(raw_data):
		return "unsupported save: the ship data changed since the save"
	for k: String in ["seed", "rng_seed", "rng_state"]:
		if not _is_int_str(d.get(k)):
			return "damaged save: " + k
	var t: Variant = d.get("tick")
	if typeof(t) != TYPE_INT and typeof(t) != TYPE_FLOAT:
		return "damaged save: tick"
	if not is_finite(float(t)) or float(t) < 0.0 or float(t) != floorf(float(t)):
		return "damaged save: tick"
	if typeof(d.get("sim")) != TYPE_DICTIONARY or typeof(d.get("state")) != TYPE_STRING:
		return "damaged save: blocks"
	return ""


## The id-keyed maps and the log lists of a loaded blob hold what the runtime will index and print.
func _maps_ok(st: Dictionary) -> bool:
	for k: String in ["setpoints", "sent_out", "sent_demand", "sent_priority", "scales", "managed_demands"]:
		for id: Variant in st[k]:
			if typeof(id) != TYPE_STRING or not _defs.has(id):
				return false
			var v: Variant = st[k][id]
			if k == "scales":
				if typeof(v) != TYPE_DICTIONARY or not ShipSystem.plain_ok(v):
					return false
				for src: Variant in v:
					if typeof(src) != TYPE_STRING or (typeof(v[src]) != TYPE_FLOAT and typeof(v[src]) != TYPE_INT) or not ShipSystem.plain_ok(v[src]):
						return false
			elif k == "managed_demands":
				if not ShipSystem.plain_ok(v):
					return false
			elif (typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT) or not ShipSystem.plain_ok(v):
				return false
	for e: Variant in st["log_entries"]:
		if not ShipSystem.dict_of(e, {"tick": TYPE_INT, "kind": TYPE_STRING, "id": TYPE_STRING, "text": TYPE_STRING}):
			return false
	for e: Variant in st["ship_events"]:
		if typeof(e) != TYPE_DICTIONARY or typeof(e.get("type")) != TYPE_STRING or not ShipSystem.plain_ok(e):
			return false
	for m: Variant in st["missing_tunes"]:
		if typeof(m) != TYPE_STRING:
			return false
	return true


static func _blob_ok(st: Dictionary) -> bool:
	var types := {
		"systems": TYPE_DICTIONARY, "setpoints": TYPE_DICTIONARY, "sent_out": TYPE_DICTIONARY,
		"sent_demand": TYPE_DICTIONARY, "sent_priority": TYPE_DICTIONARY, "scales": TYPE_DICTIONARY,
		"managed_demands": TYPE_DICTIONARY, "destroyed": TYPE_BOOL, "destroyed_reason": TYPE_STRING,
		"ship_events": TYPE_ARRAY, "log_entries": TYPE_ARRAY, "missing_tunes": TYPE_ARRAY,
	}
	for k: String in types:
		if typeof(st.get(k)) != types[k]:
			return false
	var sc: Variant = st.get("scenario", 1)
	if sc == null:
		return true
	return typeof(sc) == TYPE_DICTIONARY and typeof(sc.get("id")) == TYPE_STRING and typeof(sc.get("vars")) == TYPE_DICTIONARY


## Player command entry. Raw repair, damage and add_heat are not player commands (use assign_team etc.).
func send(c: Dictionary) -> Dictionary:
	if ["repair", "damage", "add_heat", "fire_ignite", "latent_fault", "nacelle_fault"].has(c.get("type", null)):
		return _rejected(c, "%s is not a player command" % str(c["type"]))
	var r := send_debug(c)
	if r.get("accepted", false) and valid and c.get("type", "") != "":
		_log("order", str(c.get("target", c.get("zone", c.get("launcher", "")))), str(c.get("type")))
	return r


## A command the ship issues by itself (alert automation): like send but logged with kind `auto` (or `kind`) instead of
## `order`, so the log tells the player's orders from the ship's.
func send_auto(c: Dictionary, kind: String = "auto") -> Dictionary:
	var r := send_debug(c)
	if r.get("accepted", false) and valid:
		var text := str(c.get("type"))
		if kind == "diag_auto":
			text = "Level %d diagnostic started by the %s" % [int(c.get("level", 0)), modes.alert]
		_log(kind, str(c.get("target", "")), text)
	return r


## A rejected command: the result plus a `rejected` ship event (also in the log), so a panel can show why.
func _rejected(c: Dictionary, reason: String) -> Dictionary:
	if valid:
		event("rejected", {"cmd": str(c.get("type", "")), "reason": reason})
	return ShipSystem.no(reason)


## Same as send but also accepts raw repair, damage and add_heat. For tests and scenario setup only.
func send_debug(c: Dictionary) -> Dictionary:
	if not valid:
		return ShipSystem.no("ship data invalid")
	var r := _dispatch(c)
	if not r.get("accepted", false) and not r.get("queued", false):
		_rejected(c, str(r.get("reason", "")))
	return r


func _dispatch(c: Dictionary) -> Dictionary:
	var e := ""
	match c.get("type", null):
		"fire_ignite":
			e = ShipSystem.chk_str(c, "zone", EnvironmentSystem.ZONES)
			if e == "":
				e = ShipSystem.chk_num(c, "level", 0.0, 1.0)
			if e != "":
				return ShipSystem.no(e)
			environment.fire_ignite(c["zone"], float(c["level"]))
			return ShipSystem.ok()
		"latent_fault":
			e = ShipSystem.chk_str(c, "target")
			if e == "":
				e = ShipSystem.chk_num(c, "amount", 0.0, 100.0)
			if e == "":
				e = ShipSystem.chk_int(c, "at", 0, 1000000000)
			if e != "":
				return ShipSystem.no(e)
			computer.add_latent_fault(c["target"], float(c["amount"]), int(c["at"]))
			return ShipSystem.ok()
		"nacelle_fault":
			e = ShipSystem.chk_str(c, "target", NacelleSystem.SIDES)
			if e == "":
				e = ShipSystem.chk_num(c, "rate", 0.0, 1.0)
			if e != "":
				return ShipSystem.no(e)
			nacelles.inject_fault(c["target"], float(c["rate"]))
			return ShipSystem.ok()
	for s: ShipSystem in systems:
		var r: Variant = s.handle(c, _snap)
		if r != null:
			return r
	return _pass(c)


func _pass(c: Dictionary) -> Dictionary:
	var type: Variant = c.get("type", null)
	if typeof(type) != TYPE_STRING:
		return ShipSystem.no("missing command type")
	if not GENERIC.has(type):
		return ShipSystem.no("unknown command")
	var id: Variant = c.get("target", null)
	if typeof(id) != TYPE_STRING or not _snap["components"].has(id):
		return ShipSystem.no("target must be an existing component")
	var comp_kind: String = _snap["components"][id]["kind"]
	var want := ""
	match type:
		"set_allocation", "set_demand", "set_priority":
			want = "consumer"
		"set_output", "reactor_start", "reactor_online", "reactor_shutdown", "reactor_eject":
			want = "producer"
		"cut_conduit", "restore_conduit":
			want = "conduit"
	if want != "" and comp_kind != want:
		return ShipSystem.no("target must be a " + want)
	if ["set_allocation", "set_demand", "set_priority"].has(type) and not ShipSystem.finite(c.get("value", null)):
		return ShipSystem.no("value must be a finite number")
	if type == "set_demand" and managed_demands.has(id):
		return ShipSystem.no("demand of %s is managed by the ship systems" % id)
	if type == "set_output":
		var v: Variant = c.get("value", null)
		if not ShipSystem.finite(v):
			return ShipSystem.no("value must be a finite number")
		if float(v) < 0.0 or float(v) > float(_defs[id]["max_output"]):
			return ShipSystem.no("output must be within 0..max_output")
		setpoints[id] = float(v)
		if id == "warp_core":
			modes.core_follow = false  # the player's setting replaces the Cruise preset
		return ShipSystem.ok()
	if type.begins_with("reactor_"):
		var rc: Dictionary = _snap["components"][id]
		if not rc.has("countdown"):
			return ShipSystem.no("target is not a reactor")
		var why := reactor_check(type, rc["state"])
		if why != "":
			return ShipSystem.no(why)
	if type == "repair" and ["breach", "ejected"].has(_snap["components"][id]["state"]):
		return ShipSystem.no("beyond repair in state " + _snap["components"][id]["state"])
	cmd(c)
	return {"accepted": true, "queued": true}


## "" when the reactor transition is allowed from `state`, else the reason (mirrors ReactorFsm).
static func reactor_check(type: String, state: String) -> String:
	match type:
		"reactor_start":
			return "" if state == "cold" else "start requires cold, state is " + state
		"reactor_online":
			return "" if state == "standby" else "bring online requires standby, state is " + state
		"reactor_shutdown":
			return "" if ReactorFsm.SHUTDOWN_ALLOWED.has(state) else "shutdown not allowed in " + state
		"reactor_eject":
			return "" if ReactorFsm.EJECT_ALLOWED.has(state) else "eject not allowed in " + state
	return "unknown reactor command"

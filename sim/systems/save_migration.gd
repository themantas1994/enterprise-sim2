class_name SaveMigration
extends RefCounted
## Brings a version-1 ship save up to the current format (ADR 0004 section 1, amended by ADR 0004).
##
## Version 1 stored `data_hash`, the hash of the whole raw ship file (source notes included), and required every
## system block to have exactly the variables of the code that wrote it. Two kinds of version-1 save exist:
##   - the ship definition it was made with is the one running now (compared on the simulation data the save embeds,
##     so a changed source note cannot matter): only the header is relabelled, the strict loader checks the rest;
##   - a save made with the ship file of main at 14bc813 (`KNOWN_V1_HASHES`): the ship has since gained components
##     and systems, so the saved state is laid over a fresh ship of the current definition (`migrate`).
## Any other version-1 save is "unsupported" (a different, readable format), not "damaged".

const KNOWN_V1_HASHES := {"648525652": "14bc813"}
## Component fields that change while the ship runs. Everything else (ratings, capacities, tuning) comes from the
## current ship file, so a retuned ship keeps its new ratings.
const DYNAMIC := ["state", "power", "load", "temp", "integrity", "efficiency", "charge", "cut", "demand", "priority", "allocation", "reachable", "startup_left", "countdown", "output_limit"]
const MAPS := ["setpoints", "sent_out", "sent_demand", "sent_priority", "scales", "managed_demands"]

## Why the last upgrade failed; starts with "unsupported" or "damaged" (ShipRuntime.load_error uses the same words).
static var error := ""


static func _fail(why: String) -> Dictionary:
	error = why
	return {}


static func _decode(b64: Variant) -> Variant:
	if typeof(b64) != TYPE_STRING:
		return null
	var raw := Marshalls.base64_to_raw(b64)
	return bytes_to_var(raw) if not raw.is_empty() else null


static func _encode(v: Variant) -> String:
	return Marshalls.raw_to_base64(var_to_bytes(v))


## The version-2 save made from the version-1 save `d`, or {} with `error` set. `d` is not changed.
static func upgrade_v1(d: Dictionary, raw_data: Dictionary) -> Dictionary:
	error = ""
	if typeof(d.get("kind")) != TYPE_STRING or d["kind"] != "ship_runtime" or typeof(d.get("ship_id")) != TYPE_STRING:
		return _fail("damaged save: header")
	if d["ship_id"] != str(raw_data.get("registry", "")):
		return _fail("unsupported save: for another ship (%s)" % d["ship_id"])
	if typeof(d.get("sim")) != TYPE_DICTIONARY or typeof(d.get("state")) != TYPE_STRING:
		return _fail("damaged save: blocks")
	var st: Variant = _decode(d["state"])
	var sim_old: Variant = _decode(d["sim"].get("state"))
	if typeof(st) != TYPE_DICTIONARY or not ShipRuntime._blob_ok(st):
		return _fail("damaged save: state block")
	if typeof(sim_old) != TYPE_DICTIONARY or typeof(sim_old.get("ship")) != TYPE_DICTIONARY or typeof(sim_old.get("comps")) != TYPE_DICTIONARY:
		return _fail("damaged save: core state")
	for k: String in ["seed", "rng_seed", "rng_state"]:
		if not ShipRuntime._is_int_str(d.get(k)):
			return _fail("damaged save: " + k)
	var sc: ScenarioBase = null
	if st["scenario"] != null:
		sc = ScenarioRegistry.create(st["scenario"]["id"])
		if sc == null:
			return _fail("damaged save: unknown scenario")
	# a fresh ship of the current definition, started the way the save was
	var fresh := ShipRuntime.create_from_data(raw_data, String(d["seed"]).to_int())
	if not fresh.valid:
		fresh.dispose()
		return _fail("unsupported save: the ship file is not valid")
	fresh._build_for(sc)
	var fsave := fresh.save()
	fresh.dispose()
	var fst: Variant = _decode(fsave["state"])
	var fsim: Variant = _decode(fsave["sim"]["state"])
	var out := d.duplicate(true)
	out["version"] = ShipRuntime.SAVE_VERSION
	out["ship_sig"] = fsave["ship_sig"]
	out.erase("data_hash")
	if sim_old["ship"] == fsim["ship"]:
		# the same ship: the components are exact, only variables added to a system since the save start at their defaults
		var systems: Dictionary = _merge_systems(st["systems"], fst["systems"])
		if systems.is_empty():
			return {}
		var same: Dictionary = st.duplicate(true)
		same["systems"] = systems
		out["state"] = _encode(same)
		return out
	if not KNOWN_V1_HASHES.has(str(d.get("data_hash"))):
		return _fail("unsupported save: the ship data changed since the save")
	return _migrate(out, st, sim_old, fst, fsim)


## Lays the saved state over the fresh ship `fst`/`fsim`: components and system variables the save knows keep their
## saved values, everything new (components, systems, variables) starts as on a fresh ship.
static func _migrate(out: Dictionary, st: Dictionary, sim_old: Dictionary, fst: Dictionary, fsim: Dictionary) -> Dictionary:
	var comps_old: Dictionary = sim_old["comps"]
	var sim_new: Dictionary = fsim
	for id: String in sim_new["order"]:
		if not comps_old.has(id):
			continue
		var oc: Variant = comps_old[id]
		var nc: Dictionary = sim_new["comps"][id]
		if typeof(oc) != TYPE_DICTIONARY:
			return _fail("damaged save: core state")
		for f: String in DYNAMIC:
			if nc.has(f) and oc.has(f) and typeof(oc[f]) == typeof(nc[f]):
				nc[f] = oc[f]
		if nc.has("output_limit"):
			nc["output_limit"] = minf(nc["output_limit"], nc["max_output"])
	for k: String in ["queue", "events", "alert", "mode", "reported"]:
		if typeof(sim_old.get(k)) == typeof(sim_new[k]):
			sim_new[k] = sim_old[k]
	var sys_new: Dictionary = _merge_systems(st["systems"], fst["systems"])
	if sys_new.is_empty():
		return {}
	var state := st.duplicate(true)
	state["systems"] = sys_new
	for m: String in MAPS:
		for id: Variant in fst[m]:
			if not comps_old.has(id) and not state[m].has(id):
				state[m][id] = fst[m][id]
	out["sim"]["state"] = _encode(sim_new)
	out["state"] = _encode(state)
	return out


## The system blocks of a fresh ship with the saved values laid over them ({} with `error` set when the save has a
## system or variable this game no longer has).
static func _merge_systems(sys_old: Dictionary, sys_new_in: Dictionary) -> Dictionary:
	var sys_new := sys_new_in.duplicate(true)
	for key: String in sys_old:
		if not sys_new.has(key) or typeof(sys_old[key]) != TYPE_DICTIONARY:
			return _fail("unsupported save: system %s is not in this game" % key)
		for v: String in sys_old[key]:
			if not (sys_new[key] as Dictionary).has(v):
				return _fail("unsupported save: %s.%s is not in this game" % [key, v])
			sys_new[key][v] = sys_old[key][v]
	return sys_new

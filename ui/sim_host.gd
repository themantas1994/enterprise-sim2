extends Node
## SimHost autoload (ADR 0001, ADR 0002): the single bridge between the sim and the panels.
## It owns the ship runtime, steps it at a fixed 10 Hz from the frame delta and publishes snapshots.
## Public interface for panels:
##   snapshot, prev                 latest and previous snapshot (Dictionary, deep copies from the runtime)
##   signal snapshot_ready(snap, prev), signal scenario_changed()
##   panel_ids() -> Array[String]   panel ids in station-menu order
##   panel_title(id) -> String, panel_components(id) -> Array[String], all_ids() -> Array[String]
##   power_unit() -> String
##   send(cmd) -> Dictionary        the only write path for commands
##   scenario_ids() -> Array, start_scenario(id)
##   load_errors                    why no runtime is running (empty when one is), has_runtime() -> bool
##   start_free_play(seed = -1) -> bool                     ADR 0004 section 2
##   save_slot(name) -> bool, load_slot(name) -> bool       user://saves/<name>.json, see below
##   slot_names() -> Array[String], slot_info(name) -> Dictionary, delete_slot(name) -> bool, last_error
##   Saves: JSON text of runtime.save(), written to a temporary file and then renamed. load_slot swaps the
##   runtime only when ShipRuntime.from_save returns non-null; on any failure the running game is untouched.
## Setup: start(ship_path, seed) builds ShipRuntime.create(...) and reads the panel map from the ship file's
## `panels` object, or from ships/1701d_panels.json when the ship file has none. use_runtime(rt, map) injects
## a runtime and a panel map (tests).

signal snapshot_ready(snap: Dictionary, prev: Dictionary)
signal scenario_changed

const TICK := 0.1
const MAX_STEPS_PER_FRAME := 5
const SAVE_DIR := "user://saves"
const SHIP_PATH := "res://ships/1701d.json"
const PANEL_FILE := "res://ships/1701d_panels.json"
const RUNTIME_SCRIPT := "res://sim/systems/ship_runtime.gd"
const PANEL_ORDER := ["msd", "warp_core", "core_cutaway", "fuel", "eps", "flow_map", "shields", "impulse", "sif_idf", "damage_control", "nacelles", "deflector", "weapons", "environment", "computer", "engineering_log"]

var snapshot: Dictionary = {}
var prev: Dictionary = {}
var paused := false
var seed_value := 1
var auto_start := true
var load_errors: Array[String] = []
var last_error := ""            # why the last save, load or delete failed ("" after a success)
var save_dir := SAVE_DIR
var runtime_script := RUNTIME_SCRIPT
var current_ship := SHIP_PATH

var _runtime: Object
var _panels: Dictionary = {}
var _acc := 0.0
var _unit := ""


func _ready() -> void:
	if auto_start and _runtime == null:
		start(SHIP_PATH, seed_value)


func _exit_tree() -> void:
	_dispose_runtime()


func has_runtime() -> bool:
	return _runtime != null


func _dispose_runtime() -> void:
	if _runtime != null and _runtime.has_method("dispose"):
		_runtime.call("dispose")
	_runtime = null


func _process(delta: float) -> void:
	advance(delta)


## Accumulates frame time and steps the runtime at a fixed 10 Hz. Returns the number of steps done.
func advance(delta: float) -> int:
	if paused or _runtime == null:
		return 0
	_acc += delta
	var steps := 0
	while _acc >= TICK and steps < MAX_STEPS_PER_FRAME:
		_acc -= TICK
		step_once()
		steps += 1
	if steps == MAX_STEPS_PER_FRAME:
		_acc = 0.0
	return steps


func step_once() -> void:
	if _runtime == null:
		return
	_runtime.call("step")
	prev = snapshot
	snapshot = _runtime.call("snapshot")
	snapshot_ready.emit(snapshot, prev)


func start(ship_path: String, seed_in: int) -> bool:
	seed_value = seed_in
	load_errors.clear()
	current_ship = ship_path
	if not ResourceLoader.exists(runtime_script):
		return _fail("ship runtime not available")
	var script: Script = load(runtime_script)
	var rt: Variant = script.call("create", ship_path, seed_in)
	if rt == null:
		return _fail("ship runtime could not load " + ship_path)
	if not bool(rt.get("valid")):
		var why := "; ".join(PackedStringArray((rt.get("errors") as Array).map(func(e: Variant) -> String: return str(e))))
		rt.call("dispose")
		return _fail("ship file missing or invalid: %s (%s)" % [ship_path, why if why != "" else "no systems data"])
	var info := _ship_info(ship_path)
	use_runtime(rt, info["map"], str(info["unit"]))
	return true


## Panel map and power unit of a ship file (the map comes from ships/1701d_panels.json when the file has none).
func _ship_info(path: String) -> Dictionary:
	var data := _read_json(path)
	var map: Variant = data.get("panels", null)
	if typeof(map) != TYPE_DICTIONARY:
		map = _read_json(PANEL_FILE)
		if map.has("panels") and typeof(map["panels"]) == TYPE_DICTIONARY:
			map = map["panels"]
	return {"map": map if typeof(map) == TYPE_DICTIONARY else {}, "unit": str(data.get("power_unit", ""))}


func _fail(message: String) -> bool:
	load_errors.append(message)
	_dispose_runtime()
	_panels = {}
	snapshot = {}
	prev = {}
	snapshot_ready.emit(snapshot, prev)
	scenario_changed.emit()
	return false


func use_runtime(runtime: Object, panel_map: Dictionary, unit: String = "") -> void:
	if _runtime != null and _runtime != runtime:
		_dispose_runtime()
	load_errors.clear()
	_runtime = runtime
	_unit = unit
	_panels = _normalise(panel_map)
	_acc = 0.0
	prev = {}
	snapshot = runtime.call("snapshot") if runtime != null else {}
	snapshot_ready.emit(snapshot, prev)
	scenario_changed.emit()


func panel_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in PANEL_ORDER:
		if _panels.has(id):
			out.append(id)
	for id: String in _panels:
		if not out.has(id):
			out.append(id)
	return out


func panel_title(id: String) -> String:
	return str(_panels.get(id, {}).get("title", id))


func panel_components(id: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(_panels.get(id, {}).get("components", []))
	return out


func all_ids() -> Array[String]:
	var out: Array[String] = []
	for pid: String in _panels:
		for cid: String in _panels[pid]["components"]:
			if not out.has(cid):
				out.append(cid)
	return out


func power_unit() -> String:
	return _unit


## The only write path for commands. Returns the runtime's result, {} when there is no runtime.
func send(cmd: Dictionary) -> Dictionary:
	if _runtime == null:
		return {"accepted": false, "reason": "no runtime"}
	var result: Variant = _runtime.call("send", cmd)
	return result if typeof(result) == TYPE_DICTIONARY else {}


func scenario_ids() -> Array:
	if _runtime == null:
		return []
	return _runtime.call("scenario_ids")


func start_scenario(id: String) -> void:
	if _runtime == null:
		return
	_runtime.call("start_scenario", id)
	snapshot = _runtime.call("snapshot")
	snapshot_ready.emit(snapshot, prev)
	scenario_changed.emit()


## Free play (ADR 0004 section 2): resets the ship like a scenario start, with an optional seed (-1 keeps it).
func start_free_play(seed_in: int = -1) -> bool:
	if _runtime == null or not _runtime.has_method("start_free_play"):
		return false
	var ok: Variant = _runtime.call("start_free_play", seed_in)
	snapshot = _runtime.call("snapshot")
	snapshot_ready.emit(snapshot, prev)
	scenario_changed.emit()
	return ok == true


# --- save slots --------------------------------------------------------------------------

static func valid_slot(slot: String) -> bool:
	return SimHostNames.valid(slot)


func slot_path(slot: String) -> String:
	return "%s/%s.json" % [save_dir, slot]


## The existing slot whose name equals `slot` ignoring case ("" when none): "Alpha" and "alpha" are one file
## on Windows and macOS, so they are one slot everywhere.
func resolve_slot(slot: String) -> String:
	for n in slot_names():
		if n.to_lower() == slot.to_lower():
			return n
	return ""


func _slot_fail(message: String) -> bool:
	last_error = message
	return false


## Writes runtime.save() as JSON text to <slot>.json.tmp and renames it over <slot>.json.
func save_slot(slot: String) -> bool:
	if not valid_slot(slot):
		return _slot_fail("invalid slot name")
	if _runtime == null or not _runtime.has_method("save"):
		return _slot_fail("no ship running")
	var d: Variant = _runtime.call("save")
	if typeof(d) != TYPE_DICTIONARY or (d as Dictionary).is_empty():
		return _slot_fail("the ship could not be saved")
	if DirAccess.make_dir_recursive_absolute(save_dir) != OK:
		return _slot_fail("cannot create " + save_dir)
	var existing := resolve_slot(slot)
	var final_path := slot_path(existing if existing != "" else slot)
	var tmp := final_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return _slot_fail("cannot write " + tmp)
	f.store_string(JSON.stringify(d))
	var werr := f.get_error()
	f.close()
	if werr != OK:
		DirAccess.remove_absolute(tmp)
		return _slot_fail("write failed")
	var err := DirAccess.rename_absolute(tmp, final_path)
	if err != OK and FileAccess.file_exists(final_path):
		DirAccess.remove_absolute(final_path)
		err = DirAccess.rename_absolute(tmp, final_path)
	if err != OK:
		DirAccess.remove_absolute(tmp)
		return _slot_fail("cannot replace " + final_path)
	last_error = ""
	return true


## Reads <slot>.json and swaps the runtime for ShipRuntime.from_save(...) only when that is non-null.
func load_slot(slot: String) -> bool:
	if not valid_slot(slot):
		return _slot_fail("invalid slot name")
	var found := resolve_slot(slot)
	var path := slot_path(found if found != "" else slot)
	if not FileAccess.file_exists(path):
		return _slot_fail("no such save: " + slot)
	var parsed: Variant = _parse(path)
	if typeof(parsed) != TYPE_DICTIONARY:
		return _slot_fail("save file is damaged: " + slot)
	if not ResourceLoader.exists(runtime_script):
		return _slot_fail("ship runtime not available")
	var script: Script = load(runtime_script)
	var rt: Variant = script.call("from_save", parsed)
	if rt == null or not bool((rt as Object).get("valid")):
		if rt != null and rt.has_method("dispose"):
			rt.call("dispose")
		var why := str(script.get("load_error")) if script.get("load_error") != null else ""
		return _slot_fail("%s: %s" % [slot, why if why != "" else "damaged or from another ship"])
	var map := _panels
	var unit := _unit
	if map.is_empty():
		var info := _ship_info(current_ship)
		map = info["map"]
		unit = str(info["unit"])
	use_runtime(rt, map, unit)
	last_error = ""
	return true


## JSON file as a Variant, null when it does not parse (no engine error message).
func _parse(path: String) -> Variant:
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	return j.data


func delete_slot(slot: String) -> bool:
	var found := resolve_slot(slot)
	if not valid_slot(slot) or found == "":
		return _slot_fail("no such save")
	if DirAccess.remove_absolute(slot_path(found)) != OK:
		return _slot_fail("cannot delete " + slot)
	last_error = ""
	return true


## Slot names (files <slot>.json in the save directory), sorted.
func slot_names() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(save_dir)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.ends_with(".json") and valid_slot(f.trim_suffix(".json")):
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out


## {slot, ok, tick, modified (unix seconds), error}: tick comes from the file; ok is false when it cannot be read.
func slot_info(slot: String) -> Dictionary:
	var path := slot_path(slot)
	var info := {"slot": slot, "ok": false, "tick": 0, "modified": 0, "error": ""}
	if not FileAccess.file_exists(path):
		info["error"] = "missing"
		return info
	info["modified"] = FileAccess.get_modified_time(path)
	var parsed: Variant = _parse(path)
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("tick"):
		info["error"] = "damaged"
		return info
	info["ok"] = true
	info["tick"] = int(parsed["tick"])
	return info


func _normalise(map: Dictionary) -> Dictionary:
	var out := {}
	for pid: String in map:
		var entry: Variant = map[pid]
		var title := pid
		var comps: Array = []
		if typeof(entry) == TYPE_DICTIONARY:
			title = str(entry.get("title", pid))
			comps = entry.get("components", [])
		elif typeof(entry) == TYPE_ARRAY:
			comps = entry
		var ids: Array[String] = []
		for c: Variant in comps:
			ids.append(str(c))
		out[pid] = {"title": title, "components": ids}
	return out


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

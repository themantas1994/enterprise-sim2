class_name FlowModel
extends RefCounted
## Phase 8 view models: pure static functions that turn one snapshot (SimHost.snapshot shape) into what the animated displays draw.
## No nodes, no state, no sim import; a missing section, id or the empty snapshot gives the zero value, never an error.
## Plasma is presentation only (design C1): the sim has no plasma network, so it follows the nacelle plasma_flow values.
## Tuning constants here are ledger rows D-ANIM-006 to D-ANIM-008 and D-ANIM-017: STARTUP_INTENSITY_STEP, FAULT_MISALIGN_FLOOR, PULSE_K,
## PULSE_K_FAULT, ANTI_FROM_STEP, MATTER_FROM_STEP, MAX_LIT, POWER_EPS, OVERLOAD_LOAD.

const S_OK := "ok"
const S_OVERLOAD := "overload"
const S_DEAD := "dead"
const S_LEAK := "leak"
const S_ISOLATED := "isolated"

const V_COLD := "cold"
const V_STARTUP := "startup"
const V_RUNNING := "running"
const V_FAULT := "fault"
const V_CONTAINED := "contained"
const V_LOST := "lost"
const V_EJECTED := "ejected"

## Injector counts of the 1701-D warp core (ships/1701d.json junctions warp_injector_matter_1..6 and _antimatter_1..3;
## WarpCoreSystem.MATTER and ANTI). A test compares them with the ship file.
const MATTER_INJECTORS := 6.0
const ANTI_INJECTORS := 3.0
const MAX_LIT := 6                        # dilithium frame pills per stack above and below the chamber
const STARTUP_INTENSITY_STEP := 0.15      # chamber glow per cold-start step (steps 1 to 3)
const FAULT_MISALIGN_FLOOR := 0.25        # chamber flicker shown for a containment fault (warp.fault_active) even when alignment is perfect
const PULSE_K := 2
const PULSE_K_FAULT := 3
const MATTER_FROM_STEP := 1               # the matter stream appears with the first start-up step (heating)
const ANTI_FROM_STEP := 3                 # the antimatter stream appears when pressurizing, as in the approved start-up mockup
const COOLANT_LEVEL_FULL := 100.0         # the sim keeps loop level in percent
const POWER_EPS := 0.001
const OVERLOAD_LOAD := 1.0                # load is power over rated: above 1.0 a conduit is above its rating
const DEAD_STATES := ["cut", "destroyed"]
const STARTUP_STAGES := ["heating", "heated", "injecting", "idle", "pressurizing", "ready", "startup", "standby"]
const RUNNING_STAGES := ["online", "overload"]


static func _dict(v: Variant) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _ship(snap: Dictionary, section: String) -> Dictionary:
	return _dict(_dict(snap.get("ship", {})).get(section, {}))


## Which way power flows in every conduit of `topo`: id -> 1 (from to to), -1 (to to from) or 0 (no flow). The sim gives a conduit
## only the size of the power entering it, and the ship file calls conduits undirected, so the direction is inferred here:
## a negative power is taken as given; a conduit next to a consumer runs into it; next to a producer that delivers power it runs
## away from it; then junctions are peeled: a junction with exactly one unknown conduit gets its direction from the balance (power
## in against power out over the known ones). Anything left runs from to to.
static func directions(snap: Dictionary, topo: Array[Dictionary]) -> Dictionary:
	var comps := _dict(snap.get("components", {}))
	var dirs := {}
	var pw := {}
	for t in topo:
		var id: String = t["id"]
		var c := _dict(comps.get(id, {}))
		var p := float(c.get("power", 0.0))
		pw[id] = absf(p)
		if DEAD_STATES.has(str(c.get("state", ""))) or not comps.has(id) or absf(p) <= POWER_EPS:
			dirs[id] = 0
		elif p < 0.0:
			dirs[id] = -1
	for t in topo:
		var id2: String = t["id"]
		if dirs.has(id2):
			continue
		var fk := _kind(comps, t["from"])
		var tk := _kind(comps, t["to"])
		if tk == "consumer":
			dirs[id2] = 1
		elif fk == "consumer":
			dirs[id2] = -1
		elif fk == "producer" and float(_dict(comps.get(t["from"], {})).get("power", 0.0)) > POWER_EPS:
			dirs[id2] = 1
		elif tk == "producer" and float(_dict(comps.get(t["to"], {})).get("power", 0.0)) > POWER_EPS:
			dirs[id2] = -1
	var progress := true
	var guard := 0
	while progress and guard <= topo.size():
		progress = false
		guard += 1
		var open := {}                       # junction -> its conduits with an unknown direction
		var net := {}                        # junction -> power in minus power out over the known conduits
		for t in topo:
			var id3: String = t["id"]
			for end: String in [t["from"], t["to"]]:
				if _kind(comps, end) != "junction":
					continue
				if not dirs.has(id3):
					open[end] = (open.get(end, []) as Array) + [t]
				elif int(dirs[id3]) != 0:
					var inflow: bool = (int(dirs[id3]) > 0 and t["to"] == end) or (int(dirs[id3]) < 0 and t["from"] == end)
					net[end] = float(net.get(end, 0.0)) + (float(pw[id3]) if inflow else -float(pw[id3]))
		for n: String in open:
			var list: Array = open[n]
			if list.size() != 1:
				continue
			var e: Dictionary = list[0]
			if dirs.has(e["id"]):
				continue
			var leaves: bool = float(net.get(n, 0.0)) >= 0.0      # a surplus at the junction leaves through the unknown conduit
			if leaves:
				dirs[e["id"]] = 1 if e["from"] == n else -1
			else:
				dirs[e["id"]] = 1 if e["to"] == n else -1
			progress = true
	for t in topo:
		if not dirs.has(t["id"]):
			dirs[t["id"]] = 1
	return dirs


static func _kind(comps: Dictionary, id: String) -> String:
	var c: Variant = comps.get(id, null)
	return str((c as Dictionary).get("kind", "junction")) if typeof(c) == TYPE_DICTIONARY else "junction"


## {dir: -1, 0 or 1 (from `dirs` when given, else the sign of the power), rate: load (power over rated), state: ok, overload or dead}.
static func conduit(snap: Dictionary, id: String, dirs: Dictionary = {}) -> Dictionary:
	var comps := _dict(snap.get("components", {}))
	if not comps.has(id) or typeof(comps[id]) != TYPE_DICTIONARY:
		return {"dir": 0, "rate": 0.0, "state": S_DEAD}
	var c: Dictionary = comps[id]
	if DEAD_STATES.has(str(c.get("state", ""))):
		return {"dir": 0, "rate": 0.0, "state": S_DEAD}
	var power := float(c.get("power", 0.0))
	var load_value := maxf(0.0, float(c.get("load", 0.0)))
	var dir := 0
	if absf(power) > POWER_EPS:
		dir = int(dirs[id]) if dirs.has(id) else (1 if power > 0.0 else -1)
	return {"dir": dir, "rate": load_value, "state": S_OVERLOAD if load_value > OVERLOAD_LOAD else S_OK}


## {rate: cooling flow 0..1, level: 0..1, state: ok, leak, isolated or dead}. An isolated loop has no flow, leaking or not.
static func coolant(snap: Dictionary, loop_id: String) -> Dictionary:
	var sec := _ship(snap, "coolant")
	if not sec.has(loop_id) or typeof(sec[loop_id]) != TYPE_DICTIONARY:
		return {"rate": 0.0, "level": 0.0, "state": S_DEAD}
	var l: Dictionary = sec[loop_id]
	var level := clampf(float(l.get("level", 0.0)) / COOLANT_LEVEL_FULL, 0.0, 1.0)
	if bool(l.get("isolated", false)):
		return {"rate": 0.0, "level": level, "state": S_ISOLATED}
	var rate := clampf(float(l.get("flow", 0.0)), 0.0, 1.0)
	var state := S_LEAK if float(l.get("leak_rate", 0.0)) > 0.0 else S_OK
	return {"rate": rate, "level": level, "state": state}


## The core view model: {view (cold, startup, running, fault, contained, lost, ejected), lit (frame pills lit per stack, 0..6),
## intensity (chamber glow 0..1), matter and anti (stream strength 0..1), field (annular forcefield 0..1), pulse_k (glow pulses
## per loop), misalign (flicker 0..1), fault (a containment fault or failing containment; lost injectors show in matter and anti instead), output (applied output 0..1 that leaves
## through the plasma exit: the cap of a running core, 0 in every other view, even when the chamber glows)}.
static func core(snap: Dictionary) -> Dictionary:
	var w := _ship(snap, "warp")
	var stage := str(w.get("stage", "cold"))
	var breach := str(w.get("breach", ""))
	var step := int(w.get("step", 0))
	var fault := (bool(w.get("fault_active", false)) and stage != "cold") or stage == "containment_failing"
	var view := _view(stage, breach, fault)
	var m := {"view": view, "lit": 0, "intensity": 0.0, "matter": 0.0, "anti": 0.0, "field": 0.0,
		"pulse_k": PULSE_K_FAULT if view == V_FAULT else PULSE_K, "misalign": 0.0, "fault": view == V_FAULT, "output": 0.0}
	if view == V_COLD or view == V_EJECTED:
		return m
	var matter := clampf(float(w.get("matter_usable", 0)) / MATTER_INJECTORS, 0.0, 1.0)
	var anti := clampf(float(w.get("antimatter_usable", 0)) / ANTI_INJECTORS, 0.0, 1.0)
	var ff := clampf(float(w.get("forcefield", 0.0)), 0.0, 1.0)
	var misalign := clampf(1.0 - float(w.get("alignment", 1.0)), 0.0, 1.0)
	match view:
		V_STARTUP:
			m["lit"] = clampi(step, 0, MAX_LIT)
			m["intensity"] = clampf(STARTUP_INTENSITY_STEP * float(step), 0.0, 1.0)
			m["matter"] = matter if step >= MATTER_FROM_STEP else 0.0
			m["anti"] = anti if step >= ANTI_FROM_STEP else 0.0
			m["field"] = ff
		V_RUNNING, V_FAULT:
			m["lit"] = MAX_LIT
			m["intensity"] = clampf(float(w.get("cap", 0.0)), 0.0, 1.0)
			m["output"] = m["intensity"]       # only a running core delivers power to the trunks
			m["matter"] = matter
			m["anti"] = anti
			m["field"] = ff
			m["misalign"] = maxf(misalign, FAULT_MISALIGN_FLOOR) if view == V_FAULT else misalign
		V_CONTAINED:
			m["lit"] = MAX_LIT
			m["intensity"] = 1.0
			m["matter"] = matter
			m["anti"] = anti
			m["field"] = ff
		V_LOST:
			m["lit"] = MAX_LIT
			m["intensity"] = 1.0
	return m


static func _view(stage: String, breach: String, fault: bool) -> String:
	if stage == "ejected":
		return V_EJECTED
	if breach == "uncontained":
		return V_LOST
	if breach == "contained":
		return V_CONTAINED
	if stage == "breach" or fault:
		return V_FAULT          # a breach the sim has not classified yet is shown as a fault, not as a calm picture
	if RUNNING_STAGES.has(stage):
		return V_RUNNING
	if STARTUP_STAGES.has(stage):
		return V_STARTUP
	return V_COLD


## {rate: the larger nacelle plasma flow, port, stbd, present: the snapshot has a nacelles section}: presentation only, all 0.0
## without that section. A nacelle that is not at warp has plasma flow 0.0 but is not broken (present stays true).
static func plasma(snap: Dictionary) -> Dictionary:
	var n := _ship(snap, "nacelles")
	var port := maxf(0.0, float(_dict(n.get("port", {})).get("plasma_flow", 0.0)))
	var stbd := maxf(0.0, float(_dict(n.get("stbd", {})).get("plasma_flow", 0.0)))
	return {"rate": maxf(port, stbd), "port": port, "stbd": stbd, "present": not n.is_empty()}


## {id, from, to} for every entry of the ship file's `conduits` (raw or flattened ship data).
static func topology(ship: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var arr: Variant = ship.get("conduits", [])
	if typeof(arr) != TYPE_ARRAY:
		return out
	for c: Variant in arr:
		if typeof(c) == TYPE_DICTIONARY and c.has("id"):
			out.append({"id": str(c["id"]), "from": str(c.get("from", "")), "to": str(c.get("to", ""))})
	return out


## What surrounds a selected conduit or node (Phase 10): {carrying, up, down, standby}, each an Array of conduit ids except
## `carrying` (bool: the selection itself moves power now). `up` are the conduits that bring power to the selection and
## `down` those that take it on, followed along the inferred flow directions (`directions`); `standby` are the usable
## conduits touching the selection that carry nothing now: the routes the solver could use if the flow had to change.
## A cut or destroyed conduit is never usable. An id that is not in `topo` is a node; an unknown node has no neighbours.
static func relations(snap: Dictionary, topo: Array[Dictionary], id: String, dirs: Dictionary = {}) -> Dictionary:
	var comps := _dict(snap.get("components", {}))
	if dirs.is_empty():
		dirs = directions(snap, topo)
	var by_id := {}
	for t in topo:
		by_id[t["id"]] = t
	var start_up: Array[String] = []     # nodes whose incoming flow is "upstream of the selection"
	var start_down: Array[String] = []
	var touching: Array[String] = []     # nodes the selection touches (standby routes are looked for there)
	var carrying := false
	if by_id.has(id):
		var t: Dictionary = by_id[id]
		var d := int(dirs.get(id, 0))
		carrying = _carries(comps, id)
		start_up.append(t["to"] if d < 0 else t["from"])
		start_down.append(t["from"] if d < 0 else t["to"])
		touching.assign([t["from"], t["to"]])
	else:
		start_up.append(id)
		start_down.append(id)
		touching.append(id)
		for t in topo:
			if (t["from"] == id or t["to"] == id) and _carries(comps, t["id"]):
				carrying = true
	var up := _walk(comps, topo, dirs, start_up, true, id)
	var down := _walk(comps, topo, dirs, start_down, false, id)
	var standby: Array[String] = []
	for t in topo:
		if t["id"] != id and (touching.has(t["from"]) or touching.has(t["to"])) and _usable(comps, t["id"]) and not _carries(comps, t["id"]):
			standby.append(t["id"])
	return {"carrying": carrying, "up": up, "down": down, "standby": standby}


static func _usable(comps: Dictionary, id: String) -> bool:
	var c := _dict(comps.get(id, {}))
	return not c.is_empty() and not DEAD_STATES.has(str(c.get("state", "")))


static func _carries(comps: Dictionary, id: String) -> bool:
	return _usable(comps, id) and absf(float(_dict(comps.get(id, {})).get("power", 0.0))) > POWER_EPS


## Conduits found walking from the nodes in `frontier` against (`upstream`) or along the flow, over carrying conduits only.
static func _walk(comps: Dictionary, topo: Array[Dictionary], dirs: Dictionary, frontier: Array[String], upstream: bool, skip: String) -> Array[String]:
	var found: Array[String] = []
	var seen := {}
	var queue: Array[String] = frontier.duplicate()
	while not queue.is_empty():
		var n: String = queue.pop_front()
		if seen.has(n):
			continue
		seen[n] = true
		for t in topo:
			var cid: String = t["id"]
			var d := int(dirs.get(cid, 0))
			if cid == skip or found.has(cid) or d == 0 or not _carries(comps, cid):
				continue
			# a conduit "enters" n when it flows into it and "leaves" n when it flows out of it
			var enters: bool = (t["to"] == n and d > 0) or (t["from"] == n and d < 0)
			var leaves: bool = (t["from"] == n and d > 0) or (t["to"] == n and d < 0)
			if (upstream and enters) or (not upstream and leaves):
				found.append(cid)
				var far: String = (t["from"] if d > 0 else t["to"]) if upstream else (t["to"] if d > 0 else t["from"])
				queue.append(far)
	return found


## Power leaving junction `id` in the ship's power unit (Paulo, Q7b C): the sum of the power in the conduits that leave it, by
## the inferred flow direction (`directions`). Hubs and nodes have no rating, so this is not a percentage.
static func node_flow(snap: Dictionary, topo: Array[Dictionary], id: String, dirs: Dictionary = {}) -> float:
	var comps := _dict(snap.get("components", {}))
	if dirs.is_empty():
		dirs = directions(snap, topo)
	var total := 0.0
	for t in topo:
		var d := int(dirs.get(t["id"], 0))
		if (t["from"] == id and d > 0) or (t["to"] == id and d < 0):
			total += absf(float(_dict(comps.get(t["id"], {})).get("power", 0.0)))
	return total

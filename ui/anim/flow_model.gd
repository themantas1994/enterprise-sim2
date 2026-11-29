class_name FlowModel
extends RefCounted
## Phase 8 view models: pure static functions that turn one snapshot (SimHost.snapshot shape) into what the animated displays draw.
## No nodes, no state, no sim import; a missing section, id or the empty snapshot gives the zero value, never an error.
## Plasma is presentation only (design C1): the sim has no plasma network, so it follows the nacelle plasma_flow values.
## Tuning constants here are ledger rows D-ANIM-### (Task 9): STARTUP_INTENSITY_STEP, FAULT_MISALIGN_FLOOR, PULSE_K, PULSE_K_FAULT,
## ANTI_FROM_STEP, MATTER_FROM_STEP, MAX_LIT.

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
const FAULT_MISALIGN_FLOOR := 0.25        # flicker shown for an injector fault even when alignment is perfect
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


## {dir: -1, 0 or 1 (sign of power), rate: load (power over rated), state: ok, overload or dead}.
static func conduit(snap: Dictionary, id: String) -> Dictionary:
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
		dir = 1 if power > 0.0 else -1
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
## per loop), misalign (flicker 0..1), fault (injector fault or failing containment), output (applied output 0..1 that leaves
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


## {rate: the larger nacelle plasma flow, port, stbd}: presentation only, all 0.0 without a nacelles section.
static func plasma(snap: Dictionary) -> Dictionary:
	var n := _ship(snap, "nacelles")
	var port := maxf(0.0, float(_dict(n.get("port", {})).get("plasma_flow", 0.0)))
	var stbd := maxf(0.0, float(_dict(n.get("stbd", {})).get("plasma_flow", 0.0)))
	return {"rate": maxf(port, stbd), "port": port, "stbd": stbd}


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


## Power leaving junction `id` in the ship's power unit (Paulo, Q7b C): the sum of the positive flow of its outgoing conduits
## (power > 0 where `from` is `id`, power < 0 where `to` is `id`). Hubs and nodes have no rating, so this is not a percentage.
static func node_flow(snap: Dictionary, topo: Array[Dictionary], id: String) -> float:
	var comps := _dict(snap.get("components", {}))
	var total := 0.0
	for t in topo:
		var out_dir := 0
		if t["from"] == id:
			out_dir = 1
		elif t["to"] == id:
			out_dir = -1
		if out_dir == 0:
			continue
		var cm := conduit(snap, t["id"])
		if cm["state"] == S_DEAD:
			continue
		var power := float(_dict(comps.get(t["id"], {})).get("power", 0.0))
		total += maxf(0.0, power * float(out_dir))
	return total

class_name EpsHeatModel
extends RefCounted
## Phase 9 A4, EPS overload sparks and conduit heat: a pure model from a snapshot and a conduit id to {heat 0..1, stage cool|warm|hot, overload bool,
## overload_amt 0..1, sparks 0..SPARKS_MAX, dead bool}. `heat` is the conduit temperature between ambient (20) and the heat threshold (100, the loader
## default of every component without its own value: sim/core/ship_loader.gd); past it the conduit is damaged by the sim. Sparks appear on an overloaded
## conduit (load above 1.0, FlowModel.OVERLOAD_LOAD) or one that is nearly at its heat threshold, more of them the worse it is. A dead (cut or destroyed)
## conduit shows neither. Tuning: ledger rows D-ANIM-097 to D-ANIM-100.

const AMBIENT := 20.0
const THRESHOLD := 100.0
const STAGE_WARM := 0.35
const STAGE_HOT := 0.75
const OVERLOAD_SPAN := 0.25
const SPARKS_MAX := 6


static func _dict(v: Variant) -> Dictionary:
	return v as Dictionary if typeof(v) == TYPE_DICTIONARY else {}


static func stage_of(heat: float) -> String:
	if heat >= STAGE_HOT:
		return "hot"
	if heat >= STAGE_WARM:
		return "warm"
	return "cool"


static func view(snap: Dictionary, id: String) -> Dictionary:
	var out := {"heat": 0.0, "stage": "cool", "overload": false, "overload_amt": 0.0, "sparks": 0, "dead": true}
	var c := _dict(_dict(snap.get("components", {})).get(id, {}))
	if c.is_empty() or FlowModel.DEAD_STATES.has(str(c.get("state", ""))):
		return out
	out["dead"] = false
	var heat := clampf((float(c.get("temp", AMBIENT)) - AMBIENT) / (THRESHOLD - AMBIENT), 0.0, 1.0)
	var load_value := maxf(0.0, float(c.get("load", 0.0)))
	var over := load_value > FlowModel.OVERLOAD_LOAD
	var amt := clampf((load_value - 1.0) / OVERLOAD_SPAN, 0.0, 1.0) if over else 0.0
	out["heat"] = heat
	out["stage"] = stage_of(heat)
	out["overload"] = over
	out["overload_amt"] = amt
	var near := clampf((heat - STAGE_HOT) / (1.0 - STAGE_HOT), 0.0, 1.0) if heat >= STAGE_HOT else 0.0
	var worst := maxf(amt, near)
	if over or heat >= STAGE_HOT:
		out["sparks"] = clampi(1 + roundi(float(SPARKS_MAX - 1) * worst), 1, SPARKS_MAX)
	return out

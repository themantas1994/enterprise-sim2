class_name CoreHeatModel
extends RefCounted
## Phase 9 A2, core heating: a pure model (no nodes) from a snapshot to what the core view shows about heat. Reads `components.warp_core`
## (temp, load = power over rated, state, countdown in ticks while the containment is failing), `ship.warp` (stage, breach, field_pct) and the
## coolant loops (`ship.coolant.<loop>` and the loop components' temp). Temperatures are the game scale of D-CORE-004 (ambient 20, heat threshold
## 150, critical 220: the warp_core entry of the ship file). Breach: the containment field is 40 percent at the critical integrity and 15 percent at the
## breach (D-CORE-002), the countdown to the breach is breach_ticks (1200 ticks). Tuning constants: ledger rows D-ANIM-090 to D-ANIM-096.
## Result: {stage cool|warm|hot|critical, heat 0..1 (ambient to critical), glow 0..1, overload bool, overload_amt 0..1, cue none|warning|fault|countdown|breach,
## countdown_s float (-1 when none), countdown_frac 0..1 (0 at the start of the countdown, 1 at the breach), field_low bool, loops {id: {...}}}.

const AMBIENT := 20.0
const WARN := 150.0            # heat threshold of the core (ship file warp_core.heat_threshold)
const CRIT := 220.0            # critical temperature (ship file warp_core.critical_temp)
const STAGE_WARM := 0.40       # share of the ambient-to-critical span where the glow turns from cool to warm
const STAGE_CRITICAL := 0.90
const OVERLOAD_SPAN := 0.25    # load above 1.0 that counts as full overload shimmer
const BREACH_TICKS := 1200.0
const TICK_SECONDS := 0.1
const FIELD_WARN_PCT := 40.0   # D-CORE-002: containment field at the critical integrity
const LOOPS := ["coolant_core", "coolant_eps"]
const STAGES := ["cool", "warm", "hot", "critical"]


static func _dict(v: Variant) -> Dictionary:
	return v as Dictionary if typeof(v) == TYPE_DICTIONARY else {}


static func stage_of(heat: float) -> String:
	var warn_share := (WARN - AMBIENT) / (CRIT - AMBIENT)
	if heat >= STAGE_CRITICAL:
		return "critical"
	if heat >= warn_share:
		return "hot"
	if heat >= STAGE_WARM:
		return "warm"
	return "cool"


static func heat_of(temp: float) -> float:
	return clampf((temp - AMBIENT) / (CRIT - AMBIENT), 0.0, 1.0)


static func view(snap: Dictionary) -> Dictionary:
	var comps := _dict(snap.get("components", {}))
	var ship := _dict(snap.get("ship", {}))
	var warp := _dict(ship.get("warp", {}))
	var core := _dict(comps.get("warp_core", {}))
	var stage_name := str(warp.get("stage", "cold"))
	var cstate := str(core.get("state", ""))
	var cold := stage_name == "cold" or stage_name == "ejected" or cstate == "cold" or cstate == "ejected"
	var heat := 0.0 if cold else heat_of(float(core.get("temp", AMBIENT)))
	var load_value := 0.0 if cold else maxf(0.0, float(core.get("load", 0.0)))
	var overload := load_value > 1.0
	var field_pct := float(warp.get("field_pct", 100.0))
	var m := {
		"stage": stage_of(heat), "heat": heat, "glow": heat, "overload": overload,
		"overload_amt": clampf((load_value - 1.0) / OVERLOAD_SPAN, 0.0, 1.0) if overload else 0.0,
		"cue": "none", "countdown_s": -1.0, "countdown_frac": 0.0,
		"field_low": (not cold) and field_pct < FIELD_WARN_PCT, "temp": float(core.get("temp", AMBIENT)), "loops": {},
	}
	if stage_name == "breach" or cstate == "breach":
		m["cue"] = "breach"
		m["countdown_frac"] = 1.0
		m["countdown_s"] = 0.0
		m["glow"] = 1.0
		m["stage"] = "critical"
	elif cstate == "containment_failing" or stage_name == "containment_failing":
		var left := clampf(float(core.get("countdown", BREACH_TICKS)), 0.0, BREACH_TICKS)
		m["cue"] = "countdown"
		m["countdown_s"] = left * TICK_SECONDS
		m["countdown_frac"] = 1.0 - left / BREACH_TICKS
	elif not cold and bool(warp.get("fault_active", false)):
		m["cue"] = "fault"                 # a containment fault (the core takes damage over time): a still picture needs its own cue, not only the flicker
	elif not cold and (m["stage"] == "hot" or m["stage"] == "critical" or m["field_low"]):
		m["cue"] = "warning"
	var loops := {}
	for id: String in LOOPS:
		loops[id] = loop(snap, id)
	m["loops"] = loops
	return m


## One coolant loop: {rate 0..1, level 0..1, state ok|leak|isolated|dead (FlowModel), leak bool, leak_rate, refilling bool, heat 0..1, stage}.
static func loop(snap: Dictionary, loop_id: String) -> Dictionary:
	var base := FlowModel.coolant(snap, loop_id)
	var sec := _dict(_dict(_dict(snap.get("ship", {})).get("coolant", {})).get(loop_id, {}))
	var comp := _dict(_dict(snap.get("components", {})).get(loop_id, {}))
	var heat := heat_of(float(comp.get("temp", AMBIENT)))
	var out := base.duplicate()
	out["leak"] = float(sec.get("leak_rate", 0.0)) > 0.0 and base["state"] != FlowModel.S_DEAD
	out["leak_rate"] = float(sec.get("leak_rate", 0.0))
	out["refilling"] = bool(sec.get("refilling", false))
	out["heat"] = heat
	out["stage"] = stage_of(heat)
	return out

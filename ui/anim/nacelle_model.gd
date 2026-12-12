class_name NacelleModel
extends RefCounted
## Phase 9 A6: the pure model of the nacelle, injector and warp field display. `view(snap, prev, opts)` reads `ship.nacelles` (shape,
## retune, port and stbd: attached, coils_ok, inj_hz, inj_open_ns, inj_alarm, injectors_closed, plasma_flow, coil_heat, wear) and
## `ship.propulsion.warp`; static, never throws, a valid still picture for `{}`. `opts` = {reduced, degraded}: reduced motion keeps the same
## facts without the sweep, degraded (PerfGuard latched) drops the sweep and the field ripples too.
## Values from the manual: 18 coils per nacelle (D-NAC-001), injector rate 30 to 50 Hz and open time 25 to 53 ns (D-NAC-002 to D-NAC-008).
## Tuning constants are ledger rows D-ANIM-042 to D-ANIM-046.

const SIDES := ["port", "stbd"]
const COILS := 18                    # D-NAC-001
const NS_FULL := 53.0                # longest safe open time, D-NAC-007: a tick of this width is the widest
const TICK_WINDOW_S := 0.1           # the tick axis covers this much time, so 50 Hz shows 5 ticks
const TICKS_MAX := 12
const CHEVRONS_MAX := 5              # plasma flow 1.0 shows this many chevrons
const HEAT_CAUTION := 0.6            # coil heat from here: double outline
const HEAT_ALARM := 0.85             # from here: dashed heavy outline
const COILS_FAILED := 9              # fewer working coils than this on an attached nacelle: failed
const FLOW_IDLE := 0.02
const WARP_MAX := 9.99               # the scale of the warp factor (Warp 10 is an asymptote, D-WARP-023)
const BUBBLE_MIN := 0.25             # field bubble radius share at the first warp step; grows to 1.0 at WARP_MAX

const ST_IDLE := "idle"
const ST_NORMAL := "normal"
const ST_STRESSED := "stressed"
const ST_FAILED := "failed"
const ST_LOST := "lost"


static func _dict(v: Variant) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}


## Phase 10: why warp is limited right now, from the propulsion section only: {kind, stress, purge_s, cap}. `kind` is "purge" (the
## emergency shutdown purges the plasma and warp is isolated), "throttled" (the computer holds warp at the sustainable maximum
## `cap`), "recovering" (the stress is falling since the last snapshot) or "none". Always a text and a shape on the display, never
## colour alone, and nothing here moves.
static func limit(snap: Dictionary, prev: Dictionary) -> Dictionary:
	var p := _dict(_dict(snap.get("ship", {})).get("propulsion", {}))
	var before := _dict(_dict(prev.get("ship", {})).get("propulsion", {}))
	var stress := float(p.get("warp_stress", 0.0))
	var kind := "none"
	if int(p.get("shutdown_left", 0)) > 0:
		kind = "purge"
	elif bool(p.get("throttled", false)):
		kind = "throttled"
	elif stress > 0.0 and before.has("warp_stress") and float(before["warp_stress"]) > stress:
		kind = "recovering"
	return {"kind": kind, "stress": stress, "purge_s": ceili(float(p.get("shutdown_left", 0)) * TICK_WINDOW_S), "cap": float(p.get("warp_sustained", 0.0))}


## The words for a `limit` (empty for "none").
static func limit_text(lim: Dictionary) -> String:
	match str(lim.get("kind", "none")):
		"purge":
			return "PLASMA PURGE %d S" % int(lim["purge_s"])
		"throttled":
			return "THROTTLED TO WARP %.1f" % float(lim["cap"])
		"recovering":
			return "RECOVERING, STRESS %d%%" % roundi(float(lim["stress"]) * 100.0)
	return ""


static func view(snap: Dictionary, prev: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var ship := _dict(snap.get("ship", {}))
	var nac := _dict(ship.get("nacelles", {}))
	var warp := maxf(0.0, float(_dict(ship.get("propulsion", {})).get("warp", 0.0)))
	var comps := _dict(snap.get("components", {}))
	var reduced := bool(opts.get("reduced", false))
	var degraded := bool(opts.get("degraded", false))
	var shape := str(nac.get("shape", "intact"))
	var retune := str(nac.get("retune", "none"))
	var sides := {}
	var all_idle := true
	var any_gone := false
	var any_failed := false
	var any_stress := false
	for side: String in SIDES:
		var n := _dict(nac.get(side, {}))
		var attached := bool(n.get("attached", true))
		var ok := clampi(int(n.get("coils_ok", COILS)), 0, COILS) if attached else 0
		var hz := maxf(0.0, float(n.get("inj_hz", 0.0)))
		var ns := maxf(0.0, float(n.get("inj_open_ns", 0.0)))
		var flow := clampf(float(n.get("plasma_flow", 0.0)), 0.0, 1.0)
		var heat := clampf(float(n.get("coil_heat", 0.0)), 0.0, 1.0)
		var alarm := bool(n.get("inj_alarm", false))
		var ticks := clampi(roundi(hz * TICK_WINDOW_S), 0, TICKS_MAX)
		var coils: Array = []
		for i in range(COILS):
			coils.append(i < ok)
		sides[side] = {
			"attached": attached, "coils": coils, "coils_ok": ok, "inj_hz": hz, "inj_open_ns": ns, "alarm": alarm,
			"closed": bool(n.get("injectors_closed", false)), "ticks": ticks,
			"tick_spacing": minf(1.0, 1.0 / (hz * TICK_WINDOW_S)) if hz > 0.0 else 0.0,
			"tick_width": clampf(ns / NS_FULL, 0.0, 1.0), "flow": flow, "chevrons": roundi(flow * CHEVRONS_MAX) if attached else 0,
			"heat": heat, "heat_style": "dashed" if heat >= HEAT_ALARM else ("double" if heat >= HEAT_CAUTION else "solid"),
			"wear": clampf(float(n.get("wear", 0.0)), 0.0, 1.0),
			"power": float(_dict(comps.get("warp_nacelle_" + side, {})).get("power", 0.0)),   # Phase 10: what the grid delivers to this nacelle
			"want": float(_dict(comps.get("warp_nacelle_" + side, {})).get("demand", 0.0)) * float(_dict(comps.get("warp_nacelle_" + side, {})).get("allocation", 1.0)),
			"outline": "solid" if attached else "dashed",
		}
		if attached:
			all_idle = all_idle and hz <= 0.0 and flow < FLOW_IDLE
			any_failed = any_failed or ok < COILS_FAILED or heat >= HEAT_ALARM
			any_stress = any_stress or ok < COILS or heat >= HEAT_CAUTION or alarm
		else:
			any_gone = true
	var torn := shape == "torn"
	var state := ST_NORMAL
	if torn or any_gone:
		state = ST_LOST
	elif any_failed:
		state = ST_FAILED
	elif any_stress or retune == "retuning" or shape == "altered":
		state = ST_STRESSED
	elif all_idle and warp <= 0.0:
		state = ST_IDLE
	var bubble := 0.0 if warp <= 0.0 else BUBBLE_MIN + (1.0 - BUBBLE_MIN) * minf(warp, WARP_MAX) / WARP_MAX
	return {
		"limit": limit(snap, prev),
		"state": state, "sides": sides, "shape": shape, "retune": retune, "warp": warp,
		"bubble": bubble, "bubble_style": "none" if warp <= 0.0 else ("dashed" if torn or any_gone else "solid"),
		"sweep": not reduced and not degraded and state != ST_IDLE and state != ST_LOST,
		"motion": not reduced, "degraded_view": degraded,
	}

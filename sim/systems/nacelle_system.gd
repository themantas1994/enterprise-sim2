class_name NacelleSystem
extends ShipSystem
## Warp nacelles (5.3): 18 field coils per nacelle fed by 18 injectors (D-NAC-001), injector firing frequency and open
## time by warp factor (D-NAC-002..008), coil heating and wear (game-sized, estimate, D-NAC-017), emergency separation of
## a nacelle with 10 latches (D-NAC-009, D-NAC-010, D-NAC-015).
## Loss of a nacelle (or the nacelles starved of power) while any hull holds warp tears the ship apart (D2, D-NAC-014):
## shape `torn`, ship destroyed with reason nacelle_loss_at_warp; also after separation. After saucer separation the
## controller retunes the field to the changed ship shape (D-NAC-014): shape `altered`, retune `retuning` then `done`;
## while it retunes the warp factor cannot be changed (PropulsionSystem.set_warp).
## Commands: nacelle_eject {target port|stbd}, nacelle_injector_set {target, value bool} (sublight only, D-NAC-016).
## Hooks for scenarios and tests: inject_fault(side, heat_per_tick), on_separation(), on_rejoin().

const SIDES := ["port", "stbd"]

var attached: Dictionary = {"port": true, "stbd": true}
var heat: Dictionary = {"port": 0.0, "stbd": 0.0}
var wear: Dictionary = {"port": 0.0, "stbd": 0.0}
var flow: Dictionary = {"port": 0.0, "stbd": 0.0}
var fault_rate: Dictionary = {"port": 0.0, "stbd": 0.0}
var closed: Dictionary = {"port": false, "stbd": false}
var shape: String = "intact"
var retune: String = "none"
var _retune_left: int = 0


func coil_id(side: String, n: int) -> String:
	return "nacelle_coil_%s_%02d" % [side, n]


func coils_ok(side: String) -> int:
	var n := 0
	for i in range(1, 19):
		if rt.alive(coil_id(side, i)):
			n += 1
	return n


func usable() -> bool:
	for side: String in SIDES:
		if not attached[side] or closed[side]:
			return false
	return true


func inject_fault(side: String, heat_per_tick: float) -> void:
	fault_rate[side] = heat_per_tick


func on_separation() -> void:
	shape = "altered"
	retune = "retuning"
	_retune_left = int(rt.tune("nacelles", "retune_ticks"))


func on_rejoin() -> void:
	shape = "intact" if attached["port"] and attached["stbd"] else "altered"
	retune = "none"


## Injector firing frequency (Hz) and open time (ns) at warp factor `w` (D-NAC-002..008): the band of the warp range, the
## position inside the band is an interpolation (estimate, D-NAC-017).
func injector(w: float) -> Dictionary:
	if w <= 0.0:
		return {"hz": 0.0, "ns": 0.0}
	var bands: Array = rt.tune("nacelles", "bands")
	var band: Dictionary = bands[bands.size() - 1]
	for b: Dictionary in bands:
		if w <= float(b["max_warp"]):
			band = b
			break
	var t := clampf((w - float(band["from"])) / maxf(0.001, float(band["to"]) - float(band["from"])), 0.0, 1.0)
	var tn := t
	if band.get("flat", false):
		tn = 1.0 - (1.0 - t) * (1.0 - t)  # the open time flattens towards the top of the band (D-NAC-008)
	return {
		"hz": lerpf(float(band["hz"][0]), float(band["hz"][1]), t),
		"ns": lerpf(float(band["ns"][0]), float(band["ns"][1]), tn),
	}


func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	if type != "nacelle_eject" and type != "nacelle_injector_set":
		return null
	var e := chk_str(cmd, "target", SIDES)
	if e != "":
		return no(e)
	var side: String = cmd["target"]
	if type == "nacelle_injector_set":
		var eb := chk_bool(cmd)
		if eb != "":
			return no(eb)
		if rt.propulsion.warp > 0.0 or rt.propulsion.warp_target > 0.0:
			return no("injectors can only be closed at sublight (D-NAC-016)")
		closed[side] = not cmd["value"]
		return ok()
	if not attached[side]:
		return no("the %s nacelle is already gone" % side)
	if not rt.alive("nacelle_latches_" + side):
		return no("the %s release latches are damaged" % side)
	if not rt.warp.eject_ready():
		return no("ejection power is below the needed level (D-NAC-009)")
	rt.event("nacelle_ejected", {"target": side})
	_lose(side, "ejected by emergency separation (D-NAC-009, D-NAC-015)")
	return ok()


func _lose(side: String, why: String) -> void:
	if not attached[side]:
		return
	attached[side] = false
	flow[side] = 0.0
	fault_rate[side] = 0.0  # a lost nacelle no longer heats
	rt.cmd({"type": "damage", "target": "warp_nacelle_" + side, "amount": 100.0})
	rt.event("nacelle_lost", {"target": side, "reason": why})
	if rt.propulsion.warp > 0.0 or rt.propulsion.warp_target > 0.0:
		shape = "torn"
		rt.destroy_ship("nacelle_loss_at_warp")  # D2, D-NAC-014: fatal while any hull holds warp
	elif shape != "torn":
		shape = "altered"


func update(_snap: Dictionary) -> void:
	if retune == "retuning":
		_retune_left -= 1
		if _retune_left <= 0:
			retune = "done"
	var w: float = rt.propulsion.warp
	var w_max := float(rt.tune("propulsion", "warp_max"))
	for side: String in SIDES:
		if not attached[side]:
			continue
		var cid := "warp_nacelle_" + side
		if not rt.alive(cid):
			_lose(side, "nacelle destroyed")
			continue
		var n := coils_ok(side)
		if n <= 0:
			_lose(side, "all coils lost")
			continue
		var f := 0.0
		if not closed[side]:
			f = clampf(w / w_max, 0.0, 1.0) * rt.pf(cid)
		flow[side] = f
		var coil_k := 18.0 / float(n)
		heat[side] = clampf(heat[side] + f * float(rt.tune("nacelles", "heat_gain")) * coil_k - heat[side] * float(rt.tune("nacelles", "heat_cool")) + fault_rate[side], 0.0, 1.5)
		wear[side] = minf(1.0, wear[side] + f * float(rt.tune("nacelles", "wear_per_tick")))
		if heat[side] >= 1.0:
			_lose(side, "coil overheating after plasma injection failure (D-NAC-015)")


func section() -> Dictionary:
	var out := {"shape": shape, "retune": retune}
	var inj: Dictionary = injector(rt.propulsion.warp)
	for side: String in SIDES:
		out[side] = {
			"attached": attached[side], "coils_ok": coils_ok(side) if attached[side] else 0,
			"inj_hz": inj["hz"] if attached[side] and not closed[side] else 0.0,
			"inj_open_ns": inj["ns"] if attached[side] and not closed[side] else 0.0,
			"inj_alarm": inj["ns"] > float(rt.tune("nacelles", "alarm_ns")),
			"injectors_closed": closed[side], "plasma_flow": flow[side], "coil_heat": minf(1.0, heat[side]), "wear": wear[side],
		}
	return out


func sections() -> Dictionary:
	return {"nacelles": section()}

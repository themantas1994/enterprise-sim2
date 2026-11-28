class_name ScenarioSaucerSeparationWarp
extends ScenarioBase
## Plasma injection failure in the port nacelle at warp 6 (D-NAC-014, D-NAC-015, D-SEP-011, D-SEP-012). The coils heat up;
## when the nacelle is lost while the ship is intact it tears apart (D2). The way out: crew the Battle Bridge, set the
## shields high, separate the saucer; the controller retunes to the altered shape and the saucer decays its warp field in
## about 2 minutes. Won when the saucer is back at sublight (decay finished) with an essential supply ratio of at least
## win_ratio and the shields at the high level. Lost when the ship is destroyed (nacelle loss at warp while docked, saucer
## breakup) or the time runs out.

var _rt: Variant = null


func prepare(data: Dictionary) -> void:
	for p: Dictionary in data["producers"]:
		if p["id"] == "impulse_saucer_1" or p["id"] == "impulse_saucer_2":
			p["state"] = "cold"


func setup(runtime: Variant) -> void:
	_rt = runtime
	id = "saucer_separation_warp"
	title = "Saucer separation at warp"
	brief = "The port nacelle is overheating at warp 6. Separate the saucer before it fails, with the shields and fields at high output."
	runtime.send({"type": "core_set_mode", "value": "warp"})
	runtime.propulsion.warp = float(runtime.tune("saucer_separation_warp", "warp"))
	runtime.propulsion.warp_target = runtime.propulsion.warp
	runtime.nacelles.inject_fault("port", float(runtime.tune("saucer_separation_warp", "fault_rate")))


func time_left() -> int:
	return maxi(0, int(_rt.tune("saucer_separation_warp", "time_limit")) - tick) if _rt != null else -1


func facts() -> Dictionary:
	if _rt == null:
		return {}
	return {
		"nacelle_heat": _rt.nacelles.heat["port"], "shape": _rt.nacelles.shape,
		"warp_decay_s": float(_rt.separation.decay_left) * Sim.DT, "saucer_ratio": _rt.separation.saucer_ratio(),
		"battle_crewed": _rt.separation.battle_crewed,
	}


func objectives() -> Array:
	return [
		{"id": "crew", "text": "Crew the Battle Bridge", "done": _rt != null and _rt.separation.battle_crewed},
		{"id": "separate", "text": "Separate the saucer", "done": _rt != null and _rt.separation.state == "separated"},
		{"id": "decay", "text": "Saucer back at sublight", "done": status == WON},
	]


func update(runtime: Variant) -> void:
	if runtime.destroyed:
		lose("ship destroyed: " + runtime.destroyed_reason)
		return
	var sep: SeparationSystem = runtime.separation
	if sep.state == "separated" and sep.decay_left <= 0 \
			and sep.saucer_ratio() >= float(runtime.tune("saucer_separation_warp", "win_ratio")) \
			and runtime.shields.alert_level >= float(runtime.tune("saucer_separation_warp", "shield_high")):
		win("saucer separated and back at sublight with SIF, IDF and shields at high output")
		return
	if tick >= int(runtime.tune("saucer_separation_warp", "time_limit")):
		lose("time ran out")

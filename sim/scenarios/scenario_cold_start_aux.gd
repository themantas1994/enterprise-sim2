class_name ScenarioColdStartAux
extends ScenarioBase
## Cold start from auxiliary power (D-WARP-011..013, D-WARP-032, D-EPS-001, D-IMP-010, D-MODE-023). The ship is dark: the
## warp core and the impulse reactors are cold and only the two auxiliary fusion generators run, on a small supply of
## auxiliary deuterium. The player runs the three start-up steps and brings the core online in warp mode, then reaches
## warp 1. Won at warp 1 with the core online. Lost when the auxiliary deuterium is gone before the core is online or the
## time runs out.

var _rt: Variant = null


func prepare(data: Dictionary) -> void:
	for p: Dictionary in data["producers"]:
		match p["id"]:
			"warp_core", "impulse_main", "impulse_saucer_1", "impulse_saucer_2":
				p["state"] = "cold"
			"aux_fusion_1", "aux_fusion_2":
				p["output"] = float(p["max_output"])


func setup(runtime: Variant) -> void:
	_rt = runtime
	id = "cold_start_aux"
	title = "Cold start from auxiliary power"
	brief = "The ship is dark. Use the auxiliary fusion generators to start the warp core in three steps and reach warp 1 before the auxiliary deuterium runs out."
	runtime.fuel.set_level(FuelSystem.AUX_TANK, float(runtime.tune("cold_start_aux", "aux_m3")))


func time_left() -> int:
	return maxi(0, int(_rt.tune("cold_start_aux", "time_limit")) - tick) if _rt != null else -1


func facts() -> Dictionary:
	if _rt == null:
		return {}
	return {
		"step": _rt.warp.step_number(), "chamber_k": _rt.warp.chamber_k,
		"aux_ok": _rt.fuel.levels[FuelSystem.AUX_TANK] > 0.0, "loads_mw": float(_rt.comp("warp_core_aux").get("power", 0.0)),
	}


func objectives() -> Array:
	var st: String = _rt.warp.stage_name() if _rt != null else ""
	return [
		{"id": "core_online", "text": "Bring the warp core online", "done": st == "online"},
		{"id": "warp_1", "text": "Reach warp 1", "done": status == WON},
	]


func update(runtime: Variant) -> void:
	if runtime.destroyed:
		lose("ship destroyed: " + runtime.destroyed_reason)
		return
	if runtime.warp.stage_name() == "online" and runtime.propulsion.warp >= 1.0:
		win("warp core online, warp 1 reached from auxiliary power")
		return
	if runtime.fuel.levels[FuelSystem.AUX_TANK] <= 0.0 and runtime.warp.stage_name() != "online":
		lose("auxiliary deuterium gone before the core was online")
		return
	if tick >= int(runtime.tune("cold_start_aux", "time_limit")):
		lose("time ran out")

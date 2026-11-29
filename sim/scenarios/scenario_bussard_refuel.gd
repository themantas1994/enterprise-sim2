class_name ScenarioBussardRefuel
extends ScenarioBase
## Emergency refuel with the Bussard ramscoop (D-BUSS-001..007, D-FUEL-020): the main deuterium tank is nearly empty and no
## tanker can arrive (D-BUSS-005). The scenario speeds the burn up (tuning burn_scale, estimate) so that the tank runs dry
## within the scenario time. The player runs the navigational deflector, switches the collectors on and goes to warp (the
## coils reverse there, D-BUSS-004). Won when the main tank reaches the target; lost when it is empty or time runs out.

var _rt: Variant = null


func setup(runtime: Variant) -> void:
	_rt = runtime
	id = "bussard_refuel"
	title = "Bussard emergency refuel"
	brief = "The main deuterium tank is almost empty and no tanker can reach the ship. Collect interstellar gas with the Bussard collectors."
	runtime.fuel.set_level(FuelSystem.MAIN, float(runtime.tune("bussard_refuel", "start_m3")))
	runtime.fuel.burn_scale = float(runtime.tune("bussard_refuel", "burn_scale"))
	runtime.send({"type": "core_set_mode", "value": "warp"})


func time_left() -> int:
	return maxi(0, int(_rt.tune("bussard_refuel", "time_limit")) - tick) if _rt != null else -1


func facts() -> Dictionary:
	if _rt == null:
		return {}
	return {
		"deuterium_main_m3": _rt.fuel.levels[FuelSystem.MAIN], "bussard_tank_m3": _rt.fuel.bussard_tank,
		"deflector_ok": _rt.deflector.gens_eff() >= 1, "bussard_on": _rt.fuel.bussard_on,
	}


func objectives() -> Array:
	return [{"id": "refuel", "text": "Fill the main deuterium tank to the target", "done": status == WON}]


func update(runtime: Variant) -> void:
	if runtime.destroyed:
		lose("ship destroyed: " + runtime.destroyed_reason)
		return
	var main: float = runtime.fuel.levels[FuelSystem.MAIN]
	if main >= float(runtime.tune("bussard_refuel", "target_m3")):
		win("main deuterium tank refuelled by the ramscoop")
	elif main <= 0.0:
		lose("the main deuterium tank is empty")
	elif tick >= int(runtime.tune("bussard_refuel", "time_limit")):
		lose("time ran out")

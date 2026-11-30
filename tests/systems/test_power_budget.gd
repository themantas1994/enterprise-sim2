extends GdUnitTestSuite
## Pins the power budget of the 1701-D (ADR 0006): supply capacity, wanted demand, headroom and the consumers shed in steady state, per mode, as
## measured by scripts/power_report.sh with the same procedure. A change to a generator rating, a demand or a mode profile fails here, so later tuning
## cannot move the margins silently: update the pinned numbers and ADR 0006 together, and only with Paulo's approval for an estimate (D3).
## Also pins the manual-given loads the audit found to MATCH (D-SHLD-011, D-SHLD-015, D-NAVD-006).

const H := preload("res://tests/systems/ship_helpers.gd")
const TOL := 0.6   # MW; the pinned values are the report's, printed to 0.1


static func measure(rt: ShipRuntime) -> Dictionary:
	var comps: Dictionary = rt.snapshot()["components"]
	var sim_comps: Dictionary = rt.sim._comps
	var cap := 0.0
	for id: String in sim_comps:
		var c: Dictionary = sim_comps[id]
		if c["kind"] == "producer":
			cap += PowerSolver.producer_capacity(c)
	var demand := 0.0
	var delivered := 0.0
	var shed: Array = []
	for id: String in comps:
		var c: Dictionary = comps[id]
		if c["kind"] != "consumer":
			continue
		var want: float = float(c["demand"]) * float(c["allocation"])
		demand += want
		delivered += float(c["power"])
		if want > 1e-6 and float(c["power"]) < want - 1e-6:
			shed.append(id)
	shed.sort()
	return {"cap": cap, "demand": demand, "delivered": delivered, "shed": shed, "headroom": cap - delivered}


## The report's procedure: mode, 600 ticks, core switched to warp mode (and its setpoint if given), 300 ticks, warp order, 1200 ticks.
func _case(mode: String, warp: float, core_mw: float) -> Dictionary:
	var rt := H.make(1)
	rt.send({"type": "set_mode", "value": mode})
	H.run(rt, 600)
	rt.send({"type": "core_set_mode", "value": "warp"})
	if core_mw > 0.0:
		rt.send({"type": "set_output", "target": "warp_core", "value": core_mw})
	H.run(rt, 300)
	rt.send({"type": "set_warp", "value": warp})
	H.run(rt, 1200)
	var m := measure(rt)
	m["warp"] = float(rt.snapshot()["ship"]["propulsion"]["warp"])
	rt.dispose()
	return m


func _pin(m: Dictionary, cap: float, demand: float, shed: Array) -> void:
	assert_float(m["cap"]).is_equal_approx(cap, TOL)
	assert_float(m["demand"]).is_equal_approx(demand, TOL)
	assert_float(m["headroom"]).is_equal_approx(m["cap"] - m["delivered"], 1e-6)
	assert_array(m["shed"]).is_equal(shed)


func test_cruise_warp_6_has_margin_and_sheds_nothing() -> void:
	var m := _case("cruise", 6.0, -1.0)
	assert_float(m["warp"]).is_equal_approx(6.0, 0.05)
	_pin(m, 4060.0, 2977.4, [])
	assert_float(m["headroom"]).is_equal_approx(1082.6, TOL)   # 26.7 percent of the capacity


func test_cruise_warp_1_margin() -> void:
	var m := _case("cruise", 1.0, -1.0)
	assert_float(m["warp"]).is_equal_approx(1.0, 0.05)
	_pin(m, 3185.0, 2033.2, [])


func test_yellow_alert_at_the_preset_core_no_longer_sheds_and_can_enter_warp() -> void:
	# ADR 0006: the finding behind "underpowered" (Yellow shed six consumers at the preset core and had no warp) is resolved by
	# the hot-standby rule for SIF and IDF (D-SIF-021, D-IDF-018): about 586 MW less demand. The margin is still thin (9 percent).
	var m := _case("yellow_alert", 1.0, -1.0)
	assert_float(m["warp"]).is_equal_approx(1.0, 0.05)
	_pin(m, 2670.0, 2427.8, [])
	assert_float(m["headroom"]).is_equal_approx(242.2, TOL)


func test_yellow_alert_with_the_rated_core_has_margin() -> void:
	var m := _case("yellow_alert", 1.0, 4000.0)
	assert_float(m["warp"]).is_equal_approx(1.0, 0.05)
	_pin(m, 3920.0, 2427.8, [])


func test_red_alert_warp_6_with_the_rated_core_sheds_nothing_but_has_little_margin() -> void:
	var m := _case("red_alert", 6.0, 4000.0)
	assert_float(m["warp"]).is_equal_approx(6.0, 0.05)
	_pin(m, 4720.0, 4558.9, [])
	assert_float(m["headroom"]).is_equal_approx(161.1, TOL)   # 3.4 percent; before the hot-standby rule the nav deflector was shed


func test_reduced_power_budget() -> void:
	var m := _case("reduced_power", 1.0, -1.0)
	_pin(m, 1100.0, 795.6, [])   # 767 plus the communications 28.6 (0.2 x 143, D-COMM-003)


func test_cruise_loads_the_manual_gives_match() -> void:
	var rt := H.make(1)
	H.run(rt, 300)
	var c: Dictionary = rt.snapshot()["components"]
	assert_float(H.demand(rt, "shield")).is_equal_approx(1152.0, 1e-6)   # D-SHLD-011
	assert_float(float(c["nav_deflector"]["demand"])).is_equal_approx(27.0, 1e-6)   # D-NAVD-006
	assert_float(H.demand(rt, "sif")).is_equal_approx(480.0, 1e-6)   # 2 hulls x 1 generator x 20 x 12 MW (D-SIF-013)
	assert_float(H.demand(rt, "idf")).is_equal_approx(24.0, 1e-6)   # 2 hulls x 2 generators x 12 x 0.5 MW (D-IDF-014)
	rt.dispose()


func test_red_alert_shields_reach_the_manual_continuous_load_at_full_level() -> void:
	var rt := H.make(1)
	assert_bool(H.accepted(rt, {"type": "set_alert", "value": "red"})).is_true()
	assert_bool(H.accepted(rt, {"type": "shield_set_level", "value": 1.0})).is_true()
	H.run(rt, 400)
	assert_float(H.demand(rt, "shield")).is_equal_approx(2688.0, 1.0)   # 7 generators x 384 MW (D-SHLD-014, D-SHLD-015)
	rt.dispose()


func test_impulse_main_maximum_is_115_percent_of_rated() -> void:
	# D-IMP-015: no impulse engine above 115 percent of its rating (manual 6.3, book p79)
	var rt := H.make(1)
	var d: Dictionary = rt.def("impulse_main")
	assert_float(float(d["max_output"])).is_equal_approx(1.15 * float(d["rated"]), 1e-6)
	assert_float(float(d["max_output"])).is_equal(1380.0)
	rt.dispose()

extends GdUnitTestSuite
## cold_start_aux: the ship is dark on two auxiliary fusion generators; start the core in three steps and reach warp 1
## (D-WARP-011..013, D-WARP-032, D-EPS-001, D-IMP-010).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(74)
	assert_bool(_rt.start_scenario("cold_start_aux")).is_true()


func after_test() -> void:
	_rt.dispose()


func test_starts_dark_on_auxiliary_power() -> void:
	H.run(_rt, 20)
	assert_str(H.comp(_rt, "warp_core")["state"]).is_equal("cold")
	assert_str(H.comp(_rt, "impulse_main")["state"]).is_equal("cold")
	assert_float(H.comp(_rt, "aux_fusion_1")["power"]).is_greater(50.0)
	assert_str(H.comp(_rt, "life_support")["state"]).is_equal("ok")
	assert_str(H.comp(_rt, "warp_core_aux")["state"]).is_equal("ok")
	assert_bool(H.scenario(_rt)["facts"]["aux_ok"]).is_true()
	assert_int(H.scenario(_rt)["facts"]["step"]).is_equal(0)
	assert_str(H.scenario(_rt)["status"]).is_equal("running")


func _win_sequence() -> void:
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "reactor_start", "target": "warp_core"})).is_true()  # step 1
	H.run_until(_rt, func() -> bool: return _rt.warp.stage == "heated", 400)
	assert_int(H.scenario(_rt)["facts"]["step"]).is_equal(1)
	assert_bool(H.accepted(_rt, {"type": "core_inject"})).is_true()  # step 2
	H.run_until(_rt, func() -> bool: return _rt.warp.stage == "idle", 400)
	assert_bool(H.accepted(_rt, {"type": "core_pressurize"})).is_true()  # step 3
	H.run_until(_rt, func() -> bool: return H.comp(_rt, "warp_core")["state"] == "standby", 600)
	assert_bool(H.accepted(_rt, {"type": "reactor_online", "target": "warp_core"})).is_true()
	H.run(_rt, 20)
	assert_bool(H.accepted(_rt, {"type": "core_set_mode", "value": "warp"})).is_true()
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 1.0})).is_true()


func test_win_by_the_three_start_up_steps_and_warp_1() -> void:
	_win_sequence()
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 600)
	assert_int(n).is_less(600)
	assert_str(H.scenario(_rt)["status"]).is_equal("won")
	assert_float(_rt.snapshot()["ship"]["propulsion"]["warp"]).is_greater_equal(1.0)


func test_lose_by_doing_nothing_the_auxiliary_deuterium_runs_out() -> void:
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 2400)
	assert_int(n).is_less(2400)
	assert_str(H.scenario(_rt)["status"]).is_equal("lost")
	assert_str(H.scenario(_rt)["reason"]).contains("auxiliary")


func test_lose_when_the_start_stalls_without_auxiliary_power_for_the_core() -> void:
	H.run(_rt, 5)
	_rt.send({"type": "reactor_start", "target": "warp_core"})
	_rt.send({"type": "cut_conduit", "target": "ld_warp_core_aux"})
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 2400)
	assert_int(n).is_less(2400)
	assert_str(H.scenario(_rt)["status"]).is_equal("lost")


func test_same_seed_same_run() -> void:
	var b := H.make(74)
	b.start_scenario("cold_start_aux")
	for rt: ShipRuntime in [_rt, b]:
		H.run(rt, 5)
		rt.send({"type": "reactor_start", "target": "warp_core"})
		H.run(rt, 300)
	assert_str(H.fingerprint(_rt)).is_equal(H.fingerprint(b))
	b.dispose()

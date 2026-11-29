extends GdUnitTestSuite
## bussard_refuel: the main deuterium tank is nearly empty and no tanker can come; the ramscoop needs the navigational
## deflector (D-BUSS-001..007, D-FUEL-020).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(75)
	assert_bool(_rt.start_scenario("bussard_refuel")).is_true()


func after_test() -> void:
	_rt.dispose()


func _sc() -> Dictionary:
	return _rt.snapshot()["ship"]["scenario"]


func test_starts_with_a_nearly_empty_main_tank() -> void:
	H.run(_rt, 10)
	var f: Dictionary = _sc()["facts"]
	assert_float(f["deuterium_main_m3"]).is_between(100.0, 120.0)
	assert_bool(f["deflector_ok"]).is_true()
	assert_bool(f["bussard_on"]).is_false()
	assert_float(_rt.snapshot()["ship"]["fuel"]["burn_m3h"]).is_greater(100.0)  # the scenario burns fast


func test_win_by_collecting_at_warp() -> void:
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 4.0})).is_true()
	assert_bool(H.accepted(_rt, {"type": "bussard_set", "value": true})).is_true()
	var n := H.run_until(_rt, func() -> bool: return _sc()["status"] != "running", 3000)
	assert_int(n).is_less(3000)
	assert_str(_sc()["status"]).is_equal("won")
	assert_float(_sc()["facts"]["deuterium_main_m3"]).is_greater_equal(300.0)


func test_lose_without_the_deflector_the_tank_runs_dry() -> void:
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "deflector_set", "gens": 0})).is_true()
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "bussard_set", "value": true})).is_false()
	var n := H.run_until(_rt, func() -> bool: return _sc()["status"] != "running", 3000)
	assert_int(n).is_less(3000)
	assert_str(_sc()["status"]).is_equal("lost")
	assert_str(_sc()["reason"]).contains("empty")


func test_same_seed_same_run() -> void:
	var b := H.make(75)
	b.start_scenario("bussard_refuel")
	for rt: ShipRuntime in [_rt, b]:
		H.run(rt, 5)
		rt.send({"type": "set_warp", "value": 4.0})
		rt.send({"type": "bussard_set", "value": true})
		H.run(rt, 400)
	assert_str(H.fingerprint(_rt)).is_equal(H.fingerprint(b))
	b.dispose()

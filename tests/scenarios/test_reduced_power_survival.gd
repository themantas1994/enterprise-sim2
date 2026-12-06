extends GdUnitTestSuite
## reduced_power_survival: the core is down, the impulse engine alone cannot carry the full ship; go to Reduced Power
## (D-MODE-011..014, D-MODE-025..027, D-OPS-001).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(76)
	assert_bool(_rt.start_scenario("reduced_power_survival")).is_true()


func after_test() -> void:
	_rt.dispose()


func test_starts_with_a_cold_core_and_too_little_supply() -> void:
	H.run(_rt, 30)
	assert_str(H.comp(_rt, "warp_core")["state"]).is_equal("cold")
	var f: Dictionary = H.scenario(_rt)["facts"]
	assert_bool(f["core_on"]).is_false()
	assert_float(f["supply_ratio"]).is_less(0.98)
	assert_str(H.scenario(_rt)["status"]).is_equal("running")


func test_win_by_going_to_reduced_power() -> void:
	H.run(_rt, 10)
	assert_bool(H.accepted(_rt, {"type": "set_mode", "value": "reduced_power"})).is_true()
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 1500)
	assert_int(n).is_less(1500)
	assert_str(H.scenario(_rt)["status"]).is_equal("won")
	assert_float(H.scenario(_rt)["facts"]["supply_ratio"]).is_greater_equal(0.98)
	assert_float(H.scenario(_rt)["facts"]["env_pct"]).is_between(45.0, 55.0)  # D-MODE-025


func test_lose_by_staying_at_full_load() -> void:
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 1500)
	assert_int(n).is_less(1500)
	assert_str(H.scenario(_rt)["status"]).is_equal("lost")
	assert_str(H.scenario(_rt)["reason"]).contains("collapsed")


func test_same_seed_same_run() -> void:
	var b := H.make(76)
	b.start_scenario("reduced_power_survival")
	for rt: ShipRuntime in [_rt, b]:
		H.run(rt, 10)
		rt.send({"type": "set_mode", "value": "reduced_power"})
		H.run(rt, 300)
	assert_str(H.fingerprint(_rt)).is_equal(H.fingerprint(b))
	b.dispose()

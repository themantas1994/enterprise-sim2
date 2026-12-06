extends GdUnitTestSuite
## Failures follow the power a part really gets: no impulse thrust without drive power (the speed holds), a starved
## or unallocated nacelle ends warp, and the deflector protection is measured against what the speed needs.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(21)
	H.run(_rt, 5)


func after_test() -> void:
	_rt.dispose()


func _prop() -> Dictionary:
	return _rt.snapshot()["ship"]["propulsion"]


func _defl() -> Dictionary:
	return _rt.snapshot()["ship"]["deflector"]


func _warp_to(w: float) -> void:
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_output", "target": "warp_core", "value": 5000})
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": w})).is_true()
	H.run(_rt, int(w / 0.05) + 60)


func _downwarp_events() -> Array:
	return _rt.snapshot()["ship"]["events"].filter(func(e: Dictionary) -> bool: return e["type"] == "downwarp")


# --- impulse ------------------------------------------------------------------------------------------

func test_impulse_accelerates_with_a_fed_drive() -> void:
	assert_bool(H.accepted(_rt, {"type": "set_impulse", "value": 0.5})).is_true()
	H.run(_rt, 60)
	assert_float(_prop()["impulse"]).is_equal_approx(0.5, 0.001)
	assert_float(_prop()["speed_c"]).is_greater(0.1)


func test_a_cut_impulse_feed_gives_no_thrust() -> void:
	_rt.send({"type": "cut_conduit", "target": "ld_impulse_drive"})
	H.run(_rt, 3)
	assert_float(H.comp(_rt, "impulse_drive")["power"]).is_equal(0.0)
	assert_bool(H.accepted(_rt, {"type": "set_impulse", "value": 1.0})).is_true()
	H.run(_rt, 200)
	assert_float(_prop()["impulse"]).is_equal(0.0)
	assert_float(_prop()["speed_c"]).is_equal(0.0)


func test_losing_the_feed_at_speed_holds_the_speed_and_restoring_it_resumes() -> void:
	_rt.send({"type": "set_impulse", "value": 0.5})
	H.run(_rt, 80)
	_rt.send({"type": "cut_conduit", "target": "ld_impulse_drive"})
	H.run(_rt, 5)
	_rt.send({"type": "set_impulse", "value": 0.0})   # no thrust to slow down either: inertia
	H.run(_rt, 100)
	assert_float(_prop()["impulse"]).is_equal_approx(0.5, 0.001)
	_rt.send({"type": "restore_conduit", "target": "ld_impulse_drive"})
	H.run(_rt, 100)
	assert_float(_prop()["impulse"]).is_equal(0.0)


# --- nacelles -----------------------------------------------------------------------------------------

func test_healthy_warp_reports_full_nacelle_power_and_stays_up() -> void:
	_warp_to(5.0)
	assert_float(_prop()["warp"]).is_equal_approx(5.0, 0.01)
	assert_float(_prop()["nacelle_power"]).is_equal_approx(1.0, 0.001)
	assert_array(_downwarp_events()).is_empty()


func test_zero_allocation_on_a_nacelle_ends_warp_and_reports_no_power() -> void:
	_warp_to(5.0)
	_rt.send({"type": "set_allocation", "target": "warp_nacelle_port", "value": 0.0})
	H.run(_rt, 10)
	assert_float(_prop()["warp"]).is_equal(0.0)
	assert_float(_prop()["nacelle_power"]).is_less_equal(0.5)   # one of two nacelles gets nothing: no longer "full power"


func test_a_severed_nacelle_feed_ends_warp() -> void:
	_warp_to(5.0)
	_rt.send({"type": "cut_conduit", "target": "ld_warp_nacelle_port"})
	H.run(_rt, 10)
	assert_float(_prop()["warp"]).is_equal(0.0)
	assert_float(_prop()["nacelle_power"]).is_less_equal(0.5)


# --- deflector ----------------------------------------------------------------------------------------

func test_healthy_deflector_protects_fully_at_warp() -> void:
	_warp_to(5.0)
	assert_float(_defl()["protection"]).is_equal_approx(1.0, 0.001)
	assert_float(_prop()["warp_stress"]).is_equal(0.0)


func test_losing_every_deflector_generator_at_warp_leaves_no_protection_and_builds_stress() -> void:
	_warp_to(5.0)
	for id: String in DeflectorSystem.GENS:
		_rt.send_debug({"type": "damage", "target": id, "amount": 100})
	H.run(_rt, 20)
	assert_float(_defl()["mw"]).is_equal(0.0)
	assert_float(_defl()["protection"]).is_equal(0.0)
	assert_float(_prop()["warp_stress"]).is_greater(0.0)
	assert_str(_prop()["stress_cause"]).is_equal("deflector")


func test_fewer_generators_than_required_give_a_partial_share_that_recovers_after_repair() -> void:
	_warp_to(9.4)   # needs all three generators (D-NAVD-011)
	assert_float(_defl()["protection"]).is_equal_approx(1.0, 0.001)
	_rt.send_debug({"type": "damage", "target": "navdef_gen_3", "amount": 100})
	H.run(_rt, 10)
	assert_float(_defl()["protection"]).is_equal_approx(2.0 / 3.0, 0.01)
	assert_str(_prop()["stress_cause"]).is_equal("deflector")
	_rt.send_debug({"type": "repair", "target": "navdef_gen_3", "amount": 100})
	H.run(_rt, 10)
	assert_float(_defl()["protection"]).is_equal_approx(1.0, 0.001)


func test_a_switched_off_deflector_at_rest_is_not_a_failure() -> void:
	assert_bool(H.accepted(_rt, {"type": "deflector_set", "gens": 0})).is_true()
	H.run(_rt, 5)
	assert_float(_defl()["protection"]).is_equal(1.0)

extends GdUnitTestSuite
## Warp stress and overdrive (D-OVRD-001..006): a deflector that gets less than its demand at warp, and warp above the rated
## maximum 9.6, build stress; a failed field drops warp, damages the nacelles and keeps warp locked until they are repaired.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func after_test() -> void:
	if _rt != null:
		_rt.dispose()
		_rt = null


func _p() -> Dictionary:
	return _rt.snapshot()["ship"]["propulsion"]


func _to_warp(w: float, od: bool = false) -> void:
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_output", "target": "warp_core", "value": 5000})
	if od:
		_arm_overdrive()
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": w})).is_true()
	H.run(_rt, int(w / 0.05) + 60)


## Overdrive needs the power: the nacelles must outrank the shields and the deflector, or the grid starves them (pf below half collapses warp).
func _arm_overdrive() -> void:
	assert_bool(H.accepted(_rt, {"type": "warp_overdrive_set", "value": true})).is_true()
	for side: String in ["port", "stbd"]:
		_rt.send({"type": "set_priority", "target": "warp_nacelle_" + side, "value": 1})


func test_warp_above_the_rated_maximum_needs_the_overdrive() -> void:
	_rt = H.make()
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_output", "target": "warp_core", "value": 5000})
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 9.6})).is_true()
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 9.7})).is_false()
	assert_bool(H.accepted(_rt, {"type": "warp_overdrive_set", "value": "yes"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "warp_overdrive_set", "value": true})).is_true()
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 9.975})).is_true()
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 9.98})).is_false()
	assert_bool(H.accepted(_rt, {"type": "warp_overdrive_set", "value": false})).is_true()
	assert_float(_p()["warp_target"]).is_equal(9.6)  # safing the overdrive takes the target back to the rated maximum


func test_overdrive_builds_stress_and_a_full_deflector_does_not() -> void:
	_rt = H.make()
	_to_warp(9.4)
	H.run(_rt, 300)
	assert_float(_p()["warp_stress"]).is_equal(0.0)
	assert_str(_p()["stress_cause"]).is_equal("none")
	_arm_overdrive()
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 9.975})).is_true()
	H.run(_rt, 200)
	var s1: float = _p()["warp_stress"]
	assert_float(_p()["warp"]).is_equal_approx(9.975, 0.001)
	# the nacelles outrank the deflector on the grid, so a starved deflector adds its own stress on top (cause "both")
	assert_array(["overdrive", "both"]).contains([_p()["stress_cause"]])
	assert_float(s1).is_greater(0.0)
	H.run(_rt, 200)
	assert_float(_p()["warp_stress"]).is_greater(s1 + 0.05)
	assert_float(_p()["warp"]).is_equal_approx(9.975, 0.001)  # the grid carries overdrive: it does not collapse by itself


func test_a_low_deflector_allocation_at_warp_builds_stress() -> void:
	_rt = H.make()
	_to_warp(9.4)
	_rt.send({"type": "set_allocation", "target": "nav_deflector", "value": 0.8})
	H.run(_rt, 100)
	assert_float(_rt.snapshot()["ship"]["deflector"]["protection"]).is_equal_approx(0.8, 0.01)
	var before: float = _p()["warp_stress"]
	H.run(_rt, 600)
	assert_str(_p()["stress_cause"]).is_equal("deflector")
	assert_float(_p()["warp_stress"]).is_greater(before + 0.05)
	# full allocation again: the stress cools
	_rt.send({"type": "set_allocation", "target": "nav_deflector", "value": 1.0})
	H.run(_rt, 100)
	var peak: float = _p()["warp_stress"]
	H.run(_rt, 500)
	assert_float(_p()["warp_stress"]).is_less(peak)


func test_stress_cools_at_a_standstill() -> void:
	_rt = H.make()
	H.run(_rt, 5)
	_rt.propulsion.stress = 0.4
	H.run(_rt, 600)
	assert_float(_p()["warp_stress"]).is_less(0.25)


func test_a_failed_field_drops_warp_and_locks_it_until_repaired() -> void:
	_rt = H.make()
	_to_warp(9.7, true)
	_rt.propulsion.stress = 0.9999
	H.run(_rt, 30)
	assert_float(_p()["warp"]).is_equal(0.0)
	assert_float(_p()["warp_target"]).is_equal(0.0)
	assert_float(_p()["warp_stress"]).is_less(0.6)
	var lost := 0
	for side: String in ["port", "stbd"]:
		var n: Dictionary = H.comp(_rt, "warp_nacelle_" + side)
		assert_float(n["integrity"]).is_between(39.9, 60.1)
		for i in range(1, 19):
			if H.comp(_rt, "nacelle_coil_%s_%02d" % [side, i])["integrity"] <= 0.0:
				lost += 1
	assert_int(lost).is_greater_equal(6)
	var kinds: Array = []
	for e: Dictionary in _rt.log_entries:
		kinds.append(e["kind"])
	assert_bool(kinds.has("warp_field_failure")).is_true()
	assert_bool(_rt.alive("warp_nacelle_port") and _rt.alive("warp_nacelle_stbd")).is_true()
	var r: Dictionary = _rt.send({"type": "set_warp", "value": 3.0})
	assert_bool(r["accepted"]).is_false()
	assert_str(r["reason"]).contains("repair")
	for side: String in ["port", "stbd"]:
		_rt.send_debug({"type": "repair", "target": "warp_nacelle_" + side})
	H.run(_rt, 3)
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 3.0})).is_true()


func test_coils_can_fail_at_random_when_stress_is_high() -> void:
	_rt = H.make()
	_to_warp(9.4)
	var lost := 0
	for k in 600:
		_rt.propulsion.stress = 0.95
		_rt.step()
		lost = 0
		for i in range(1, 19):
			for side: String in ["port", "stbd"]:
				if H.comp(_rt, "nacelle_coil_%s_%02d" % [side, i])["integrity"] <= 0.0:
					lost += 1
		if lost > 0:
			break
	assert_int(lost).is_greater(0)
	assert_float(_p()["warp"]).is_greater(9.0)  # a lost coil alone does not end the warp


func test_nothing_changes_below_the_overdrive_with_a_full_deflector() -> void:
	_rt = H.make()
	_to_warp(9.2)
	H.run(_rt, 1000)
	assert_float(_p()["warp_stress"]).is_equal(0.0)
	assert_bool(_p()["overdrive"]).is_false()

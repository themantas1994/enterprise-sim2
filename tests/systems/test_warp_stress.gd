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
	H.run(_rt, 150)
	var s1: float = _p()["warp_stress"]
	assert_float(_p()["warp"]).is_equal_approx(9.975, 0.001)
	# the nacelles outrank the deflector on the grid, so a starved deflector adds its own stress on top (cause "both")
	assert_array(["overdrive", "both"]).contains([_p()["stress_cause"]])
	assert_float(s1).is_greater(0.0)
	H.run(_rt, 150)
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


func _kinds() -> Array:
	var out: Array = []
	for e: Dictionary in _rt.log_entries:
		out.append(e["kind"])
	return out


func test_a_failed_field_under_override_drops_warp_and_locks_it_until_repaired() -> void:
	_rt = H.make()
	_to_warp(9.7, true)
	assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": true})).is_true()
	_rt.propulsion.stress = 0.9999
	H.run(_rt, 30)
	assert_float(_p()["warp"]).is_equal(0.0)
	assert_float(_p()["warp_target"]).is_equal(0.0)
	assert_float(_p()["warp_stress"]).is_less(0.6)
	assert_bool(_p()["override"]).is_false()  # the override ends with the warp
	assert_str(_p()["last_failure"]["mode"]).is_not_empty()
	assert_bool(_kinds().has("warp_field_failure")).is_true()
	assert_bool(_rt.alive("warp_nacelle_port") and _rt.alive("warp_nacelle_stbd")).is_true()  # a nacelle is never lost this way
	assert_str(_rt.propulsion.weakest_part()).is_not_empty()
	var r: Dictionary = _rt.send({"type": "set_warp", "value": 3.0})
	assert_bool(r["accepted"]).is_false()
	assert_str(r["reason"]).contains("repair")
	for id: String in _p()["last_failure"]["parts"]:
		_rt.send_debug({"type": "repair", "target": id})
	H.run(_rt, 3)
	assert_str(_rt.propulsion.weakest_part()).is_equal("")
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 3.0})).is_true()


func test_every_failure_mode_damages_its_own_parts_and_needs_repair() -> void:
	var damaged := {}
	for mode: String in PropulsionSystem.FAIL_MODES:
		_rt = H.make()
		_to_warp(9.4)
		_rt.propulsion.field_failure(mode)
		H.run(_rt, 3)
		var lf: Dictionary = _p()["last_failure"]
		assert_str(lf["mode"]).is_equal(mode)
		assert_float(_p()["warp"]).is_equal(0.0)
		assert_array(lf["parts"]).is_not_empty()
		for id: String in lf["parts"]:
			assert_float(H.comp(_rt, id)["integrity"]).override_failure_message("%s not damaged by %s" % [id, mode]).is_less(100.0)
		damaged[mode] = lf["parts"].duplicate()
		assert_str(_rt.propulsion.weakest_part()).override_failure_message(mode + " must lock warp").is_not_empty()
		assert_bool(_rt.send({"type": "set_warp", "value": 3.0})["accepted"]).is_false()
		for id: String in lf["parts"]:
			_rt.send_debug({"type": "repair", "target": id})
		H.run(_rt, 3)
		assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 3.0})).override_failure_message(mode + " repaired must allow warp").is_true()
		_rt.dispose()
		_rt = null
	assert_array(damaged["injector_timing"]).has_size(3)
	assert_bool(str(damaged["injector_timing"][0]).begins_with("warp_injector_")).is_true()
	assert_bool(str(damaged["conduit_damage"][0]).begins_with("ld_warp_nacelle_")).is_true()
	assert_array(damaged["coil_instability"]).contains(["warp_nacelle_port", "warp_nacelle_stbd"])
	assert_array(damaged["field_control"]).contains_exactly(["warp_dilithium_frame", "warp_constrictor_upper", "warp_constrictor_lower"])


func test_part_faults_happen_at_random_when_stress_is_high() -> void:
	_rt = H.make()
	_to_warp(9.4)
	assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": true})).is_true()  # no throttleback: the stress stays where it is put
	var hit := false
	for k in 3000:
		_rt.propulsion.stress = 0.9
		_rt.step()
		if _kinds().has("warp_fault"):
			hit = true
			break
	assert_bool(hit).is_true()
	assert_float(_p()["warp"]).is_greater(9.0)  # a single fault does not end the warp


func test_nothing_changes_below_the_overdrive_with_a_full_deflector() -> void:
	_rt = H.make()
	_to_warp(9.2)
	H.run(_rt, 1000)
	assert_float(_p()["warp_stress"]).is_equal(0.0)
	assert_bool(_p()["overdrive"]).is_false()


# --- the computer's protection steps, the override, the knee and containment (D-OVRD-007 to 010) ---------------------

func test_the_computer_throttles_warp_back_and_refuses_the_speed_until_the_stress_falls() -> void:
	_rt = H.make()
	_to_warp(9.4)
	_arm_overdrive()
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 9.9})).is_true()
	H.run(_rt, 40)
	_rt.propulsion.stress = 0.85
	H.run(_rt, 3)
	assert_float(_p()["warp_target"]).is_equal_approx(9.2, 0.001)
	assert_bool(_p()["throttled"]).is_true()
	assert_bool(_kinds().has("warp_throttleback")).is_true()
	var r: Dictionary = _rt.send({"type": "set_warp", "value": 9.9})
	assert_bool(r["accepted"]).is_false()
	assert_str(r["reason"]).contains("computer")
	H.run(_rt, 400)
	assert_float(_p()["warp"]).is_equal_approx(9.2, 0.001)  # it holds the sustainable maximum


func test_the_computer_isolates_propulsion_at_the_limit_without_damage() -> void:
	_rt = H.make()
	_to_warp(9.4)
	_rt.propulsion.stress = 0.96
	H.run(_rt, 3)
	assert_float(_p()["warp"]).is_equal(0.0)
	assert_int(_p()["shutdown_left"]).is_greater(250)
	assert_bool(_kinds().has("warp_emergency_shutdown")).is_true()
	assert_str(_rt.propulsion.weakest_part()).is_equal("")  # an emergency shutdown damages nothing
	assert_float(_p()["warp_stress"]).is_equal_approx(0.8, 0.01)
	var r: Dictionary = _rt.send({"type": "set_warp", "value": 3.0})
	assert_bool(r["accepted"]).is_false()
	assert_str(r["reason"]).contains("purged")
	H.run(_rt, 310)
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 3.0})).is_true()


func test_the_override_needs_warp_and_switches_the_protection_off() -> void:
	_rt = H.make()
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": true})).is_false()
	assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": "yes"})).is_false()
	_to_warp(9.4)
	_arm_overdrive()
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 9.9})).is_true()
	H.run(_rt, 40)
	assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": true})).is_true()
	_rt.propulsion.stress = 0.9
	H.run(_rt, 3)
	assert_float(_p()["warp_target"]).is_equal_approx(9.9, 0.001)  # no throttleback
	_rt.propulsion.stress = 0.97
	H.run(_rt, 3)
	assert_float(_p()["warp"]).is_greater(9.0)  # no shutdown either
	assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": false})).is_true()
	H.run(_rt, 3)
	assert_float(_p()["warp"]).is_equal(0.0)  # protections back on at 97 percent: shutdown


func test_the_override_multiplies_the_stress_gain() -> void:
	var gain := {}
	for ov: bool in [false, true]:
		_rt = H.make()
		_to_warp(9.4)
		_arm_overdrive()
		_rt.send({"type": "set_warp", "value": 9.9})
		H.run(_rt, 80)
		if ov:
			assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": true})).is_true()
		var before: float = _p()["warp_stress"]
		H.run(_rt, 40)
		gain[ov] = float(_p()["warp_stress"]) - before
		_rt.dispose()
		_rt = null
	assert_float(gain[true] / gain[false]).is_equal_approx(1.5, 0.1)


func test_the_overdrive_gain_steepens_above_the_farpoint_speed() -> void:
	_rt = H.make()
	var p := _rt.propulsion
	assert_float(p.overdrive_gain(9.6)).is_equal(0.0)
	assert_float(p.overdrive_gain(9.8)).is_equal_approx(0.000556 * pow(0.2 / 0.375, 2.0), 1e-7)  # no knee yet at 9.8
	assert_float(p.overdrive_gain(9.975)).is_equal_approx(0.000556 * 3.0, 1e-7)  # three times at the top
	assert_float(p.overdrive_gain(9.9)).is_greater(p.overdrive_gain(9.8) * 3.0)


func test_a_hot_core_isolates_warp_whatever_the_override_says() -> void:
	_rt = H.make()
	_to_warp(9.4)
	assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": true})).is_true()
	_rt.send_debug({"type": "add_heat", "target": "warp_core", "amount": 90.0})
	H.run(_rt, 5)
	assert_float(_p()["warp"]).is_equal(0.0)
	assert_bool(_p()["override"]).is_false()
	assert_bool(_kinds().has("containment_guard")).is_true()
	assert_int(_p()["shutdown_left"]).is_greater(0)


func test_the_override_heats_the_core_in_overdrive() -> void:
	_rt = H.make()
	_to_warp(9.4)
	_arm_overdrive()
	_rt.send({"type": "set_warp", "value": 9.975})
	H.run(_rt, 100)
	var base: float = H.comp(_rt, "warp_core")["temp"]
	assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": true})).is_true()
	for k in 300:
		_rt.propulsion.stress = 0.5
		_rt.step()
	assert_float(H.comp(_rt, "warp_core")["temp"]).is_greater(base + 10.0)


func test_a_failure_under_override_can_stress_the_core_and_without_it_never_does() -> void:
	var sure := func(raw: Dictionary) -> void: raw["systems"]["propulsion"]["core_stress_chance"]["value"] = 1.0
	_rt = H.make(1, sure)
	_to_warp(9.4)
	assert_bool(H.accepted(_rt, {"type": "warp_override_set", "value": true})).is_true()
	_rt.propulsion.field_failure("injector_timing")
	H.run(_rt, 3)
	assert_bool(_p()["last_failure"]["core"]).is_true()
	assert_float(H.comp(_rt, "warp_core")["integrity"]).is_between(74.0, 86.0)
	_rt.dispose()
	_rt = H.make(1, sure)
	_to_warp(9.4)
	_rt.propulsion.field_failure("injector_timing")  # no override
	H.run(_rt, 3)
	assert_bool(_p()["last_failure"]["core"]).is_false()
	assert_float(H.comp(_rt, "warp_core")["integrity"]).is_equal(100.0)


func test_a_failing_core_advises_ejection_and_ends_warp() -> void:
	_rt = H.make()
	_to_warp(9.4)
	_rt.send_debug({"type": "damage", "target": "warp_core", "amount": 70.0})
	H.run(_rt, 5)
	assert_float(_p()["warp"]).is_equal(0.0)
	assert_bool(_kinds().has("core_eject_advised")).is_true()

extends GdUnitTestSuite
## Nacelles (D-NAC-001..017, D2): coils, injector bands, ejection, loss at warp, coil overheating.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(5)


func after_test() -> void:
	_rt.dispose()


func _nac() -> Dictionary:
	return _rt.snapshot()["ship"]["nacelles"]


func _to_warp(w: float) -> void:
	H.run(_rt, 5)
	_rt.send({"type": "core_set_mode", "value": "warp"})
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": w})).is_true()
	H.run(_rt, int(w / 0.05) + 40)


func test_each_nacelle_has_18_coils() -> void:
	H.run(_rt, 3)
	var comps: Dictionary = _rt.snapshot()["components"]
	for side: String in ["port", "stbd"]:
		var n := 0
		for id: String in comps:
			if id.begins_with("nacelle_coil_" + side + "_"):
				n += 1
		assert_int(n).is_equal(18)  # D-NAC-001
		assert_int(_nac()[side]["coils_ok"]).is_equal(18)
	_rt.send_debug({"type": "damage", "target": "nacelle_coil_port_03", "amount": 100})
	H.run(_rt, 3)
	assert_int(_nac()["port"]["coils_ok"]).is_equal(17)


func test_injector_frequency_and_open_time_follow_the_warp_band() -> void:
	var n: NacelleSystem = _rt.nacelles
	assert_float(n.injector(0.0)["hz"]).is_equal(0.0)
	assert_float(n.injector(1.0)["hz"]).is_equal_approx(30.0, 0.001)  # D-NAC-002
	assert_float(n.injector(1.0)["ns"]).is_equal_approx(25.0, 0.001)  # D-NAC-003
	assert_float(n.injector(4.0)["hz"]).is_equal_approx(40.0, 0.001)
	assert_float(n.injector(4.0)["ns"]).is_equal_approx(30.0, 0.001)
	assert_float(n.injector(5.0)["hz"]).is_equal_approx(40.0, 0.001)  # D-NAC-004
	assert_float(n.injector(5.0)["ns"]).is_equal_approx(30.0, 0.001)  # D-NAC-005
	assert_float(n.injector(7.0)["hz"]).is_equal_approx(50.0, 0.001)
	assert_float(n.injector(7.0)["ns"]).is_equal_approx(40.0, 0.001)
	assert_float(n.injector(8.0)["hz"]).is_equal_approx(50.0, 0.001)  # D-NAC-006
	for w in [8.0, 9.0, 9.6, 9.9]:
		assert_float(n.injector(w)["ns"]).is_less_equal(53.0)  # D-NAC-007
		assert_float(n.injector(w)["ns"]).is_greater_equal(25.0)  # D-NAC-008


func test_snapshot_shows_injectors_at_warp() -> void:
	_to_warp(6.0)
	assert_float(_nac()["port"]["inj_hz"]).is_between(40.0, 50.0)
	assert_float(_nac()["port"]["inj_open_ns"]).is_between(30.0, 40.0)
	assert_float(_nac()["port"]["plasma_flow"]).is_greater(0.5)
	assert_str(_nac()["shape"]).is_equal("intact")


func test_losing_a_nacelle_at_warp_tears_the_ship_apart() -> void:
	_to_warp(4.0)
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "port"})).is_true()
	H.run(_rt, 3)
	var s: Dictionary = _rt.snapshot()["ship"]
	assert_bool(s["destroyed"]).is_true()  # D2, D-NAC-014
	assert_str(s["destroyed_reason"]).is_equal("nacelle_loss_at_warp")
	assert_str(s["nacelles"]["shape"]).is_equal("torn")


func test_damaging_a_nacelle_at_warp_tears_the_ship_apart() -> void:
	_to_warp(4.0)
	_rt.send_debug({"type": "damage", "target": "warp_nacelle_stbd", "amount": 100})
	H.run(_rt, 3)
	assert_str(_rt.snapshot()["ship"]["destroyed_reason"]).is_equal("nacelle_loss_at_warp")


func test_ejecting_a_nacelle_at_sublight_is_survivable_and_blocks_warp() -> void:
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "stbd"})).is_true()
	H.run(_rt, 5)
	var s: Dictionary = _rt.snapshot()["ship"]
	assert_bool(s["destroyed"]).is_false()
	assert_bool(s["nacelles"]["stbd"]["attached"]).is_false()
	assert_str(s["nacelles"]["shape"]).is_equal("altered")
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "stbd"})).is_false()  # already gone
	_rt.send({"type": "core_set_mode", "value": "warp"})
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 2.0})).is_false()


func test_eject_is_rejected_for_bad_target_unpowered_ejection_and_damaged_latches() -> void:
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "dorsal"})).is_false()
	_rt.send_debug({"type": "damage", "target": "nacelle_latches_port", "amount": 100})
	H.run(_rt, 3)
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "port"})).is_false()
	_rt.send({"type": "cut_conduit", "target": "ld_warp_core_aux"})
	H.run(_rt, 20)
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "stbd"})).is_false()  # no ejection power


func test_injectors_close_at_sublight_only() -> void:
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "nacelle_injector_set", "target": "port", "value": false})).is_true()
	_rt.send({"type": "core_set_mode", "value": "warp"})
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 2.0})).is_false()
	assert_bool(H.accepted(_rt, {"type": "nacelle_injector_set", "target": "port", "value": true})).is_true()
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 2.0})).is_true()
	H.run(_rt, 80)
	assert_bool(H.accepted(_rt, {"type": "nacelle_injector_set", "target": "port", "value": false})).is_false()


func test_an_injection_fault_overheats_the_coils_and_the_nacelle_is_lost() -> void:
	_to_warp(4.0)
	_rt.send_debug({"type": "nacelle_fault", "target": "port", "rate": 0.004})
	var n := H.run_until(_rt, func() -> bool: return _rt.destroyed, 800)
	assert_int(n).is_less(800)
	assert_str(_rt.destroyed_reason).is_equal("nacelle_loss_at_warp")


func test_the_snapshot_shows_whether_the_injectors_are_shut() -> void:
	H.run(_rt, 5)
	assert_bool(_nac()["port"]["injectors_closed"]).is_false()
	assert_bool(_nac()["stbd"]["injectors_closed"]).is_false()
	_rt.send({"type": "nacelle_injector_set", "target": "port", "value": false})
	H.run(_rt, 3)
	assert_bool(_nac()["port"]["injectors_closed"]).is_true()
	assert_bool(_nac()["stbd"]["injectors_closed"]).is_false()
	assert_float(_nac()["port"]["inj_hz"]).is_equal(0.0)
	_rt.send({"type": "nacelle_injector_set", "target": "port", "value": true})
	H.run(_rt, 3)
	assert_bool(_nac()["port"]["injectors_closed"]).is_false()


func test_the_open_time_at_warp_8_to_9_9_is_40_to_50_ns_and_flattens() -> void:
	var n: NacelleSystem = _rt.nacelles
	assert_float(n.injector(8.0)["ns"]).is_equal_approx(40.0, 0.001)  # D-NAC-008
	assert_float(n.injector(9.9)["ns"]).is_equal_approx(50.0, 0.001)
	var mid: float = n.injector(9.0)["ns"]
	assert_float(mid).is_greater(40.0 + 10.0 * (1.0 / 1.9) + 1.0)  # above the straight line: the curve flattens
	var prev := 0.0
	for w in [8.0, 8.5, 9.0, 9.5, 9.9]:
		assert_float(n.injector(w)["ns"]).is_greater_equal(prev)
		assert_float(n.injector(w)["ns"]).is_less_equal(50.0)
		prev = n.injector(w)["ns"]
	assert_float(float(_rt.tune("nacelles", "alarm_ns"))).is_equal(53.0)  # D-NAC-007: the alarm limit
	H.run(_rt, 5)
	assert_bool(_nac()["port"]["inj_alarm"]).is_false()

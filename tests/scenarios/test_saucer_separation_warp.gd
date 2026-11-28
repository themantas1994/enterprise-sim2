extends GdUnitTestSuite
## saucer_separation_warp: a failing nacelle at warp 6; separate the saucer first (D2, D-NAC-014, D-SEP-011, D-SEP-012).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(73)
	assert_bool(_rt.start_scenario("saucer_separation_warp")).is_true()


func after_test() -> void:
	_rt.dispose()


func _sc() -> Dictionary:
	return _rt.snapshot()["ship"]["scenario"]


func test_starts_at_warp_6_with_a_heating_port_nacelle() -> void:
	H.run(_rt, 20)
	assert_float(_rt.snapshot()["ship"]["propulsion"]["warp"]).is_equal_approx(6.0, 0.001)
	var f: Dictionary = _sc()["facts"]
	assert_float(f["nacelle_heat"]).is_greater(0.0)
	assert_str(f["shape"]).is_equal("intact")
	assert_bool(f["battle_crewed"]).is_false()
	H.run(_rt, 100)
	assert_float(_sc()["facts"]["nacelle_heat"]).is_greater(f["nacelle_heat"])


func test_lose_by_doing_nothing_the_nacelle_fails_while_docked() -> void:
	var n := H.run_until(_rt, func() -> bool: return _sc()["status"] != "running", 1500)
	assert_int(n).is_between(300, 1200)
	assert_str(_sc()["status"]).is_equal("lost")
	assert_str(_sc()["reason"]).contains("nacelle_loss_at_warp")


func test_lose_by_ejecting_the_nacelle_while_docked() -> void:
	H.run(_rt, 20)
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "port"})).is_true()
	H.run(_rt, 3)
	assert_str(_sc()["status"]).is_equal("lost")
	assert_str(_rt.snapshot()["ship"]["destroyed_reason"]).is_equal("nacelle_loss_at_warp")


func test_win_by_separating_the_saucer_and_riding_out_the_warp_decay() -> void:
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "sep_crew_battle_bridge", "value": true})).is_true()
	assert_bool(H.accepted(_rt, {"type": "shield_set_level", "value": 1.0})).is_true()
	assert_bool(H.accepted(_rt, {"type": "sep_start"})).is_true()
	H.run_until(_rt, func() -> bool: return _rt.separation.state == "separated", 200)
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "port"})).is_true()  # survivable after separation
	var n := H.run_until(_rt, func() -> bool: return _sc()["status"] != "running", 2000)
	assert_int(n).is_less(2000)
	assert_str(_sc()["status"]).is_equal("won")
	assert_float(_sc()["facts"]["warp_decay_s"]).is_equal(0.0)
	assert_float(_sc()["facts"]["saucer_ratio"]).is_greater_equal(0.8)
	assert_str(_sc()["facts"]["shape"]).is_equal("altered")


func test_separating_without_high_shields_does_not_win() -> void:
	H.run(_rt, 5)
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send({"type": "sep_start"})
	H.run_until(_rt, func() -> bool: return _rt.separation.state == "separated", 200)
	_rt.send({"type": "nacelle_eject", "target": "port"})
	H.run(_rt, 1400)
	assert_str(_sc()["status"]).is_equal("running")  # the shields are still at the default level
	_rt.send({"type": "shield_set_level", "value": 0.96})
	H.run(_rt, 3)
	assert_str(_sc()["status"]).is_equal("won")


func test_lose_when_the_saucer_has_no_supply_during_the_decay() -> void:
	H.run(_rt, 5)
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send({"type": "sep_start"})
	H.run_until(_rt, func() -> bool: return _rt.separation.state == "separated", 200)
	for id: String in ["aux_fusion_1", "aux_fusion_2", "impulse_saucer_1", "impulse_saucer_2"]:
		_rt.send_debug({"type": "damage", "target": id, "amount": 100})
	H.run(_rt, 80)
	assert_str(_sc()["status"]).is_equal("lost")
	assert_str(_sc()["reason"]).contains("saucer_breakup")


func test_same_seed_same_run() -> void:
	var b := H.make(73)
	b.start_scenario("saucer_separation_warp")
	for rt: ShipRuntime in [_rt, b]:
		rt.send({"type": "sep_crew_battle_bridge", "value": true})
		rt.send({"type": "sep_start"})
		H.run(rt, 400)
	assert_str(H.fingerprint(_rt)).is_equal(H.fingerprint(b))
	b.dispose()

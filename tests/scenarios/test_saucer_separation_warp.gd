extends GdUnitTestSuite
## saucer_separation_warp: separate at warp 6 and keep both ships supplied while the saucer sheds its warp field
## (D-SEP-008, D-SEP-011, D-SEP-012, D-MODE-010; D2: a nacelle lost at warp is fatal also after separation).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(73)
	assert_bool(_rt.start_scenario("saucer_separation_warp")).is_true()


func after_test() -> void:
	_rt.dispose()


func _separate() -> void:
	assert_bool(H.accepted(_rt, {"type": "sep_crew_battle_bridge", "value": true})).is_true()
	assert_bool(H.accepted(_rt, {"type": "sep_start"})).is_true()
	H.run_until(_rt, func() -> bool: return _rt.separation.state == "separated", 200)


func test_starts_at_warp_6_with_the_backup_reactors_at_hot_standby() -> void:
	H.run(_rt, 20)
	assert_float(_rt.snapshot()["ship"]["propulsion"]["warp"]).is_equal_approx(6.0, 0.001)
	var f: Dictionary = H.scenario(_rt)["facts"]
	assert_str(f["shape"]).is_equal("intact")
	assert_bool(f["battle_crewed"]).is_false()
	assert_bool(f["started_at_warp"]).is_false()
	assert_str(H.comp(_rt, "impulse_saucer_1")["state"]).is_equal("standby")
	assert_int((H.scenario(_rt)["objectives"] as Array).size()).is_equal(3)


func test_win_by_separating_at_warp_and_riding_out_the_decay_with_the_fields_up() -> void:
	H.run(_rt, 5)
	_separate()
	assert_bool(H.scenario(_rt)["facts"]["started_at_warp"]).is_true()
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 1600)
	assert_int(n).is_less(1600)
	assert_str(H.scenario(_rt)["status"]).is_equal("won")
	assert_float(H.scenario(_rt)["facts"]["warp_decay_s"]).is_equal(0.0)
	var sides: Dictionary = _rt.snapshot()["ship"]["separation"]["sides"]
	for side: String in ["saucer", "battle"]:
		for k: String in ["sif", "idf", "shield"]:
			assert_float(sides[side][k]).is_greater_equal(0.8)  # delivered power, not a setting
	assert_str(H.scenario(_rt)["facts"]["shape"]).is_equal("altered")


func test_the_win_needs_delivered_shield_power_not_a_shield_setting() -> void:
	H.run(_rt, 5)
	_separate()
	_rt.send({"type": "shield_set_level", "value": 1.0})  # a setting alone changes nothing
	# the shield generators of the saucer are lost: no shield power can be delivered there
	for id: String in ["shield_gen_p1", "shield_gen_p2", "shield_gen_p3", "shield_gen_p4", "shield_gen_p5"]:
		_rt.send_debug({"type": "damage", "target": id, "amount": 100})
	H.run(_rt, 1400)
	assert_str(H.scenario(_rt)["status"]).is_equal("running")
	assert_bool(_rt.separation.fields_delivered(0.8)).is_false()


func test_the_win_needs_sif_delivery_on_both_ships() -> void:
	H.run(_rt, 5)
	_separate()
	_rt.send({"type": "cut_conduit", "target": "ld_sif_grid_battle"})
	H.run(_rt, 1400)
	assert_str(H.scenario(_rt)["status"]).is_equal("running")
	assert_float(_rt.snapshot()["ship"]["separation"]["sides"]["battle"]["sif"]).is_less(0.8)


func test_separating_after_dropping_out_of_warp_does_not_win() -> void:
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 0.0})).is_true()
	H.run(_rt, 160)
	_separate()
	assert_bool(H.scenario(_rt)["facts"]["started_at_warp"]).is_false()
	H.run(_rt, 200)
	assert_float(H.scenario(_rt)["facts"]["warp_decay_s"]).is_equal(0.0)
	assert_str(H.scenario(_rt)["status"]).is_equal("running")  # no win: the separation did not start at warp


func test_lose_by_ejecting_a_nacelle_at_warp_docked() -> void:
	H.run(_rt, 20)
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "port"})).is_true()
	H.run(_rt, 3)
	assert_str(H.scenario(_rt)["status"]).is_equal("lost")
	assert_str(_rt.snapshot()["ship"]["destroyed_reason"]).is_equal("nacelle_loss_at_warp")


func test_lose_by_ejecting_a_nacelle_after_the_separation_too() -> void:
	H.run(_rt, 5)
	_separate()
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "port"})).is_true()
	H.run(_rt, 5)
	assert_str(H.scenario(_rt)["status"]).is_equal("lost")
	assert_str(H.scenario(_rt)["reason"]).contains("nacelle_loss_at_warp")


func test_lose_when_the_saucer_has_no_supply_during_the_decay() -> void:
	H.run(_rt, 5)
	_separate()
	for id: String in ["aux_fusion_1", "aux_fusion_2", "impulse_saucer_1", "impulse_saucer_2"]:
		_rt.send_debug({"type": "damage", "target": id, "amount": 100})
	H.run(_rt, 80)
	assert_str(H.scenario(_rt)["status"]).is_equal("lost")
	assert_str(H.scenario(_rt)["reason"]).contains("saucer_breakup")


func test_lose_when_time_runs_out_without_a_separation() -> void:
	var rt := H.make(73, func(raw: Dictionary) -> void: raw["systems"]["saucer_separation_warp"]["time_limit"]["value"] = 40)
	rt.start_scenario("saucer_separation_warp")
	H.run(rt, 60)
	var sc: Dictionary = rt.snapshot()["ship"]["scenario"]
	assert_str(sc["status"]).is_equal("lost")
	assert_str(sc["reason"]).contains("time ran out")
	rt.dispose()


func test_same_seed_same_run() -> void:
	var b := H.make(73)
	b.start_scenario("saucer_separation_warp")
	for rt: ShipRuntime in [_rt, b]:
		rt.send({"type": "sep_crew_battle_bridge", "value": true})
		rt.send({"type": "sep_start"})
		H.run(rt, 400)
	assert_str(H.fingerprint(_rt)).is_equal(H.fingerprint(b))
	b.dispose()

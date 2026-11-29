extends GdUnitTestSuite
## Saucer separation (D-SEP-001..014): crew, sequence, split power graph, warp decay, breakup, rejoin.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(31)
	H.run(_rt, 5)


func after_test() -> void:
	_rt.dispose()


func _sep() -> Dictionary:
	return _rt.snapshot()["ship"]["separation"]


func _separate() -> void:
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	assert_bool(H.accepted(_rt, {"type": "sep_start"})).is_true()
	H.run_until(_rt, func() -> bool: return _rt.separation.state == "separated", 200)


## Warp with the backup reactors at hot standby (Red Alert, D-MODE-008): without them the saucer has only its auxiliary
## generators and breaks up when it separates at warp.
func _warp_ready() -> void:
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_warp", "value": 3.0})
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 160)


func test_docked_state_has_18_latches_as_9_pairs() -> void:
	assert_str(_sep()["state"]).is_equal("docked")
	assert_int(_sep()["latches"]).is_equal(18)  # D-SEP-001
	assert_int(_sep()["failed_pairs"]).is_equal(0)
	assert_bool(_sep()["umbilicals_safe"]).is_true()
	_rt.send_debug({"type": "damage", "target": "latch_03", "amount": 100})
	H.run(_rt, 3)
	assert_int(_sep()["failed_pairs"]).is_equal(1)  # D-SEP-014
	assert_int(_sep()["latches"]).is_equal(16)


func test_separation_needs_a_crew_and_safe_umbilicals() -> void:
	assert_bool(H.accepted(_rt, {"type": "sep_start"})).is_false()  # D-SEP-008
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send_debug({"type": "damage", "target": "sep_umbilicals", "amount": 100})
	H.run(_rt, 3)
	assert_bool(H.accepted(_rt, {"type": "sep_start"})).is_false()  # D-SEP-009
	assert_bool(H.accepted(_rt, {"type": "sep_rejoin"})).is_false()  # not separated


func test_sequence_splits_the_power_graph_into_two_ships() -> void:
	_separate()
	H.run(_rt, 30)
	var s: Dictionary = _rt.snapshot()["ship"]
	assert_str(s["separation"]["state"]).is_equal("separated")
	assert_str(s["mode"]).is_equal("separated_flight")  # D-MODE-024
	assert_str(H.comp(_rt, "eps_sub_saucer")["state"]).is_equal("cut")
	assert_float(s["separation"]["sides"]["saucer"]["supply_mw"]).is_greater(100.0)
	assert_float(s["separation"]["sides"]["saucer"]["ratio"]).is_greater(0.9)
	assert_float(s["separation"]["sides"]["battle"]["supply_mw"]).is_greater(100.0)
	assert_float(s["separation"]["sides"]["battle"]["ratio"]).is_greater(0.9)
	assert_str(H.comp(_rt, "life_support")["state"]).is_equal("ok")  # the saucer lives on its own sources
	assert_int(s["deflector"]["saucer_units_on"]).is_equal(4)  # D-NAVD-014
	assert_str(s["nacelles"]["shape"]).is_equal("altered")
	assert_bool(H.accepted(_rt, {"type": "set_mode", "value": "separated_flight"})).is_true()


func test_separation_at_warp_needs_two_minutes_to_decay_the_warp_field() -> void:
	_warp_ready()
	_separate()
	assert_float(_sep()["warp_decay_s"]).is_between(115.0, 120.1)  # D-SEP-012
	assert_bool(H.accepted(_rt, {"type": "sep_rejoin"})).is_false()
	H.run(_rt, 1210)
	assert_float(_sep()["warp_decay_s"]).is_equal(0.0)
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_false()
	assert_str(_rt.snapshot()["ship"]["nacelles"]["retune"]).is_equal("done")  # D2: the controller retuned


func test_abort_works_at_sublight_but_not_at_warp() -> void:
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send({"type": "sep_start"})
	H.run(_rt, 3)
	assert_str(_sep()["state"]).is_equal("preparing")
	assert_bool(H.accepted(_rt, {"type": "sep_abort"})).is_true()
	assert_str(_sep()["state"]).is_equal("docked")
	assert_bool(H.accepted(_rt, {"type": "sep_abort"})).is_false()
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_warp", "value": 2.0})
	H.run(_rt, 60)
	_rt.send({"type": "sep_start"})
	H.run(_rt, 3)
	assert_bool(H.accepted(_rt, {"type": "sep_abort"})).is_false()  # D-SEP-011


func test_a_saucer_without_supply_breaks_up_during_the_decay() -> void:
	_warp_ready()
	_separate()
	for id: String in ["aux_fusion_1", "aux_fusion_2", "impulse_saucer_1", "impulse_saucer_2"]:
		_rt.send_debug({"type": "damage", "target": id, "amount": 100})
	H.run(_rt, 80)
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_true()
	assert_str(_rt.snapshot()["ship"]["destroyed_reason"]).is_equal("saucer_breakup")


func test_nacelle_loss_after_separation_is_still_fatal_while_a_hull_holds_warp() -> void:
	_warp_ready()
	_separate()
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "port"})).is_true()
	H.run(_rt, 5)
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_true()  # D2, D-NAC-014: the manual has no way out
	assert_str(_rt.snapshot()["ship"]["destroyed_reason"]).is_equal("nacelle_loss_at_warp")


func test_a_nacelle_ejected_after_the_warp_stops_is_survivable() -> void:
	_separate()
	assert_bool(H.accepted(_rt, {"type": "nacelle_eject", "target": "port"})).is_true()
	H.run(_rt, 20)
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_false()


func test_alert_clicks_do_not_leave_separated_flight_during_the_decay() -> void:
	_warp_ready()
	_separate()
	H.run(_rt, 10)
	for level in ["green", "yellow", "red", "green"]:
		assert_bool(H.accepted(_rt, {"type": "set_alert", "value": level})).is_true()
		H.run(_rt, 20)
		var s: Dictionary = _rt.snapshot()["ship"]
		assert_str(s["mode"]).is_equal("separated_flight")
		assert_int((s["shields"]["active_generators"] as Array).size()).is_equal(7)  # the emergency profile
		assert_float(_rt.setpoints["warp_core"]).is_greater_equal(0.9 * 5000.0 - 0.01)  # D-MODE-009
		assert_float(s["sif_idf"]["sif_strength"]).is_greater(0.9)
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_false()


func test_the_sif_ladder_cannot_pull_the_ship_out_of_separated_flight() -> void:
	_separate()
	_rt.modes.require_alert("red", "test")
	assert_str(_rt.snapshot()["ship"]["mode"]).is_equal("separated_flight")


func test_each_ship_keeps_sif_idf_and_shield_power_after_the_cut() -> void:
	_separate()
	H.run(_rt, 60)
	var sides: Dictionary = _sep()["sides"]
	for side: String in ["saucer", "battle"]:
		for k: String in ["sif", "idf", "shield"]:
			assert_float(sides[side][k]).override_failure_message("%s %s" % [side, k]).is_greater_equal(0.99)
	assert_float(H.comp(_rt, "shield_grid")["power"]).is_greater(100.0)  # D-MODE-010, D-SEP-012
	assert_float(H.comp(_rt, "sif_grid")["power"]).is_greater(100.0)
	assert_float(H.comp(_rt, "shield_grid_battle")["power"]).is_greater(100.0)
	assert_float(H.comp(_rt, "sif_grid_battle")["power"]).is_greater(100.0)
	assert_float(H.comp(_rt, "idf_grid_battle")["power"]).is_greater(5.0)


func test_the_cut_queues_no_rejected_commands() -> void:
	var events: Array = []
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send({"type": "sep_start"})
	for i in 200:
		_rt.step()
		for e: Dictionary in _rt.snapshot()["events"]:
			events.append(e)
	assert_array(events.filter(func(e: Dictionary) -> bool: return e["type"] == "rejected")).is_empty()


func test_a_ship_without_hot_standby_reactors_loses_the_saucer_when_it_separates_at_warp() -> void:
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_warp", "value": 3.0})
	H.run(_rt, 100)
	_separate()
	H.run(_rt, 60)
	assert_str(_rt.snapshot()["ship"]["destroyed_reason"]).is_equal("saucer_breakup")


func test_the_warp_factor_is_locked_while_the_controller_retunes() -> void:
	_warp_ready()
	_separate()
	assert_str(_rt.snapshot()["ship"]["nacelles"]["retune"]).is_equal("retuning")
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 2.0})).is_false()  # D-NAC-014
	H.run(_rt, 120)
	assert_str(_rt.snapshot()["ship"]["nacelles"]["retune"]).is_equal("done")
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 2.0})).is_true()


func test_separation_started_at_warp_is_recorded() -> void:
	_warp_ready()
	_separate()
	assert_bool(_rt.separation.started_at_warp).is_true()


func test_prep_is_short_at_warp_and_waits_for_the_reactors_at_sublight() -> void:
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send({"type": "sep_start"})
	H.run(_rt, 60)
	assert_str(_sep()["state"]).is_equal("preparing")
	H.run(_rt, 80)
	assert_str(_sep()["state"]).is_equal("separated")
	var b := H.make(32)
	H.run(b, 3)
	b.send({"type": "core_set_mode", "value": "warp"})
	b.send({"type": "set_warp", "value": 2.0})
	b.send({"type": "set_alert", "value": "red"})
	H.run(b, 160)
	b.send({"type": "sep_crew_battle_bridge", "value": true})
	b.send({"type": "sep_start"})
	H.run(b, 15)
	assert_str(b.snapshot()["ship"]["separation"]["state"]).is_equal("separated")  # the latches retract at once (D-SEP-011)
	b.dispose()


func test_rejoin_at_sublight_restores_the_graph_and_may_fail_a_pair() -> void:
	_separate()
	H.run(_rt, 20)
	assert_bool(H.accepted(_rt, {"type": "sep_rejoin", "manual": true})).is_true()
	assert_str(_sep()["state"]).is_equal("rejoining")
	H.run(_rt, 310)
	assert_str(_sep()["state"]).is_equal("docked")
	assert_int(_sep()["failed_pairs"]).is_equal(0)  # manual latching seats every working pair (D-SEP-005)
	assert_str(H.comp(_rt, "eps_sub_saucer")["state"]).is_equal("ok")
	assert_str(_rt.snapshot()["ship"]["mode"]).is_equal("cruise")
	assert_int(_sep()["latches"]).is_equal(18)


func test_automatic_rejoin_failure_share_is_small_and_seeded() -> void:
	var failed := 0
	for seed_v in 12:
		var rt := H.make(100 + seed_v)
		H.run(rt, 3)
		rt.send({"type": "sep_crew_battle_bridge", "value": true})
		rt.send({"type": "sep_start"})
		H.run_until(rt, func() -> bool: return rt.separation.state == "separated", 200)
		rt.send({"type": "sep_rejoin"})
		H.run(rt, 120)
		failed += int(rt.snapshot()["ship"]["separation"]["failed_pairs"])
		rt.dispose()
	assert_int(failed).is_between(0, 6)  # 1.5 pairs in ten separations (D-SEP-004)

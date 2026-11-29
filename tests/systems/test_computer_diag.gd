extends GdUnitTestSuite
## Computer cores and failover (D-COMP-001..014) and diagnostics Levels 1 to 5 (D-DIAG-001..009).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(41)
	H.run(_rt, 5)


func after_test() -> void:
	_rt.dispose()


func _c() -> Dictionary:
	return _rt.snapshot()["ship"]["computer"]


func test_three_cores_two_primary_one_backup() -> void:
	for k: String in ["p1", "p2", "e1"]:
		assert_str(_c()["cores"][k]["state"]).is_equal("ok")
	assert_float(_c()["cores"]["p1"]["load_pct"]).is_equal_approx(50.0, 0.01)
	assert_str(_c()["cores"]["e1"]["serving"]).is_equal("backup")
	assert_bool(_c()["secondary_shed"]).is_false()
	assert_bool(_c()["bridge_main_ok"]).is_true()


func test_one_primary_core_failing_is_covered_by_the_other_after_a_failover() -> void:
	assert_bool(H.accepted(_rt, {"type": "computer_core_set", "target": "p1", "value": false})).is_true()
	H.run(_rt, 3)
	assert_str(_c()["cores"]["p1"]["state"]).is_equal("offline")
	assert_float(_c()["failover_s"]).is_equal(0.0)  # no interruption while the other primary core is healthy (D-COMP-006)
	assert_float(_c()["cores"]["p2"]["load_pct"]).is_equal_approx(100.0, 0.01)  # 100 percent redundancy (D-COMP-006)
	assert_bool(_c()["secondary_shed"]).is_true()
	H.run(_rt, 50)
	assert_bool(H.accepted(_rt, {"type": "computer_core_set", "target": "p1", "value": true})).is_true()
	H.run(_rt, 10)
	assert_bool(_c()["secondary_shed"]).is_false()
	assert_bool(H.accepted(_rt, {"type": "computer_core_set", "target": "x9", "value": true})).is_false()


func test_a_damaged_core_shows_failed() -> void:
	_rt.send_debug({"type": "damage", "target": "computer_core_p2", "amount": 100})
	H.run(_rt, 5)
	assert_str(_c()["cores"]["p2"]["state"]).is_equal("failed")


func test_engineering_core_serves_the_battle_section_when_separated() -> void:
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send({"type": "sep_start"})
	H.run_until(_rt, func() -> bool: return _rt.separation.state == "separated", 200)
	H.run(_rt, 10)
	assert_str(_c()["cores"]["e1"]["serving"]).is_equal("battle")  # D-COMP-007
	assert_float(_c()["cores"]["e1"]["load_pct"]).is_greater(0.0)


func test_diagnostic_levels_run_in_the_order_of_the_manual() -> void:
	var ticks: Array = _rt.tune("computer", "diag_ticks")
	for i in 4:
		assert_int(int(ticks[i])).is_greater(int(ticks[i + 1]))  # D-DIAG-001..005
	assert_float(float(ticks[4]) * 0.1).is_less_equal(2.5)  # Level 5, under about 2.5 s (D-DIAG-005)
	assert_float(float(ticks[1])).is_less(float(ticks[0]) / 2.0)  # Level 2 under half of Level 1 (D-DIAG-002)
	assert_float(float(ticks[3]) * 0.1).is_less(30.0)  # Level 4 under 30 s (D-DIAG-004)
	var chance: Array = _rt.tune("computer", "find_chance")
	for i in 4:
		assert_float(float(chance[i])).is_greater(float(chance[i + 1]))  # faster checks find fewer faults (D-DIAG-008)


func test_diag_run_validates_and_runs_to_the_end() -> void:
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 0, "target": "sif_grid"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 6, "target": "sif_grid"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 2.5, "target": "sif_grid"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 5, "target": "nope"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "diag_cancel"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 5, "target": "sif_grid"})).is_true()
	H.run(_rt, 3)
	var run: Dictionary = _c()["diag"]["running"]
	assert_int(run["level"]).is_equal(5)
	assert_float(run["left_s"]).is_less_equal(2.5)
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 4, "target": "sif_grid"})).is_false()  # busy
	H.run(_rt, 40)
	assert_dict(_c()["diag"]["running"]).is_empty()
	assert_int(_c()["diag"]["last"]["level"]).is_equal(5)
	assert_bool(_c()["diag"]["last"]["finished"]).is_true()


func test_diag_cancel_stops_a_run() -> void:
	_rt.send({"type": "diag_run", "level": 1, "target": "sif_grid"})
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "diag_cancel"})).is_true()
	assert_dict(_c()["diag"]["running"]).is_empty()
	assert_bool(_c()["diag"]["last"]["finished"]).is_false()


func test_level_1_finds_a_latent_fault_before_it_breaks_the_generator() -> void:
	_rt.send_debug({"type": "latent_fault", "target": "sif_gen_p1", "amount": 100, "at": 900})
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 1, "target": "sif_grid"})).is_true()
	H.run(_rt, 700)
	assert_array(_c()["diag"]["last"]["found"]).contains(["sif_gen_p1"])
	H.run(_rt, 400)
	assert_float(H.comp(_rt, "sif_gen_p1")["integrity"]).is_equal(100.0)


func test_a_latent_fault_that_is_not_found_breaks_the_component() -> void:
	_rt.send_debug({"type": "latent_fault", "target": "sif_gen_p1", "amount": 100, "at": 100})
	H.run(_rt, 120)
	assert_float(H.comp(_rt, "sif_gen_p1")["integrity"]).is_equal(0.0)


func test_only_level_1_takes_a_consumer_out_of_service_while_it_runs() -> void:
	_rt.send({"type": "diag_run", "level": 1, "target": "idf_grid"})
	H.run(_rt, 10)
	assert_float(H.comp(_rt, "idf_grid")["allocation"]).is_equal(0.0)
	_rt.send({"type": "diag_cancel"})
	H.run(_rt, 5)
	assert_float(H.comp(_rt, "idf_grid")["allocation"]).is_equal(1.0)
	_rt.send({"type": "diag_run", "level": 2, "target": "idf_grid"})
	H.run(_rt, 10)
	assert_float(H.comp(_rt, "idf_grid")["allocation"]).is_equal(1.0)  # Level 2 leaves it running
	_rt.send({"type": "diag_cancel"})
	_rt.send({"type": "diag_run", "level": 5, "target": "idf_grid"})
	H.run(_rt, 10)
	assert_float(H.comp(_rt, "idf_grid")["allocation"]).is_equal(1.0)


func test_diagnostics_are_deterministic_for_one_seed() -> void:
	var found_a := _run_level_5_with_many_faults(77)
	var found_b := _run_level_5_with_many_faults(77)
	assert_array(found_a).is_equal(found_b)
	assert_int(found_a.size()).is_between(0, 5)


func _run_level_5_with_many_faults(seed_v: int) -> Array:
	var rt := H.make(seed_v)
	H.run(rt, 3)
	for id: String in ["sif_gen_p1", "sif_gen_p2", "sif_gen_p3", "sif_gen_s1", "sif_gen_s2"]:
		rt.send_debug({"type": "latent_fault", "target": id, "amount": 100, "at": 5000})
	rt.send({"type": "diag_run", "level": 5, "target": "sif_grid"})
	H.run(rt, 40)
	var found: Array = rt.snapshot()["ship"]["computer"]["diag"]["last"]["found"].duplicate()
	rt.dispose()
	return found


func test_losing_both_primary_cores_hands_over_to_the_engineering_core_after_a_delay() -> void:
	_rt.send({"type": "computer_core_set", "target": "p1", "value": false})
	_rt.send({"type": "computer_core_set", "target": "p2", "value": false})
	H.run(_rt, 3)
	assert_float(_c()["failover_s"]).is_greater(0.0)  # D-COMP-014
	assert_bool(_rt.shields.compensation_ok()).is_false()
	H.run(_rt, 50)
	assert_float(_c()["failover_s"]).is_equal(0.0)
	assert_bool(_rt.shields.compensation_ok()).is_true()
	assert_float(_c()["cores"]["e1"]["load_pct"]).is_greater(0.0)

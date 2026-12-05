extends GdUnitTestSuite
## Phase 9 A2: CoreHeatModel (pure). A state table for what the core view shows about heat.

const F := preload("res://tests/ui/anim_fixtures.gd")


func _snap(temp: float, load_value: float, state: String, warp_over: Dictionary = {}, extra: Dictionary = {}) -> Dictionary:
	var core := F.comp("producer", state, {"temp": temp, "load": load_value})
	core.merge(extra, true)
	return F.snap({"components": {"warp_core": core}, "ship": {"warp": warp_over}})


func test_idle_cold_core_shows_nothing() -> void:
	var m := CoreHeatModel.view(_snap(20.0, 0.0, "cold", {"stage": "cold", "step": 0}))
	assert_str(m["stage"]).is_equal("cool")
	assert_float(m["glow"]).is_equal(0.0)
	assert_str(m["cue"]).is_equal("none")
	assert_bool(m["overload"]).is_false()


func test_normal_running_core_is_cool() -> void:
	var m := CoreHeatModel.view(_snap(60.0, 0.4, "online"))
	assert_str(m["stage"]).is_equal("cool")
	assert_float(m["heat"]).is_between(0.15, 0.25)
	assert_str(m["cue"]).is_equal("none")


func test_temperature_stages_follow_the_ship_file_thresholds() -> void:
	var table := [[20.0, "cool"], [100.0, "warm"], [149.0, "warm"], [150.0, "hot"], [190.0, "hot"], [200.0, "critical"], [220.0, "critical"], [900.0, "critical"]]
	for row in table:
		var m := CoreHeatModel.view(_snap(float(row[0]), 0.5, "online"))
		assert_str(m["stage"]).override_failure_message("temp %s" % str(row[0])).is_equal(row[1])
	assert_float(CoreHeatModel.view(_snap(900.0, 0.5, "online"))["heat"]).is_equal(1.0)


func test_stressed_core_warns_on_heat_and_shimmers_over_the_rating() -> void:
	var m := CoreHeatModel.view(_snap(170.0, 1.1, "overload"))
	assert_str(m["stage"]).is_equal("hot")
	assert_str(m["cue"]).is_equal("warning")
	assert_bool(m["overload"]).is_true()
	assert_float(m["overload_amt"]).is_equal_approx(0.4, 1e-6)
	assert_float(CoreHeatModel.view(_snap(60.0, 1.5, "overload"))["overload_amt"]).is_equal(1.0)
	assert_bool(CoreHeatModel.view(_snap(60.0, 1.0, "online"))["overload"]).is_false()


func test_low_containment_field_warns() -> void:
	var m := CoreHeatModel.view(_snap(60.0, 0.5, "online", {"field_pct": 35.0}))
	assert_bool(m["field_low"]).is_true()
	assert_str(m["cue"]).is_equal("warning")
	assert_bool(CoreHeatModel.view(_snap(60.0, 0.5, "online", {"field_pct": 98.0}))["field_low"]).is_false()


func test_failed_containment_counts_down_to_the_breach() -> void:
	var m := CoreHeatModel.view(_snap(210.0, 0.9, "containment_failing", {"stage": "containment_failing"}, {"countdown": 600.0}))
	assert_str(m["cue"]).is_equal("countdown")
	assert_float(m["countdown_s"]).is_equal_approx(60.0, 1e-6)
	assert_float(m["countdown_frac"]).is_equal_approx(0.5, 1e-6)
	var start := CoreHeatModel.view(_snap(210.0, 0.9, "containment_failing", {}, {"countdown": 1200.0}))
	assert_float(start["countdown_frac"]).is_equal(0.0)


func test_lost_core_in_breach_is_all_critical() -> void:
	for breach in ["contained", "uncontained"]:
		var m := CoreHeatModel.view(_snap(300.0, 1.0, "breach", {"stage": "breach", "breach": breach}))
		assert_str(m["cue"]).is_equal("breach")
		assert_str(m["stage"]).is_equal("critical")
		assert_float(m["countdown_frac"]).is_equal(1.0)


func test_ejected_core_shows_nothing() -> void:
	var m := CoreHeatModel.view(_snap(300.0, 1.2, "ejected", {"stage": "ejected"}))
	assert_str(m["cue"]).is_equal("none")
	assert_bool(m["overload"]).is_false()
	assert_float(m["glow"]).is_equal(0.0)


func test_coolant_loops_carry_flow_level_leak_and_heat() -> void:
	var snap := F.snap({"ship": {"coolant": {"coolant_core": {"flow": 0.8, "level": 55.0, "leak_rate": 0.4}, "coolant_eps": {"isolated": true}}},
		"components": {"coolant_core": F.comp("store", "ok", {"temp": 160.0})}})
	var m := CoreHeatModel.view(snap)
	var core: Dictionary = m["loops"]["coolant_core"]
	assert_bool(core["leak"]).is_true()
	assert_float(core["level"]).is_equal_approx(0.55, 1e-6)
	assert_float(core["rate"]).is_equal_approx(0.8, 1e-6)
	assert_str(core["stage"]).is_equal("hot")
	var eps: Dictionary = m["loops"]["coolant_eps"]
	assert_str(eps["state"]).is_equal("isolated")
	assert_bool(eps["leak"]).is_false()


func test_empty_snapshot_is_a_valid_still_picture() -> void:
	var m := CoreHeatModel.view({})
	assert_str(m["cue"]).is_equal("none")
	assert_float(m["glow"]).is_equal(0.0)
	assert_bool(m["loops"].has("coolant_core")).is_true()
	assert_str(m["loops"]["coolant_core"]["state"]).is_equal(FlowModel.S_DEAD)


func test_containment_fault_has_its_own_cue_for_the_still_picture() -> void:
	var m := CoreHeatModel.view(_snap(70.0, 0.9, "online", {"fault_active": true}))
	assert_str(m["cue"]).is_equal("fault")
	assert_str(CoreHeatModel.view(_snap(70.0, 0.9, "online", {"fault_active": false}))["cue"]).is_equal("none")
	assert_str(CoreHeatModel.view(_snap(20.0, 0.0, "cold", {"stage": "cold", "fault_active": true}))["cue"]).is_equal("none")

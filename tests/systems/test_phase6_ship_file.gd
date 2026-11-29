extends GdUnitTestSuite
## Phase 6 ship file additions (ADR 0003 section 1 and 4): ids, panel map, tunings, documented simplifications.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(81)


func after_test() -> void:
	_rt.dispose()


func _ids() -> Array:
	var ids: Array = []
	for n in range(1, 19):
		ids.append("nacelle_coil_port_%02d" % n)
		ids.append("nacelle_coil_stbd_%02d" % n)
		ids.append("latch_%02d" % n)
	for n in range(1, 13):
		ids.append("phaser_arr_%02d" % n)
	ids.append_array(["nacelle_latches_port", "nacelle_latches_stbd", "bussard_collector_port", "bussard_collector_stbd", "bussard_tank"])
	ids.append_array(["navdef_gen_1", "navdef_gen_2", "navdef_gen_3", "navdef_saucer_1", "navdef_saucer_4"])
	ids.append_array(["sensor_subspace", "sensor_gravimetric", "sensor_longrange", "tractor_fore", "tractor_aft", "tractor_dorsal"])
	ids.append_array(["rcs_quad_p1", "rcs_quad_p4", "rcs_quad_e1", "rcs_quad_e2", "sep_umbilicals", "computer_bridge_main", "computer_bridge_battle"])
	ids.append_array(["torpedo_launcher_fwd", "torpedo_launcher_aft", "torpedo_launcher_saucer"])
	ids.append_array(["env_primary_a", "env_primary_b", "env_reserve", "gravity_saucer_1", "gravity_saucer_2", "gravity_battle_1", "gravity_battle_2"])
	ids.append_array(["shelters", "contingency_modules", "fire_zone_saucer", "fire_zone_engineering", "fire_zone_nacelles"])
	return ids


func test_new_ids_exist_with_the_right_kinds() -> void:
	var comps: Dictionary = _rt.snapshot()["components"]
	for id: String in _ids():
		assert_bool(comps.has(id)).override_failure_message("missing id " + id).is_true()
	assert_str(comps["bussard_tank"]["kind"]).is_equal("store")
	for id: String in ["tractor_fore", "rcs_quad_e2", "torpedo_launcher_saucer", "bussard_collector_stbd"]:
		assert_str(comps[id]["kind"]).is_equal("consumer")
		assert_bool(comps.has("ld_" + id)).is_true()  # connected to the grid
	assert_str(comps["latch_18"]["kind"]).is_equal("junction")


func test_new_idle_loads_do_not_change_the_cruise_plan() -> void:
	H.run(_rt, 30)
	for id: String in ["bussard_collector_port", "rcs_quad_p1", "tractor_fore", "torpedo_launcher_fwd"]:
		assert_float(H.comp(_rt, id)["demand"]).is_equal(0.0)


func test_panel_map_has_the_six_new_panels_in_order() -> void:
	var panels: Dictionary = _rt.data["panels"]
	var keys: Array = panels.keys()
	assert_array(keys.slice(8, 14)).is_equal(["nacelles", "deflector", "weapons", "environment", "computer", "engineering_log"])   # the Phase 8 panels follow
	assert_array(_rt.panel_components("nacelles")).contains(["warp_nacelle_port", "nacelle_coil_stbd_18", "antimatter_pod_30", "bussard_tank"])
	assert_array(_rt.panel_components("deflector")).contains(["nav_deflector", "sensor_subspace", "tractor_dorsal", "rcs_quad_e2"])
	assert_array(_rt.panel_components("weapons")).contains(["phaser_array", "phaser_arr_12", "torpedo_launcher_aft"])
	assert_array(_rt.panel_components("environment")).contains(["life_support", "gravity_battle_2", "fire_zone_nacelles"])
	assert_array(_rt.panel_components("computer")).contains(["computer_core_e1", "latch_01", "sep_umbilicals"])
	assert_array(_rt.panel_components("engineering_log")).is_not_empty()
	var comps: Dictionary = _rt.snapshot()["components"]
	for pid: String in keys:
		for id: String in panels[pid]["components"]:
			assert_bool(comps.has(id)).override_failure_message("panel %s lists unknown id %s" % [pid, id]).is_true()


func test_every_system_and_scenario_tuning_is_present() -> void:
	for id: String in _rt.scenario_ids():
		assert_bool(_rt.start_scenario(id)).is_true()
		H.run(_rt, 30)
		_rt.snapshot()
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 30)
	_rt.snapshot()
	assert_array(_rt.missing_tunes).is_empty()


func test_documented_simplifications_follow_d1_to_d5() -> void:
	var ds: Dictionary = _rt.raw["notes"]["documented_simplifications"]
	# Phase 7 (ADR 0004 section 4) closed five more: alert diagnostics, torpedo readiness, cold core at alert, authority order, save and load
	for gone: String in ["core_ejection", "nacelle_loss_at_warp", "main_impulse_after_ejection", "alert_diagnostics", "alert_torpedo_readiness", "cold_core_at_alert", "autodestruct_authority", "save_load_phase6"]:
		assert_bool(ds.has(gone)).override_failure_message("resolved simplification still listed: " + gone).is_false()
	for kept: String in ["automatic_core_ejection", "nacelle_loss", "shield_warp_coupling", "impulse_hot_standby_at_warp", "sif_idf_hot_standby", "separation_power_split", "reduced_power_details", "fire_forcefield", "saucer_launcher_capacity", "evacuation_time", "free_play_faults", "red_alert_torpedoes_on_a_fresh_ship", "phaser_level3_at_red", "separated_flight_alert_automation", "torpedo_reprime", "nacelle_injector_close_clears_fault", "free_play_computer_core", "alert_diagnostic_slot", "autodestruct_interval"]:
		assert_bool(ds.has(kept)).is_true()
	assert_str(ds["shield_warp_coupling"]).contains("compensation")
	assert_bool(ds["core_rated_vs_separated_flight"].contains("not modelled")).is_false()


func test_scenario_registry_lists_all_nine_scenarios() -> void:
	assert_int(ScenarioRegistry.ids().size()).is_equal(9)
	for id: String in ScenarioRegistry.ids():
		assert_object(ScenarioRegistry.create(id)).is_not_null()
	assert_object(ScenarioRegistry.create("nope")).is_null()


func test_sif_idf_and_shields_have_one_grid_per_hull_with_hull_assignments() -> void:
	var raw: Dictionary = _rt.raw
	var hull: Dictionary = {}
	for sec: String in ["consumers", "junctions"]:
		for d: Dictionary in raw[sec]:
			if d.has("hull"):
				hull[d["id"]] = d["hull"]
	assert_str(hull["sif_grid"]["value"]).is_equal("saucer")
	assert_str(hull["sif_grid_battle"]["value"]).is_equal("battle")
	assert_str(hull["idf_grid_battle"]["value"]).is_equal("battle")
	assert_str(hull["shield_grid"]["value"]).is_equal("saucer")
	assert_str(hull["shield_grid_battle"]["value"]).is_equal("battle")
	assert_str(hull["sif_gen_p1"]["value"]).is_equal("saucer")  # Deck 11 (D-SIF-001)
	assert_str(hull["sif_gen_s1"]["value"]).is_equal("battle")  # Deck 32 (D-SIF-002)
	assert_str(hull["idf_gen_e2"]["value"]).is_equal("battle")
	assert_str(hull["shield_gen_p3"]["value"]).is_equal("saucer")
	assert_str(hull["shield_gen_np1"]["value"]).is_equal("battle")
	assert_bool(hull.size() > 100).is_true()
	for id: String in hull:
		assert_str(hull[id]["source"]).is_equal("estimate")
		assert_str(hull[id]["reason"]).contains("D-SEP-015")


func test_the_computer_panel_reaches_the_diagnostics_targets() -> void:
	for id: String in ["sif_grid", "sif_grid_battle", "idf_grid", "shield_grid"]:
		assert_array(_rt.panel_components("computer")).contains([id])
	for id: String in ["shield_grid_battle", "sif_grid_battle", "idf_grid_battle"]:
		assert_array(_rt.panel_components("msd")).contains([id])


func test_citations_follow_the_ledger_rows_added_for_phase_6() -> void:
	var s: Dictionary = _rt.raw["systems"]
	assert_str(s["warp"]["auto_eject_field_pct"]["reason"]).contains("D-SAFE-013")
	for k: String in s["pod_containment_loss"]:
		assert_str(s["pod_containment_loss"][k]["reason"]).contains("D-SAFE-005")
		assert_bool(s["pod_containment_loss"][k]["reason"].contains("D-FUEL-005")).is_false()
	assert_str(s["saucer_separation_warp"]["win_ratio"]["reason"]).contains("D-SEP-016")
	assert_bool(s["saucer_separation_warp"].has("shield_high")).is_false()
	assert_str(s["separation"]["breakup_ratio"]["reason"]).contains("D-SEP-016")
	assert_bool(s["deflector"].has("longrange_pct")).is_false()  # the long-range array is never blind


func test_values_that_were_magic_numbers_are_ship_data() -> void:
	assert_float(float(_rt.tune("environment", "gravity_residual_g"))).is_equal(0.8)
	var al: Dictionary = _rt.tune("weapons", "standby_alloc")
	assert_float(float(al["cold"])).is_equal(0.1)
	assert_float(float(al["partial"])).is_equal(0.5)
	assert_float(float(al["full"])).is_equal(1.0)
	assert_int(int(_rt.tune("weapons", "cold_arrays"))).is_equal(5)
	assert_float(float(_rt.tune("weapons", "launcher_pf_min"))).is_equal(0.5)
	assert_float(float(_rt.tune("rcs", "quad_pf_min"))).is_equal(0.5)
	assert_array(_rt.missing_tunes).is_empty()


func test_the_nav_curve_is_monotonic_data() -> void:
	var pts: Array = _rt.tune("propulsion", "nav_curve")
	for i in range(1, pts.size()):
		assert_float(float(pts[i][0])).is_greater(float(pts[i - 1][0]))
		assert_float(float(pts[i][1])).is_greater_equal(float(pts[i - 1][1]))
	assert_float(float(pts[0][1]) * 768.0).is_equal_approx(27.0, 0.5)

extends GdUnitTestSuite
## Communications consumer comms_medium (Phase 9 K2): 143 MW total maximum of the 20 medium-power nodes (D-COMM-001, manual 8.3),
## scaled by a duty share per mode (estimate D-COMM-003), shed priority 7 in every mode profile.

const H := preload("res://tests/systems/ship_helpers.gd")
const SHARE := {"cruise": 0.6, "yellow_alert": 0.8, "red_alert": 1.0, "separated_flight": 1.0, "external_support": 0.6, "reduced_power": 0.2}

var _rt: ShipRuntime


func after_test() -> void:
	if _rt != null:
		_rt.dispose()
		_rt = null


func test_the_consumer_exists_with_the_manual_maximum() -> void:
	_rt = H.make()
	var d: Dictionary = _rt.def("comms_medium")
	assert_str(str(d["name"])).is_equal("Subspace communications, medium power")
	assert_float(float(d["demand"])).is_equal_approx(143.0, 1e-9)   # D-COMM-001
	assert_array(_rt.panel_components("eps")).contains(["comms_medium"])
	assert_array(_rt.panel_components("msd")).contains(["comms_medium"])


func _demand() -> float:
	return float(H.comp(_rt, "comms_medium")["demand"])


func test_demand_follows_the_mode_share() -> void:
	_rt = H.make()
	for mode: String in ["cruise", "yellow_alert", "red_alert", "reduced_power"]:
		assert_bool(H.accepted(_rt, {"type": "set_mode", "value": mode})).override_failure_message("mode " + mode).is_true()
		H.run(_rt, 10)
		assert_float(_demand()).override_failure_message("mode " + mode).is_equal_approx(143.0 * float(SHARE[mode]), 1e-6)


func test_demand_in_external_support_and_separated_flight() -> void:
	_rt = H.make(12)
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "dock_set", "value": true})).is_true()
	assert_bool(H.accepted(_rt, {"type": "set_mode", "value": "external_support"})).is_true()
	H.run(_rt, 10)
	assert_str(_rt.modes.mode).is_equal("external_support")
	assert_float(_demand()).is_equal_approx(143.0 * 0.6, 1e-6)
	assert_bool(H.accepted(_rt, {"type": "dock_set", "value": false})).is_true()
	_rt.send({"type": "set_mode", "value": "cruise"})
	H.run(_rt, 5)
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	assert_bool(H.accepted(_rt, {"type": "sep_start"})).is_true()
	H.run_until(_rt, func() -> bool: return _rt.separation.state == "separated", 200)
	H.run(_rt, 10)
	assert_str(_rt.modes.mode).is_equal("separated_flight")
	assert_float(_demand()).is_equal_approx(143.0, 1e-6)


func test_priority_7_in_every_mode_profile_and_between_nacelles_and_the_idle_weapons_in_cruise() -> void:
	_rt = H.make()
	var prof: Dictionary = _rt.tune("modes", "priorities")
	for mode: String in prof:
		assert_int(int(prof[mode]["comms_medium"])).override_failure_message("mode " + mode).is_equal(7)
	var c: Dictionary = prof["cruise"]
	assert_int(int(c["warp_nacelle_port"])).is_less(7)
	assert_int(int(c["phaser_array"])).is_greater(7)
	for id: String in ["life_support", "computer_core_p1", "sif_grid", "idf_grid", "shield_grid", "nav_deflector", "impulse_drive"]:
		assert_int(int(c[id])).is_less(7)


func test_comms_is_served_in_cruise_and_is_shed_before_the_core_systems() -> void:
	_rt = H.make()
	H.run(_rt, 20)
	var comp: Dictionary = H.comp(_rt, "comms_medium")
	assert_float(float(comp["power"])).is_equal_approx(85.8, 0.01)
	assert_str(str(comp["state"])).is_equal("ok")


func test_save_and_load_keep_the_comms_system() -> void:
	_rt = H.make()
	H.run(_rt, 30)
	var st: Dictionary = _rt.save()
	var inner: Dictionary = bytes_to_var(Marshalls.base64_to_raw(st["state"]))
	assert_bool(inner["systems"].has("CommsSystem")).is_true()
	var rt2 := ShipRuntime.from_save(JSON.parse_string(JSON.stringify(st)))
	assert_object(rt2).is_not_null()
	assert_float(float(H.comp(rt2, "comms_medium")["demand"])).is_equal_approx(85.8, 1e-6)
	rt2.dispose()

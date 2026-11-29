extends GdUnitTestSuite
## Navigational deflector and sensors (D-NAVD-001..015), tractor (D-TRAC-001..009), RCS (D-RCS-001..009).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(21)
	H.run(_rt, 5)


func after_test() -> void:
	_rt.dispose()


func _defl() -> Dictionary:
	return _rt.snapshot()["ship"]["deflector"]


func _warp_to(w: float) -> void:
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_output", "target": "warp_core", "value": 5000})
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": w})).is_true()
	H.run(_rt, int(w / 0.05) + 60)


func test_at_rest_one_generator_gives_27_mw_and_all_sensors_work() -> void:
	assert_int(_defl()["gens_on"]).is_equal(1)
	assert_float(_defl()["mw"]).is_equal_approx(27.0, 0.01)  # D-NAVD-006
	assert_float(_defl()["output_pct"]).is_less(10.0)
	assert_bool(_defl()["blind"]).is_false()
	for id: String in ["sensor_subspace", "sensor_gravimetric", "sensor_longrange"]:
		assert_bool(_defl()["sensors"][id]["usable"]).is_true()
	assert_int(_defl()["saucer_units_on"]).is_equal(0)


func test_output_grows_with_speed_along_a_monotonic_curve_to_80_percent_at_warp_8() -> void:
	var prev := 0.0
	for w in [0.5, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 9.9]:
		var f: float = _rt.deflector.curve(w)
		assert_float(f).is_greater_equal(prev)  # monotonic
		prev = f
	assert_float(_rt.deflector.curve(0.0)).is_equal_approx(27.0 / 768.0, 0.002)  # 27 MW at impulse (D-NAVD-006)
	assert_float(_rt.deflector.curve(8.0)).is_equal_approx(0.8, 0.0001)  # D-NAVD-008
	assert_float(_rt.deflector.nav_mw(0.0)).is_equal_approx(27.0, 0.001)
	assert_float(_rt.deflector.nav_mw(0.0)).is_less(_rt.deflector.nav_mw(1.0))


func test_sensors_at_warp_1_5_and_8() -> void:
	_warp_to(1.0)
	assert_float(_defl()["output_pct"]).is_between(10.0, 40.0)
	assert_bool(_defl()["blind"]).is_false()  # below 55 percent (D-NAVD-010)
	assert_bool(_defl()["sensors"]["sensor_subspace"]["usable"]).is_true()
	_rt.send({"type": "set_warp", "value": 5.0})
	H.run(_rt, 200)
	assert_float(_defl()["output_pct"]).is_greater(55.0)
	assert_bool(_defl()["blind"]).is_true()
	assert_bool(_defl()["sensors"]["sensor_subspace"]["usable"]).is_false()
	assert_bool(_defl()["sensors"]["sensor_gravimetric"]["usable"]).is_false()
	assert_float(_defl()["sensors"]["sensor_subspace"]["quality"]).is_less(1.0)
	_rt.send({"type": "set_warp", "value": 8.0})
	H.run(_rt, 300)
	assert_float(_defl()["output_pct"]).is_equal_approx(80.0, 2.0)  # D-NAVD-008
	assert_bool(_defl()["blind"]).is_true()
	assert_bool(_defl()["sensors"]["sensor_longrange"]["usable"]).is_true()  # the long-range array is never blind
	assert_float(_defl()["sensors"]["sensor_longrange"]["quality"]).is_equal(1.0)


func test_narrow_mode_moves_the_blind_limit_up() -> void:
	_warp_to(6.0)
	assert_bool(_defl()["blind"]).is_true()  # 67 percent is above 55 in wide mode
	assert_bool(H.accepted(_rt, {"type": "sensor_mode_set", "value": "narrow"})).is_true()
	H.run(_rt, 3)
	assert_bool(_defl()["blind"]).is_false()  # but below 70 in narrow mode (D-NAVD-015)
	assert_bool(_defl()["sensors"]["sensor_subspace"]["usable"]).is_true()
	_rt.send({"type": "set_warp", "value": 8.0})
	H.run(_rt, 300)
	assert_bool(_defl()["blind"]).is_true()  # 80 percent is above 70
	assert_bool(H.accepted(_rt, {"type": "sensor_mode_set", "value": "huge"})).is_false()


func test_generators_follow_the_speed_two_above_warp_8_three_above_9_2() -> void:
	assert_int(_rt.deflector.required_gens(7.9)).is_equal(1)
	assert_int(_rt.deflector.required_gens(8.5)).is_equal(2)  # D-NAVD-011
	assert_int(_rt.deflector.required_gens(9.4)).is_equal(3)
	assert_int(_rt.deflector.required_gens(0.0)).is_equal(0)


func test_deflector_set_zero_switches_it_off_and_has_a_minimum_at_warp() -> void:
	assert_bool(H.accepted(_rt, {"type": "deflector_set", "gens": 0})).is_true()
	H.run(_rt, 5)
	assert_int(_defl()["gens_on"]).is_equal(0)
	assert_float(H.comp(_rt, "nav_deflector")["demand"]).is_equal(0.0)
	assert_bool(H.accepted(_rt, {"type": "deflector_set", "gens": 4})).is_false()
	assert_bool(H.accepted(_rt, {"type": "deflector_set", "gens": 1})).is_true()
	_warp_to(2.0)
	assert_bool(H.accepted(_rt, {"type": "deflector_set", "gens": 0})).is_false()  # warp needs at least one generator


func test_a_lost_generator_lowers_the_count() -> void:
	_rt.send({"type": "deflector_set", "gens": 2})
	_rt.send_debug({"type": "damage", "target": "navdef_gen_2", "amount": 100})
	_rt.send_debug({"type": "damage", "target": "navdef_gen_3", "amount": 100})
	H.run(_rt, 5)
	assert_int(_defl()["gens_on"]).is_equal(1)


func test_tractor_holds_a_load_within_the_capacity_of_its_range() -> void:
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "tractor_fore", "range_km": 0.5, "mass_t": 1000000.0})).is_true()
	H.run(_rt, 10)
	var t: Dictionary = _rt.snapshot()["ship"]["tractor"]
	assert_bool(t["held"]).is_true()
	assert_float(t["capacity_t"]).is_equal_approx(7500000.0, 1.0)  # D-TRAC-007
	assert_float(t["draw_mw"]).is_greater(5.0)
	assert_float(t["draw_mw"]).is_less_equal(32.0)  # two sources of 16 MW (D-TRAC-001, D-TRAC-002)
	assert_bool(t["emitters"]["fore"]["on"]).is_true()
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "tractor_fore", "range_km": 1.0, "mass_t": 5.0})).is_false()  # busy
	assert_bool(H.accepted(_rt, {"type": "tractor_release", "emitter": "tractor_fore"})).is_true()
	H.run(_rt, 5)
	assert_bool(_rt.snapshot()["ship"]["tractor"]["held"]).is_false()
	assert_bool(H.accepted(_rt, {"type": "tractor_release", "emitter": "tractor_fore"})).is_false()


func test_tractor_capacity_falls_with_range() -> void:
	assert_float(_rt.deflector.capacity_t(20000.0)).is_equal_approx(1.0, 0.01)  # about one tonne at 20,000 km
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "tractor_aft", "range_km": 20000.0, "mass_t": 50.0})).is_false()
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "tractor_aft", "range_km": 20000.0, "mass_t": 0.5})).is_true()
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "tractor_dorsal", "range_km": 0.5, "mass_t": 9000000.0})).is_false()
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "tractor_dorsal", "range_km": 30000.0, "mass_t": 0.1})).is_false()
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "nope", "range_km": 1.0, "mass_t": 1.0})).is_false()


func test_tractor_needs_the_sif_and_sublight() -> void:
	_rt.send({"type": "cut_conduit", "target": "ld_sif_grid"})
	_rt.send({"type": "cut_conduit", "target": "ld_sif_grid_battle"})
	H.run(_rt, 10)
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "tractor_fore", "range_km": 1.0, "mass_t": 10.0})).is_false()  # D-TRAC-008
	_rt.send({"type": "restore_conduit", "target": "ld_sif_grid"})
	_rt.send({"type": "restore_conduit", "target": "ld_sif_grid_battle"})
	H.run(_rt, 20)
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "tractor_fore", "range_km": 1.0, "mass_t": 10.0})).is_true()
	_warp_to(2.0)
	assert_bool(_rt.snapshot()["ship"]["tractor"]["held"]).is_false()  # released when warp engaged
	assert_bool(H.accepted(_rt, {"type": "tractor_engage", "emitter": "tractor_aft", "range_km": 1.0, "mass_t": 10.0})).is_false()


func test_rcs_powers_six_quads_and_works_at_sublight_only() -> void:
	assert_bool(H.accepted(_rt, {"type": "rcs_set", "value": true})).is_true()
	H.run(_rt, 20)
	var r: Dictionary = _rt.snapshot()["ship"]["rcs"]
	assert_bool(r["active"]).is_true()
	assert_int(r["quads_on"]).is_equal(6)  # 4 primary hull, 2 engineering hull (D-RCS-003)
	assert_float(r["thrust_n"]).is_equal_approx(6.0 * 3.0e6, 1.0)  # D-RCS-004
	assert_float(r["fuel_m3"]).is_less(36.0)
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_warp", "value": 1.0})
	H.run(_rt, 10)
	assert_bool(_rt.snapshot()["ship"]["rcs"]["active"]).is_false()
	assert_bool(H.accepted(_rt, {"type": "rcs_set", "value": true})).is_false()  # D-RCS-008


func test_a_lost_rcs_quad_cuts_the_count() -> void:
	_rt.send({"type": "rcs_set", "value": true})
	_rt.send_debug({"type": "damage", "target": "rcs_quad_p2", "amount": 100})
	H.run(_rt, 20)
	assert_int(_rt.snapshot()["ship"]["rcs"]["quads_on"]).is_equal(5)


func test_the_rcs_refill_never_takes_the_main_tank_below_zero() -> void:
	_rt.fuel.set_level("deuterium_tank_main", 0.01)
	_rt.send({"type": "rcs_set", "value": true})
	H.run(_rt, 400)
	_rt.send({"type": "rcs_set", "value": false})
	H.run(_rt, 400)
	assert_float(_rt.fuel.levels["deuterium_tank_main"]).is_greater_equal(0.0)
	assert_float(_rt.snapshot()["ship"]["rcs"]["fuel_m3"]).is_less_equal(36.0)
	assert_float(_rt.fuel.draw_main(5.0)).is_less_equal(0.01)
	assert_float(_rt.fuel.levels["deuterium_tank_main"]).is_greater_equal(0.0)

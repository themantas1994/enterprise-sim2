extends GdUnitTestSuite
## Phase 9 L1 (A7): DeflectorBeamModel, the pure model of the navigational deflector beam strip.

const NAV := ["navdef_gen_1", "navdef_gen_2", "navdef_gen_3"]


func _snap(d: Dictionary = {}, over: Dictionary = {}) -> Dictionary:
	var dd := {"gens_on": 2, "output_pct": 40.0, "mw": 90.0, "steer_deg": 0.0, "saucer_units_on": 0, "sensor_mode": "wide", "blind": false,
		"sensors": {
			"sensor_subspace": {"usable": true, "quality": 1.0},
			"sensor_gravimetric": {"usable": true, "quality": 1.0},
			"sensor_longrange": {"usable": true, "quality": 1.0}}}
	dd.merge(d, true)
	var s := {"ship": {"deflector": dd, "propulsion": {"warp": 6.0}, "fuel": {"bussard_on": false, "bussard_rate_m3h": 0.0, "bussard_tank_m3": 1.0},
		"tractor": {"held": false}}, "components": {"nav_deflector": {"state": "ok", "integrity": 100.0}}}
	return _deep(s, over)


func _deep(a: Dictionary, b: Dictionary) -> Dictionary:
	for k: Variant in b:
		if a.has(k) and typeof(a[k]) == TYPE_DICTIONARY and typeof(b[k]) == TYPE_DICTIONARY:
			a[k] = _deep(a[k], b[k])
		else:
			a[k] = b[k]
	return a


func test_empty_snapshot_is_a_valid_idle_still_picture() -> void:
	var m := DeflectorBeamModel.view({}, {})
	assert_str(m["state"]).is_equal("idle")
	assert_bool(m["empty"]).is_true()
	assert_float(m["beam_len"]).is_equal(0.0)
	assert_int((m["gens"] as Array).size()).is_equal(3)
	assert_int((m["sensors"] as Array).size()).is_equal(3)
	assert_int(m["particles"]).is_equal(0)


func test_garbage_input_never_throws() -> void:
	var m := DeflectorBeamModel.view({"ship": {"deflector": "x", "fuel": 3, "propulsion": []}, "components": 5}, {"ship": 1})
	assert_str(m["state"]).is_equal("idle")


func test_idle_with_no_generators() -> void:
	var m := DeflectorBeamModel.view(_snap({"gens_on": 0, "output_pct": 0.0, "mw": 0.0}))
	assert_str(m["state"]).is_equal("idle")
	assert_float(m["beam_len"]).is_equal(0.0)
	assert_str((m["gens"] as Array)[0]["state"]).is_equal("off")


func test_normal_beam_follows_output_and_generator_marks() -> void:
	var lo := DeflectorBeamModel.view(_snap({"gens_on": 1, "output_pct": 20.0}))
	var hi := DeflectorBeamModel.view(_snap({"gens_on": 3, "output_pct": 45.0}))
	assert_str(lo["state"]).is_equal("normal")
	assert_float(hi["beam_len"]).is_greater(lo["beam_len"])
	assert_float(hi["beam_w"]).is_greater(lo["beam_w"])
	assert_str((hi["gens"] as Array)[2]["state"]).is_equal("on")
	assert_str((lo["gens"] as Array)[1]["state"]).is_equal("off")


func test_narrow_mode_beam_is_thinner_and_the_blind_line_moves() -> void:
	var w := DeflectorBeamModel.view(_snap({"sensor_mode": "wide", "output_pct": 40.0}))
	var n := DeflectorBeamModel.view(_snap({"sensor_mode": "narrow", "output_pct": 40.0}))
	assert_float(w["limit"]).is_equal(55.0)    # D-NAVD-010
	assert_float(n["limit"]).is_equal(70.0)    # D-NAVD-015
	assert_float(n["beam_w"]).is_less(w["beam_w"])


func test_steering_is_clamped_to_the_servo_range() -> void:
	var m := DeflectorBeamModel.view(_snap({"steer_deg": 12.0}))
	assert_float(m["steer"]).is_equal(7.2)       # D-NAVD-012
	assert_float(m["steer_frac"]).is_equal(1.0)
	assert_float(DeflectorBeamModel.view(_snap({"steer_deg": -3.6}))["steer_frac"]).is_equal(-0.5)


func test_stressed_near_the_blind_line() -> void:
	var m := DeflectorBeamModel.view(_snap({"output_pct": 52.0}))
	assert_str(m["state"]).is_equal("stressed")
	assert_bool(m["blind"]).is_false()


func test_failed_when_blind_and_sensors_show_hollow() -> void:
	var m := DeflectorBeamModel.view(_snap({"output_pct": 80.0, "blind": true, "sensors": {
		"sensor_subspace": {"usable": false, "quality": 0.2}, "sensor_gravimetric": {"usable": false, "quality": 0.0},
		"sensor_longrange": {"usable": true, "quality": 1.0}}}))
	assert_str(m["state"]).is_equal("failed")
	var s: Array = m["sensors"]
	assert_str(s[0]["status"]).is_equal("blind")
	assert_bool(s[0]["hollow"]).is_true()
	assert_str(s[2]["status"]).is_equal("ok")
	assert_int(m["blind_count"]).is_equal(2)


func test_a_lost_generator_is_a_dashed_mark_and_fails_the_picture() -> void:
	var over := {"components": {"navdef_gen_2": {"state": "destroyed", "integrity": 0.0}}}
	var m := DeflectorBeamModel.view(_snap({"gens_on": 2}, over))
	assert_str((m["gens"] as Array)[1]["state"]).is_equal("lost")
	assert_str(m["state"]).is_equal("failed")


func test_a_lost_sensor_is_not_called_blind() -> void:
	var m := DeflectorBeamModel.view(_snap({"sensors": {"sensor_subspace": {"usable": false, "quality": 0.0}}}))
	assert_str((m["sensors"] as Array)[0]["status"]).is_equal("lost")


func test_lost_when_the_deflector_is_gone() -> void:
	var m := DeflectorBeamModel.view(_snap({"gens_on": 0, "output_pct": 0.0}, {"components": {"nav_deflector": {"state": "destroyed", "integrity": 0.0}}}))
	assert_str(m["state"]).is_equal("lost")
	var all := DeflectorBeamModel.view(_snap({"gens_on": 0}, {"components": {
		"navdef_gen_1": {"state": "cut"}, "navdef_gen_2": {"state": "cut"}, "navdef_gen_3": {"state": "destroyed"}}}))
	assert_str(all["state"]).is_equal("lost")


func test_trend_from_the_previous_snapshot() -> void:
	assert_int(DeflectorBeamModel.view(_snap({"output_pct": 50.0}), _snap({"output_pct": 40.0}))["trend"]).is_equal(1)
	assert_int(DeflectorBeamModel.view(_snap({"output_pct": 30.0}), _snap({"output_pct": 40.0}))["trend"]).is_equal(-1)
	assert_int(DeflectorBeamModel.view(_snap({"output_pct": 30.0}), {})["trend"]).is_equal(0)


func test_bussard_streams_only_while_on_and_has_a_shape_for_the_still() -> void:
	var off := DeflectorBeamModel.view(_snap())
	var on := DeflectorBeamModel.view(_snap({}, {"ship": {"fuel": {"bussard_on": true, "bussard_rate_m3h": 0.4}}}))
	assert_bool(off["bussard"]["on"]).is_false()
	assert_int(off["particles"]).is_equal(0)
	assert_bool(on["bussard"]["on"]).is_true()
	assert_int(on["particles"]).is_greater(0)
	assert_int(on["particles"]).is_less_equal(10)
	assert_int(on["bussard"]["chevrons"]).is_equal(3)


func test_reduced_motion_is_a_still_model_with_the_same_information() -> void:
	var s := _snap({"output_pct": 80.0, "blind": true}, {"ship": {"fuel": {"bussard_on": true}}})
	var live := DeflectorBeamModel.view(s)
	var still := DeflectorBeamModel.view(s, {}, {"reduced": true})
	assert_bool(still["motion"]).is_false()
	assert_int(still["particles"]).is_equal(0)
	assert_bool(still["flicker"]).is_false()
	for k in ["state", "beam_len", "beam_w", "limit", "blind_count"]:
		assert_that(still[k]).is_equal(live[k])
	assert_bool(still["bussard"]["on"]).is_true()    # chevrons carry it


func test_degraded_drops_particles_and_flicker_but_keeps_motion_of_the_clock() -> void:
	var s := _snap({"output_pct": 80.0, "blind": true}, {"ship": {"fuel": {"bussard_on": true}}})
	var live := DeflectorBeamModel.view(s)
	var m := DeflectorBeamModel.view(s, {}, {"degraded": true})
	assert_bool(live["flicker"]).is_true()
	assert_bool(m["flicker"]).is_false()
	assert_int(m["particles"]).is_equal(0)


func test_hidden_wants_no_particles() -> void:
	var s := _snap({}, {"ship": {"fuel": {"bussard_on": true}}})
	assert_int(DeflectorBeamModel.view(s, {}, {"hidden": true})["particles"]).is_equal(0)


func test_the_model_is_pure_and_never_sends() -> void:
	var src := FileAccess.get_file_as_string("res://ui/anim/deflector_beam_model.gd")
	assert_bool(src.contains("send(")).is_false()

extends GdUnitTestSuite
## Phase 9 L1 (A8): WeaponsModel, the pure model of the phaser and torpedo charge strip.


func _deep(a: Dictionary, b: Dictionary) -> Dictionary:
	for k: Variant in b:
		if a.has(k) and typeof(a[k]) == TYPE_DICTIONARY and typeof(b[k]) == TYPE_DICTIONARY:
			a[k] = _deep(a[k], b[k])
		else:
			a[k] = b[k]
	return a


func _t(usable: bool, loaded: int, primed: bool = false, armed: bool = false, reload: float = 0.0) -> Dictionary:
	return {"usable": usable, "loaded": loaded, "primed": primed, "armed": armed, "reload_s": reload}


func _snap(over: Dictionary = {}) -> Dictionary:
	var s := {"ship": {"weapons": {
		"phasers": {"standby": "partial", "arrays_on": 6, "mw": 20.0, "charge": 0.8},
		"torpedoes": {"fwd": _t(true, 6), "aft": _t(true, 4), "saucer": _t(false, 0), "stock": 275}}},
		"components": {}}
	return _deep(s, over)


func test_empty_snapshot_is_a_valid_idle_still_picture() -> void:
	var m := WeaponsModel.view({}, {})
	assert_str(m["state"]).is_equal("idle")
	assert_bool(m["empty"]).is_true()
	assert_int((m["arrays"] as Array).size()).is_equal(12)
	assert_int((m["launchers"] as Array).size()).is_equal(3)
	assert_bool(m["shot"]).is_false()


func test_garbage_input_never_throws() -> void:
	var m := WeaponsModel.view({"ship": {"weapons": {"phasers": 3, "torpedoes": "x"}}, "components": []}, {"ship": 7})
	assert_str(m["state"]).is_equal("idle")


func test_idle_when_cold_and_empty() -> void:
	var m := WeaponsModel.view(_snap({"ship": {"weapons": {"phasers": {"standby": "cold", "arrays_on": 0, "mw": 0.0, "charge": 0.0},
		"torpedoes": {"fwd": _t(true, 0), "aft": _t(true, 0)}}}}))
	assert_str(m["state"]).is_equal("idle")
	assert_str(m["phasers"]["outline"]).is_equal("dashed")


func test_normal_arrays_lit_and_standby_outline() -> void:
	var m := WeaponsModel.view(_snap())
	assert_str(m["state"]).is_equal("normal")
	var lit := 0
	for a: Dictionary in m["arrays"]:
		if a["state"] == "lit":
			lit += 1
	assert_int(lit).is_equal(6)
	assert_str(m["phasers"]["outline"]).is_equal("thin")
	assert_float(m["phasers"]["charge"]).is_equal_approx(0.8, 1e-6)
	var full := WeaponsModel.view(_snap({"ship": {"weapons": {"phasers": {"standby": "full", "arrays_on": 12}}}}))
	assert_str(full["phasers"]["outline"]).is_equal("thick")
	assert_int(full["phasers"]["arrays_on"]).is_equal(12)
	assert_int(m["stock"]).is_equal(275)


func test_launcher_marks_and_icons_are_distinct_shapes() -> void:
	var m := WeaponsModel.view(_snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 10, true, false), "aft": _t(true, 3, true, true)}}}}))
	var l: Array = m["launchers"]
	assert_int(l[0]["loaded"]).is_equal(10)
	assert_str(l[0]["icon"]).is_equal("primed")
	assert_str(l[1]["icon"]).is_equal("armed")
	assert_str(l[2]["icon"]).is_equal("none")
	assert_str(l[2]["status"]).is_equal("closed")      # unusable but not damaged: dashed, not a fault


func test_stressed_when_a_launcher_is_armed() -> void:
	var m := WeaponsModel.view(_snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 6, true, true)}}}}))
	assert_str(m["state"]).is_equal("stressed")


func test_reload_is_a_draining_fraction() -> void:
	var m := WeaponsModel.view(_snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 5, false, false, 2.5)}}}}))
	assert_float(m["launchers"][0]["reload_frac"]).is_equal_approx(0.5, 1e-6)    # 5 s reload, D-TORP-013
	assert_float(WeaponsModel.view(_snap())["launchers"][0]["reload_frac"]).is_equal(0.0)


func test_a_shot_only_when_loaded_fell_between_snapshots() -> void:
	var before := _snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 6, true, true)}}}})
	var after := _snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 5, false, false, 5.0)}}}})
	var m := WeaponsModel.view(after, before)
	assert_bool(m["shot"]).is_true()
	assert_bool(m["launchers"][0]["shot"]).is_true()
	assert_int(m["launchers"][0]["shots"]).is_equal(1)
	assert_bool(m["launchers"][1]["shot"]).is_false()
	assert_bool(WeaponsModel.view(after, {})["shot"]).is_false()                  # first snapshot: none
	assert_bool(WeaponsModel.view(before, after)["shot"]).is_false()              # loading is not a shot
	assert_bool(WeaponsModel.view(after, after)["shot"]).is_false()
	assert_str(m["state"]).is_equal("stressed")                                   # a shot is the busiest moment


func test_volley_counts_every_torpedo_lost() -> void:
	var m := WeaponsModel.view(_snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 2)}}}}), _snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 6)}}}}))
	assert_int(m["launchers"][0]["shots"]).is_equal(4)


func test_failed_with_a_lost_array_or_launcher() -> void:
	var dead := {"state": "destroyed", "integrity": 0.0}
	var a := WeaponsModel.view(_snap({"components": {"phaser_arr_03": dead}}))
	assert_str(a["state"]).is_equal("failed")
	assert_str(a["arrays"][2]["state"]).is_equal("lost")
	assert_int(a["lost_arrays"]).is_equal(1)
	var l := WeaponsModel.view(_snap({"components": {"torpedo_launcher_aft": dead}}))
	assert_str(l["state"]).is_equal("failed")
	assert_str(l["launchers"][1]["status"]).is_equal("lost")


func test_lost_when_no_weapon_works() -> void:
	var dead := {"state": "destroyed", "integrity": 0.0}
	var comps := {"phaser_array": dead, "torpedo_launcher_fwd": dead, "torpedo_launcher_aft": dead, "torpedo_launcher_saucer": dead}
	var m := WeaponsModel.view(_snap({"components": comps}))
	assert_str(m["state"]).is_equal("lost")


func test_reduced_motion_is_a_still_model_with_the_same_information() -> void:
	var before := _snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 6)}}}})
	var after := _snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 5, false, false, 5.0)}}}})
	var live := WeaponsModel.view(after, before)
	var still := WeaponsModel.view(after, before, {"reduced": true})
	assert_bool(still["motion"]).is_false()
	assert_bool(still["flicker"]).is_false()
	assert_bool(still["shot"]).is_true()      # the streak is a shape, it stays
	for k in ["state", "shot", "stock"]:
		assert_that(still[k]).is_equal(live[k])
	assert_bool(live["flicker"]).is_true()


func test_degraded_and_hidden_have_no_flicker() -> void:
	var s := _snap({"ship": {"weapons": {"torpedoes": {"fwd": _t(true, 6, true, true)}}}})
	assert_bool(WeaponsModel.view(s, {}, {"degraded": true})["flicker"]).is_false()
	assert_bool(WeaponsModel.view(s, {}, {"hidden": true})["flicker"]).is_false()
	assert_int(WeaponsModel.view(s)["particles"]).is_equal(0)


func test_the_model_is_pure_and_never_sends() -> void:
	assert_bool(FileAccess.get_file_as_string("res://ui/anim/weapons_model.gd").contains("send(")).is_false()

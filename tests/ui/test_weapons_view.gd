extends GdUnitTestSuite
## Phase 9 L1 (A8): WeaponsView, the animated phaser and torpedo strip of the Weapons panel.

const SET_PATH := "user://test_weapons_view_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _view(compact: bool = true) -> WeaponsView:
	var v: WeaponsView = auto_free(WeaponsView.new())
	v.compact = compact
	v.size = Vector2(640, 200)
	add_child(v)
	return v


func _t(usable: bool, loaded: int, primed: bool = false, armed: bool = false, reload: float = 0.0) -> Dictionary:
	return {"usable": usable, "loaded": loaded, "primed": primed, "armed": armed, "reload_s": reload}


func _snap(phasers: Dictionary = {}, fwd: Dictionary = {}, comps: Dictionary = {}) -> Dictionary:
	var p := {"standby": "partial", "arrays_on": 6, "mw": 20.0, "charge": 0.8}
	p.merge(phasers, true)
	return {"ship": {"weapons": {"phasers": p, "torpedoes": {"fwd": fwd if not fwd.is_empty() else _t(true, 6), "aft": _t(true, 4), "saucer": _t(false, 0), "stock": 275}}}, "components": comps}


func test_builds_with_an_empty_snapshot_and_draws() -> void:
	var v := _view()
	await await_idle_frame()
	assert_str(v.model()["state"]).is_equal("idle")
	assert_int(v.particle_count()).is_equal(0)


func test_every_state_applies_and_paints() -> void:
	var v := _view()
	var dead := {"state": "destroyed", "integrity": 0.0}
	var table := {
		"idle": {"ship": {"weapons": {"phasers": {"standby": "cold", "arrays_on": 0, "mw": 0.0, "charge": 0.0},
			"torpedoes": {"fwd": _t(true, 0), "aft": _t(true, 0), "saucer": _t(false, 0), "stock": 275}}}},
		"normal": _snap(),
		"stressed": _snap({}, _t(true, 6, true, true)),
		"failed": _snap({}, {}, {"phaser_arr_02": dead}),
		"lost": _snap({}, {}, {"phaser_array": dead, "torpedo_launcher_fwd": dead, "torpedo_launcher_aft": dead, "torpedo_launcher_saucer": dead}),
	}
	for k: String in table:
		v.apply(table[k])
		assert_str(v.model()["state"]).is_equal(k)
		await await_idle_frame()


func test_a_shot_shows_for_one_snapshot_pair() -> void:
	var v := _view()
	v.apply(_snap({}, _t(true, 6, true, true)))
	assert_bool(v.model()["shot"]).is_false()
	v.apply(_snap({}, _t(true, 5, false, false, 5.0)))
	assert_bool(v.model()["shot"]).is_true()
	await await_idle_frame()
	v.apply(_snap({}, _t(true, 5, false, false, 4.0)))
	assert_bool(v.model()["shot"]).is_false()


func test_no_particles_in_any_mode() -> void:
	var v := _view()
	v.apply(_snap({}, _t(true, 6, true, true)))
	assert_int(v.particle_count()).is_equal(0)
	assert_int(v.particle_count()).is_less_equal(v.particle_budget())
	UiSettings.set_reduced_motion(true)
	assert_int(v.particle_count()).is_equal(0)
	v.perf.degraded = true
	v.refresh_particles()
	assert_int(v.particle_count()).is_equal(0)
	v.visible = false
	assert_int(v.particle_count()).is_equal(0)


func test_hidden_view_does_not_advance_its_clock() -> void:
	var v := _view()
	v.visible = false
	v._process(0.5)
	assert_float(v.clock.phase).is_equal(0.0)


func test_reduced_motion_and_degraded_models_do_not_flicker() -> void:
	var v := _view()
	var s := _snap({}, _t(true, 6, true, true))
	v.apply(s)
	assert_bool(v.model()["flicker"]).is_true()
	UiSettings.set_reduced_motion(true)
	v.apply(s)
	assert_bool(v.model()["flicker"]).is_false()
	UiSettings.set_reduced_motion(false)
	v.perf.degraded = true
	v.apply(s)
	assert_bool(v.model()["flicker"]).is_false()


func test_view_and_model_never_send_a_command() -> void:
	for path in ["res://ui/anim/weapons_view.gd", "res://ui/anim/weapons_model.gd"]:
		assert_bool(FileAccess.get_file_as_string(path).contains("send(")).is_false()

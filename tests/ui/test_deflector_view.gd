extends GdUnitTestSuite
## Phase 9 L1 (A7): DeflectorView, the animated beam strip of the Deflector panel.

const SET_PATH := "user://test_deflector_view_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _view(compact: bool = true) -> DeflectorView:
	var v: DeflectorView = auto_free(DeflectorView.new())
	v.compact = compact
	v.size = Vector2(640, 200)
	add_child(v)
	return v


func _snap(d: Dictionary = {}, fuel: Dictionary = {}, comps: Dictionary = {}) -> Dictionary:
	var dd := {"gens_on": 2, "output_pct": 40.0, "mw": 90.0, "steer_deg": 2.0, "saucer_units_on": 0, "sensor_mode": "wide", "blind": false,
		"sensors": {"sensor_subspace": {"usable": true, "quality": 1.0}, "sensor_gravimetric": {"usable": true, "quality": 1.0}, "sensor_longrange": {"usable": true, "quality": 1.0}}}
	dd.merge(d, true)
	var f := {"bussard_on": false, "bussard_rate_m3h": 0.0, "bussard_tank_m3": 1.0}
	f.merge(fuel, true)
	return {"ship": {"deflector": dd, "fuel": f, "propulsion": {"warp": 6.0}, "tractor": {"held": false}}, "components": comps}


func test_builds_with_an_empty_snapshot_and_draws() -> void:
	var v := _view()
	await await_idle_frame()
	assert_str(v.model()["state"]).is_equal("idle")
	assert_int(v.particle_count()).is_equal(0)


func test_every_state_applies_and_paints() -> void:
	var v := _view()
	var table := {
		"idle": _snap({"gens_on": 0, "output_pct": 0.0}),
		"normal": _snap(),
		"stressed": _snap({"output_pct": 52.0}),
		"failed": _snap({"output_pct": 80.0, "blind": true, "sensors": {"sensor_subspace": {"usable": false, "quality": 0.0}}}),
		"lost": _snap({"gens_on": 0, "output_pct": 0.0}, {}, {"nav_deflector": {"state": "destroyed", "integrity": 0.0}}),
	}
	for k: String in table:
		v.apply(table[k])
		assert_str(v.model()["state"]).is_equal(k)
		await await_idle_frame()


func test_bussard_particles_stay_in_the_budget_and_follow_the_freeze_rules() -> void:
	var v := _view()
	v.apply(_snap({}, {"bussard_on": true, "bussard_rate_m3h": 0.5}))
	assert_int(v.particle_count()).is_greater(0)
	assert_int(v.particle_count()).is_less_equal(AnimView.PARTICLES_COMPACT)
	var full := _view(false)
	full.apply(_snap({}, {"bussard_on": true}))
	assert_int(full.particle_count()).is_less_equal(AnimView.PARTICLES_FULL)
	v.apply(_snap({}, {"bussard_on": false}))
	assert_int(v.particle_count()).is_equal(0)
	v.apply(_snap({}, {"bussard_on": true}))
	UiSettings.set_reduced_motion(true)
	assert_int(v.particle_count()).is_equal(0)
	UiSettings.set_reduced_motion(false)
	assert_int(v.particle_count()).is_greater(0)
	v.perf.degraded = true
	v.refresh_particles()
	assert_int(v.particle_count()).is_equal(0)
	v.perf.reset()
	v.refresh_particles()
	v.visible = false
	assert_int(v.particle_count()).is_equal(0)


func test_hidden_view_does_not_advance_its_clock() -> void:
	var v := _view()
	v.visible = false
	v._process(0.5)
	assert_float(v.clock.phase).is_equal(0.0)


func test_reduced_motion_and_degraded_models_are_still() -> void:
	var v := _view()
	var s := _snap({"output_pct": 80.0, "blind": true})
	UiSettings.set_reduced_motion(true)
	v.apply(s)
	assert_bool(v.model()["flicker"]).is_false()
	assert_bool(v.model()["motion"]).is_false()
	UiSettings.set_reduced_motion(false)
	v.perf.degraded = true
	v.apply(s)
	assert_bool(v.model()["flicker"]).is_false()


func test_view_and_model_never_send_a_command() -> void:
	for path in ["res://ui/anim/deflector_view.gd", "res://ui/anim/deflector_beam_model.gd"]:
		assert_bool(FileAccess.get_file_as_string(path).contains("send(")).is_false()

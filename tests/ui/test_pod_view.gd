extends GdUnitTestSuite
## Phase 9 L1 (A9): PodView, the animated antimatter pod containment strip of the Fuel panel.

const SET_PATH := "user://test_pod_view_settings.cfg"
const DEAD := {"state": "destroyed", "integrity": 0.0}


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _view(compact: bool = true) -> PodView:
	var v: PodView = auto_free(PodView.new())
	v.compact = compact
	v.size = Vector2(640, 200)
	add_child(v)
	return v


func _snap(fuel: Dictionary = {}, comps: Dictionary = {}) -> Dictionary:
	var f := {"antimatter_m3": 3000.0, "containment": 1.0, "pods_ejected": false, "generator_on": true}
	f.merge(fuel, true)
	var c := {"antimatter_containment": {"state": "ok", "power": 2.0, "integrity": 100.0}}
	for i in range(1, 31):
		c["antimatter_pod_%02d" % i] = {"state": "ok", "integrity": 100.0}
	c.merge(comps, true)
	return {"ship": {"fuel": f}, "components": c}


func test_builds_with_an_empty_snapshot_and_draws() -> void:
	var v := _view()
	await await_idle_frame()
	assert_str(v.model()["state"]).is_equal("idle")
	assert_int((v.model()["pods"] as Array).size()).is_equal(30)
	assert_int(v.particle_count()).is_equal(0)


func test_every_state_applies_and_paints() -> void:
	var v := _view()
	var table := {
		"idle": _snap({"antimatter_m3": 0.0}),
		"normal": _snap(),
		"stressed": _snap({"containment": 0.6}),
		"failed": _snap({}, {"antimatter_pod_03": DEAD}),
		"lost": _snap({"pods_ejected": true, "containment": 0.0, "antimatter_m3": 0.0}),
	}
	for k: String in table:
		v.apply(table[k])
		assert_str(v.model()["state"]).is_equal(k)
		await await_idle_frame()
	v.unit = "MW"
	v.apply(_snap({}, {"antimatter_containment": DEAD}))
	await await_idle_frame()
	v.apply(_snap({}, {"antimatter_containment": {"state": "unpowered", "power": 0.0}}))
	await await_idle_frame()
	assert_bool(v.model()["feed"]["on"]).is_false()


func test_no_particles_in_any_mode_and_inside_the_budget() -> void:
	var v := _view()
	v.apply(_snap({"containment": 0.5}))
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
	var s := _snap({"containment": 0.5})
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
	for path in ["res://ui/anim/pod_view.gd", "res://ui/anim/pod_model.gd"]:
		assert_bool(FileAccess.get_file_as_string(path).contains("send(")).is_false()

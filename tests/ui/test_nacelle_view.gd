extends GdUnitTestSuite
## Phase 9 A6: NacelleView builds, applies every state, has no particles and never sends a command.

const F := preload("res://tests/ui/anim_fixtures.gd")
const SET_PATH := "user://test_nacelle_view_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _view() -> NacelleView:
	var v: NacelleView = auto_free(NacelleView.new())
	v.compact = true
	v.size = Vector2(640, 160)
	add_child(v)
	return v


func _snap(port: Dictionary = {}, top: Dictionary = {}, warp: float = 8.0) -> Dictionary:
	var side := {"attached": true, "coils_ok": 18, "inj_hz": 50.0, "inj_open_ns": 40.0, "inj_alarm": false, "injectors_closed": false, "plasma_flow": 0.8, "coil_heat": 0.2, "wear": 0.0}
	var p := side.duplicate()
	p.merge(port, true)
	var nac := {"shape": "intact", "retune": "none", "port": p, "stbd": side}
	nac.merge(top, true)
	return F.snap({"ship": {"nacelles": nac, "propulsion": {"warp": warp}}})


func test_builds_and_every_state_applies() -> void:
	var v := _view()
	var still := {"inj_hz": 0.0, "plasma_flow": 0.0, "coils_ok": 18, "coil_heat": 0.0}
	var table := {
		"idle": _snap(still, {"stbd": still}, 0.0), "normal": _snap(), "stressed": _snap({"coils_ok": 14, "inj_alarm": true}),
		"failed": _snap({"coil_heat": 0.95}), "lost": _snap({"attached": false, "coils_ok": 0}, {"shape": "altered"}, 0.0),
	}
	for n: String in table:
		v.apply(table[n])
		assert_str(str(v.model()["state"])).is_equal(n)
		await await_idle_frame()
	v.apply({})
	assert_str(str(v.model()["state"])).is_equal("idle")


func test_no_particles_in_any_state_or_mode() -> void:
	var v := _view()
	v.apply(_snap({"coils_ok": 14}))
	assert_int(v.particle_count()).is_equal(0)
	assert_int(v.particle_budget()).is_equal(AnimView.PARTICLES_COMPACT)
	UiSettings.set_reduced_motion(true)
	assert_int(v.particle_count()).is_equal(0)
	assert_bool(v.model()["sweep"]).is_false()
	UiSettings.set_reduced_motion(false)
	assert_bool(v.model()["sweep"]).is_true()
	v.visible = false
	assert_int(v.particle_count()).is_equal(0)


func test_degraded_view_has_no_sweep() -> void:
	var v := _view()
	v.perf.degraded = true
	v.apply(_snap())
	assert_bool(v.model()["sweep"]).is_false()


func test_hidden_view_does_not_advance_its_clock() -> void:
	var v := _view()
	v.visible = false
	v._process(1.0)
	assert_float(v.clock.phase).is_equal(0.0)


func test_view_and_model_never_send_a_command() -> void:
	for path: String in ["res://ui/anim/nacelle_view.gd", "res://ui/anim/nacelle_model.gd"]:
		var src := FileAccess.get_file_as_string(path)
		assert_bool(src.contains("send(")).override_failure_message(path).is_false()
		assert_bool(src.contains("send_ctl")).override_failure_message(path).is_false()

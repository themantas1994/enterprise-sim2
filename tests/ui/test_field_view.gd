extends GdUnitTestSuite
## Phase 9 A5: FieldView builds, applies every state, has no particles and never sends a command.

const F := preload("res://tests/ui/anim_fixtures.gd")
const SET_PATH := "user://test_field_view_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _view(compact: bool = true) -> FieldView:
	var v: FieldView = auto_free(FieldView.new())
	v.compact = compact
	v.size = Vector2(640, 160)
	add_child(v)
	return v


func _snap(over: Dictionary) -> Dictionary:
	var s := {"ladder": 0, "sif_lost": 0, "idf_lost": 0, "sif_strength": 1.0, "idf_strength": 1.0, "accel_ratio": 1.0, "speed_limit": 1.0,
		"degraded_hulls": {"sif": [], "idf": []}, "sif_backup_units_left": {"primary": 2, "secondary": 2}, "idf_backup_units_left": {"primary": 3, "secondary": 3}}
	s.merge(over, true)
	return F.snap({"ship": {"sif_idf": s}})


func test_builds_and_every_state_applies() -> void:
	var v := _view()
	var want := {"idle": {"sif_strength": 0.0, "idf_strength": 0.0}, "normal": {}, "stressed": {"sif_lost": 1},
		"failed": {"ladder": 2, "sif_lost": 3, "sif_strength": 0.4}, "lost": {"ladder": 3, "sif_lost": 5, "sif_strength": 0.0}}
	for n: String in want:
		v.apply(_snap(want[n]))
		assert_str(str(v.model()["state"])).is_equal(n)
		await await_idle_frame()
	v.apply({})
	assert_str(str(v.model()["state"])).is_equal("idle")


func test_no_particles_in_any_state_or_mode() -> void:
	var v := _view()
	v.apply(_snap({"ladder": 2, "sif_lost": 3, "sif_strength": 0.4}))
	assert_int(v.particle_count()).is_equal(0)
	assert_int(v.particle_count()).is_less_equal(v.particle_budget())
	UiSettings.set_reduced_motion(true)
	assert_int(v.particle_count()).is_equal(0)
	assert_bool(v.model()["pulse"]).is_false()
	UiSettings.set_reduced_motion(false)
	assert_bool(v.model()["pulse"]).is_true()
	v.visible = false
	assert_int(v.particle_count()).is_equal(0)


func test_degraded_view_stops_the_pulse_on_the_next_snapshot() -> void:
	var v := _view()
	v.perf.degraded = true
	v.apply(_snap({"sif_lost": 1}))
	assert_bool(v.model()["pulse"]).is_false()


func test_hidden_view_does_not_advance_its_clock() -> void:
	var v := _view()
	v.visible = false
	v._process(1.0)
	assert_float(v.clock.phase).is_equal(0.0)


func test_view_and_model_never_send_a_command() -> void:
	for path: String in ["res://ui/anim/field_view.gd", "res://ui/anim/field_model.gd"]:
		var src := FileAccess.get_file_as_string(path)
		assert_bool(src.contains("send(")).override_failure_message(path).is_false()
		assert_bool(src.contains("send_ctl")).override_failure_message(path).is_false()

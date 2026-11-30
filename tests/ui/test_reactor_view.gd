extends GdUnitTestSuite
## Phase 9 A3: ReactorView, the fusion reactor strip. Snapshots only; no particles.

const F := preload("res://tests/ui/anim_fixtures.gd")
const R := preload("res://tests/ui/test_reactor_model.gd")
const SET_PATH := "user://test_reactor_view_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _view() -> ReactorView:
	var v: ReactorView = auto_free(ReactorView.new())
	v.size = Vector2(760, 206)
	add_child(v)
	return v


func _snap(main: Dictionary, s1: Dictionary = {}, s2: Dictionary = {}, spares: String = "standby", aux1: String = "off") -> Dictionary:
	var a := R._group("impulse_saucer_1", 2, "cold", 0.0, 800.0) if s1.is_empty() else s1
	var b := R._group("impulse_saucer_2", 2, "cold", 0.0, 800.0) if s2.is_empty() else s2
	return F.snap({"ship": {"reactors": R._reactors(main, a, b, spares, aux1)}})


func test_states_light_the_expected_lamps() -> void:
	var v := _view()
	v.apply(_snap(R._group("impulse_main", 4, "online", 600.0, 1200.0)))
	assert_str(v.group_level(0)).is_equal("normal")
	assert_int(v.lit_lamps(0)).is_equal(12)
	assert_int(v.lit_lamps(1)).is_equal(0)
	v.apply(_snap(R._group("impulse_main", 4, "online", 600.0, 900.0, [2])))
	assert_int(v.lit_lamps(0)).is_equal(9)
	assert_int(v.failed_engines(0)).is_equal(1)
	v.apply(_snap(R._group("impulse_main", 4, "online", 1500.0, 1200.0)))
	assert_bool(v.overload_ring(0)).is_true()
	v.apply(_snap(R._group("impulse_main", 4, "breach", 0.0, 1200.0)))
	assert_str(v.group_level(0)).is_equal("lost")
	assert_int(v.lit_lamps(0)).is_equal(0)


func test_spares_follow_the_alert_state() -> void:
	var v := _view()
	v.apply(_snap(R._group("impulse_main", 4, "online", 600.0, 1200.0), {}, {}, "hot_standby"))
	assert_array(v.spare_states()).is_equal(["hot_standby", "hot_standby", "hot_standby", "hot_standby"])


func test_empty_snapshot_draws_a_valid_picture() -> void:
	var v := _view()
	v.apply({})
	assert_str(v.group_level(0)).is_equal("idle")   # no reactors section: three idle groups
	assert_int(v.lit_lamps(0)).is_equal(0)


func test_no_particles_and_nothing_to_stop() -> void:
	var v := _view()
	v.apply(_snap(R._group("impulse_main", 4, "online", 1500.0, 1200.0)))
	assert_int(v.particle_count()).is_equal(0)
	assert_int(v.particle_budget()).is_equal(AnimView.PARTICLES_FULL)


func test_reduced_motion_and_degraded_keep_the_same_picture_information() -> void:
	var v := _view()
	v.apply(_snap(R._group("impulse_main", 4, "online", 1500.0, 1200.0)))
	UiSettings.set_reduced_motion(true)
	v.clock.hold = true
	assert_bool(v.overload_ring(0)).is_true()         # the ring stays, it only stops turning
	v.perf.degraded = true
	assert_int(v.lit_lamps(0)).is_equal(12)


func test_the_view_never_sends_a_command() -> void:
	for path in ["res://ui/anim/reactor_view.gd", "res://ui/anim/reactor_model.gd"]:
		var text := FileAccess.get_file_as_string(path)
		assert_bool(text.contains(".send(")).override_failure_message(path).is_false()
		assert_bool(text.contains("send_debug")).override_failure_message(path).is_false()

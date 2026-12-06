extends GdUnitTestSuite
## Phase 8 Task 5: FlowLine (Line2D + flow shader). The phase is a uniform set from script, never the engine clock.

const SET_PATH := "user://test_flow_line_settings.cfg"
const PTS := [Vector2(0, 0), Vector2(100, 0), Vector2(100, 50)]


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _line(kind: String = FlowLine.KIND_EPS) -> FlowLine:
	var l: FlowLine = auto_free(FlowLine.new())
	l.configure(PackedVector2Array(PTS), kind, 6.0)
	return l


func _param(l: FlowLine, name: String) -> Variant:
	return (l.material as ShaderMaterial).get_shader_parameter(name)


func test_apply_sets_state() -> void:
	var l := _line()
	var c := AnimClock.new()
	l.apply({"dir": 1, "rate": 0.5, "state": "overload"}, c)
	assert_int(l.shader_state()).is_equal(1)
	assert_int(int(_param(l, "state"))).is_equal(1)
	l.apply({"dir": 0, "rate": 0.0, "state": "dead"}, c)
	assert_int(l.shader_state()).is_equal(2)
	l.apply({"dir": 1, "rate": 0.5, "state": "ok"}, c)
	assert_int(l.shader_state()).is_equal(0)
	l.apply({"rate": 0.5, "state": "leak"}, c)
	assert_int(l.shader_state()).is_equal(3)
	l.apply({"rate": 0.0, "state": "isolated"}, c)
	assert_int(l.shader_state()).is_equal(4)
	l.apply({"rate": 0.5, "state": "nonsense"}, c)
	assert_int(l.shader_state()).is_equal(2)


func test_dir_reverses_speed() -> void:
	var l := _line()
	var c := AnimClock.new()
	l.apply({"dir": 1, "rate": 0.8, "state": "ok"}, c)
	var fwd := float(_param(l, "speed_k"))
	assert_float(fwd).is_greater(0.0)
	l.apply({"dir": -1, "rate": 0.8, "state": "ok"}, c)
	assert_float(float(_param(l, "speed_k"))).is_equal(-fwd)
	l.apply({"dir": 0, "rate": 0.8, "state": "ok"}, c)
	assert_float(float(_param(l, "speed_k"))).is_equal(0.0)


func test_speed_at_full_load_is_the_ledger_value_per_kind() -> void:
	# D-ANIM-003: dash periods per loop at rate 1.0 (whole numbers, so the pattern also repeats exactly at the loop wrap)
	var c := AnimClock.new()
	for pair in [[FlowLine.KIND_EPS, 6.0], [FlowLine.KIND_COOLANT, 4.0], [FlowLine.KIND_PLASMA, 9.0]]:
		var l := _line(pair[0])
		l.apply({"dir": 1, "rate": 1.0, "state": "ok"}, c)
		assert_float(float(_param(l, "speed_k"))).override_failure_message(pair[0]).is_equal(pair[1])
	# the core view's own kinds run at the EPS speed
	var m := _line(FlowLine.KIND_MATTER)
	m.apply({"dir": 1, "rate": 1.0, "state": "ok"}, c)
	assert_float(float(_param(m, "speed_k"))).is_equal(6.0)


func test_a_change_of_speed_does_not_move_the_dashes() -> void:
	var l := _line()
	var c := AnimClock.new()
	c.hold = true
	c.set_phase(0.5)
	l.apply({"dir": 1, "rate": 0.5, "state": "ok"}, c)
	var before := float(_param(l, "offset"))
	l.apply({"dir": 1, "rate": 1.0, "state": "ok"}, c)         # the load changes at the same phase: no jump
	assert_float(float(_param(l, "offset"))).is_equal_approx(before, 1e-9)
	var speed := float(_param(l, "speed_k"))
	c.set_phase(0.6)
	l.apply({"dir": 1, "rate": 1.0, "state": "ok"}, c)
	assert_float(float(_param(l, "offset"))).is_equal_approx(fposmod(before + speed * 0.1, 1.0), 1e-6)


func test_higher_load_flows_faster_and_overload_faster_still() -> void:
	var l := _line()
	var c := AnimClock.new()
	l.apply({"dir": 1, "rate": 0.3, "state": "ok"}, c)
	var slow := float(_param(l, "speed_k"))
	l.apply({"dir": 1, "rate": 1.0, "state": "ok"}, c)
	var fast := float(_param(l, "speed_k"))
	assert_float(fast).is_greater(slow)
	l.apply({"dir": 1, "rate": 1.0, "state": "overload"}, c)
	assert_float(float(_param(l, "speed_k"))).is_greater(fast)


func test_dead_and_isolated_do_not_flow() -> void:
	var l := _line()
	var c := AnimClock.new()
	l.apply({"dir": 1, "rate": 0.9, "state": "dead"}, c)
	assert_float(float(_param(l, "speed_k"))).is_equal(0.0)
	l.apply({"dir": 1, "rate": 0.9, "state": "isolated"}, c)
	assert_float(float(_param(l, "speed_k"))).is_equal(0.0)


func test_still_under_reduced_motion() -> void:
	var l := _line()
	var c := AnimClock.new()
	l.apply({"dir": 1, "rate": 0.5, "state": "ok"}, c)
	assert_bool(l.is_still()).is_false()
	assert_bool(bool(_param(l, "still"))).is_false()
	UiSettings.set_reduced_motion(true)
	l.apply({"dir": 1, "rate": 0.5, "state": "ok"}, c)
	assert_bool(l.is_still()).is_true()
	assert_bool(bool(_param(l, "still"))).is_true()
	# Direction survives in the still picture (chevrons point by the sign of speed_k).
	assert_float(float(_param(l, "speed_k"))).is_greater(0.0)


func test_a_held_clock_is_not_the_still_picture() -> void:
	var l := _line()
	var c := AnimClock.new()
	c.hold = true
	l.apply({"dir": 1, "rate": 0.5, "state": "ok"}, c)
	# A held clock (tests, screenshots) is a frozen phase, not the still picture: only reduced motion switches the look.
	assert_bool(l.is_still()).is_false()


func test_phase_is_script_driven() -> void:
	var l := _line()
	var c := AnimClock.new()
	c.hold = true
	c.set_phase(0.22)
	l.apply({"dir": 1, "rate": 0.5, "state": "ok"}, c)
	assert_float(float(_param(l, "offset"))).is_equal_approx(0.66, 0.0001)   # speed 3 periods x phase 0.22
	var a := [_param(l, "phase"), _param(l, "speed_k"), _param(l, "state"), _param(l, "still")]
	l.apply({"dir": 1, "rate": 0.5, "state": "ok"}, c)
	assert_array([_param(l, "phase"), _param(l, "speed_k"), _param(l, "state"), _param(l, "still")]).is_equal(a)


func test_empty_model_is_dead() -> void:
	var l := _line()
	l.apply({}, AnimClock.new())
	assert_int(l.shader_state()).is_equal(2)
	assert_float(float(_param(l, "speed_k"))).is_equal(0.0)


func test_kind_colours() -> void:
	assert_object(_param(_line(FlowLine.KIND_EPS), "color")).is_equal(TngTokens.PEACH)
	assert_object(_param(_line(FlowLine.KIND_COOLANT), "color")).is_equal(TngTokens.GREEN)
	assert_object(_param(_line(FlowLine.KIND_PLASMA), "color")).is_equal(TngTokens.AMBER)
	assert_object(_param(_line(FlowLine.KIND_MATTER), "color")).is_equal(TngTokens.PALE_BLUE)
	assert_object(_param(_line(FlowLine.KIND_ANTI), "color")).is_equal(TngTokens.SALMON)
	assert_object(_param(_line(FlowLine.KIND_FIELD), "color")).is_equal(TngTokens.LAVENDER)


func test_configure_sets_geometry() -> void:
	var l := _line()
	assert_int(l.points.size()).is_equal(3)
	assert_float(l.width).is_equal(6.0)
	assert_float(float(_param(l, "len_px"))).is_equal_approx(150.0, 0.01)
	assert_float(float(_param(l, "width_px"))).is_equal(6.0)


func test_shader_never_reads_the_engine_clock() -> void:
	var code := FileAccess.get_file_as_string("res://ui/anim/flow_line.gdshader")
	assert_str(code).is_not_empty()
	var re := RegEx.create_from_string("\\bTIME\\b")
	assert_object(re.search(code)).is_null()


func test_rounded_route_keeps_ends_and_smooths_corners() -> void:
	var route := PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 80), Vector2(200, 80)])
	var r := FlowLine.rounded(route, 20.0, 6)
	assert_vector(r[0]).is_equal(Vector2(0, 0))
	assert_vector(r[r.size() - 1]).is_equal(Vector2(200, 80))
	assert_int(r.size()).is_equal(2 + 2 * 7)
	var length := 0.0
	for i in range(1, r.size()):
		length += r[i].distance_to(r[i - 1])
	assert_float(length).is_less(280.0)       # shorter than the sharp polyline (100 + 80 + 100)
	assert_float(length).is_greater(250.0)
	for p in r:
		assert_bool(p.x >= 0.0 and p.x <= 200.0 and p.y >= 0.0 and p.y <= 80.0).is_true()
	# A radius larger than half a segment is clipped; a straight route or radius 0 is returned as is.
	var tight := FlowLine.rounded(PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)]), 50.0, 4)
	assert_bool(tight[1].distance_to(Vector2(5, 0)) < 0.001).is_true()
	assert_int(FlowLine.rounded(route, 0.0).size()).is_equal(4)
	assert_int(FlowLine.rounded(PackedVector2Array([Vector2(0, 0), Vector2(5, 5)]), 10.0).size()).is_equal(2)


func test_set_phase_only_moves_the_phase() -> void:
	var l := _line()
	var c := AnimClock.new()
	l.apply({"dir": 1, "rate": 0.5, "state": "ok"}, c)
	var k: Variant = _param(l, "speed_k")
	l.set_phase(0.6)
	assert_float(float(_param(l, "offset"))).is_equal_approx(0.8, 0.0001)   # speed 3 periods x phase 0.6
	assert_float(float(_param(l, "speed_k"))).is_equal(float(k))

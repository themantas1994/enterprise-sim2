extends GdUnitTestSuite
## Phase 9 A4: EpsHeatModel (pure), the spark marks and the heat tint of an EPS conduit on FlowLine and FlowMap.

const F := preload("res://tests/ui/anim_fixtures.gd")
const SET_PATH := "user://test_eps_heat_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _snap(id: String, temp: float, load_value: float, state: String = "ok") -> Dictionary:
	return F.snap({"components": {id: F.comp("conduit", state, {"temp": temp, "load": load_value, "power": 500.0})}})


func test_idle_conduit_is_cool_without_sparks() -> void:
	var m := EpsHeatModel.view(_snap("eps_trunk_a", 20.0, 0.0), "eps_trunk_a")
	assert_str(m["stage"]).is_equal("cool")
	assert_int(m["sparks"]).is_equal(0)
	assert_bool(m["dead"]).is_false()


func test_normal_load_has_no_sparks() -> void:
	var m := EpsHeatModel.view(_snap("eps_trunk_a", 30.0, 0.9), "eps_trunk_a")
	assert_int(m["sparks"]).is_equal(0)
	assert_bool(m["overload"]).is_false()


func test_stages_by_temperature() -> void:
	var table := [[20.0, "cool"], [40.0, "cool"], [50.0, "warm"], [79.0, "warm"], [80.0, "hot"], [100.0, "hot"], [500.0, "hot"]]
	for row in table:
		var m := EpsHeatModel.view(_snap("eps_trunk_a", float(row[0]), 0.5), "eps_trunk_a")
		assert_str(m["stage"]).override_failure_message("temp %s" % str(row[0])).is_equal(row[1])
	assert_float(EpsHeatModel.view(_snap("eps_trunk_a", 500.0, 0.5), "eps_trunk_a")["heat"]).is_equal(1.0)


func test_overload_sparks_grow_with_the_overload() -> void:
	var lo := EpsHeatModel.view(_snap("eps_trunk_a", 30.0, 1.02), "eps_trunk_a")
	var hi := EpsHeatModel.view(_snap("eps_trunk_a", 30.0, 1.4), "eps_trunk_a")
	assert_bool(lo["overload"]).is_true()
	assert_int(lo["sparks"]).is_between(1, 2)
	assert_int(hi["sparks"]).is_equal(EpsHeatModel.SPARKS_MAX)
	assert_float(hi["overload_amt"]).is_equal(1.0)


func test_a_conduit_nearly_at_its_heat_threshold_sparks_without_overload() -> void:
	var m := EpsHeatModel.view(_snap("eps_trunk_a", 95.0, 0.8), "eps_trunk_a")
	assert_bool(m["overload"]).is_false()
	assert_int(m["sparks"]).is_greater(0)


func test_lost_conduit_shows_nothing() -> void:
	for st in ["cut", "destroyed"]:
		var m := EpsHeatModel.view(_snap("eps_trunk_a", 300.0, 2.0, st), "eps_trunk_a")
		assert_bool(m["dead"]).is_true()
		assert_int(m["sparks"]).is_equal(0)


func test_unknown_id_and_empty_snapshot_are_valid() -> void:
	assert_bool(EpsHeatModel.view({}, "nope")["dead"]).is_true()
	assert_int(EpsHeatModel.view(_snap("eps_trunk_a", 90.0, 1.5), "other")["sparks"]).is_equal(0)


func test_flow_line_tint_and_sparks_follow_the_model() -> void:
	var line: FlowLine = auto_free(FlowLine.new())
	line.configure(PackedVector2Array([Vector2(0, 0), Vector2(200, 0)]), FlowLine.KIND_EPS, 8.0)
	add_child(line)
	line.set_heat(0.0)
	var cool := line.heat()
	line.set_heat(1.0)
	assert_float(cool).is_equal(0.0)
	assert_float(line.heat()).is_equal(1.0)
	line.set_sparks(4)
	assert_int(line.spark_count()).is_equal(4)
	assert_int(line.visible_sparks()).is_equal(4)   # no flicker before the first apply: the still picture
	line.set_sparks(0)
	assert_int(line.visible_sparks()).is_equal(0)


func test_sparks_flicker_while_moving_and_all_show_when_still() -> void:
	var line: FlowLine = auto_free(FlowLine.new())
	line.configure(PackedVector2Array([Vector2(0, 0), Vector2(300, 0)]), FlowLine.KIND_EPS, 8.0)
	add_child(line)
	line.set_sparks(6)
	var clock := AnimClock.new()
	clock.set_phase(0.3)
	line.apply({"dir": 1, "rate": 1.2, "state": FlowModel.S_OVERLOAD}, clock)
	var moving_marks := line.visible_sparks()
	assert_int(moving_marks).is_between(1, 5)           # some marks are in their off half-cycle
	UiSettings.set_reduced_motion(true)
	line.apply({"dir": 1, "rate": 1.2, "state": FlowModel.S_OVERLOAD}, clock)
	assert_int(line.visible_sparks()).is_equal(6)       # the still picture shows every mark


func test_flow_map_marks_an_overloaded_conduit_and_clears_it() -> void:
	var m: FlowMap = auto_free(FlowMap.new())
	m.size = Vector2(1120, 700)
	m.build(ShipData.read_file("res://ships/1701d.json"), FlowMap.load_layout(FlowMap.LAYOUT_PATH))
	add_child(m)
	m.apply(F.snap({"components": {"eps_sub_nacelle": {"load": 1.4, "temp": 90.0}}}))
	var line: FlowLine = m._lines["eps_sub_nacelle"]
	assert_int(line.spark_count()).is_equal(EpsHeatModel.SPARKS_MAX)
	assert_float(line.heat()).is_greater(0.8)
	assert_int((m._lines["eps_trunk_a"] as FlowLine).spark_count()).is_equal(0)
	m.apply(F.snap({"components": {"eps_sub_nacelle": {"load": 0.5, "temp": 22.0}}}))
	assert_int(line.spark_count()).is_equal(0)
	assert_float(line.heat()).is_less(0.1)

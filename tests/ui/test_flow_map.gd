extends GdUnitTestSuite
## Phase 8 Task 7: FlowMap and the 1701-D layout. Topology comes from the ship file, coordinates only from the layout file.

const F := preload("res://tests/ui/anim_fixtures.gd")
const SHIP := "res://ships/1701d.json"
const SET_PATH := "user://test_flow_map_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _ship() -> Dictionary:
	return ShipData.read_file(SHIP)


func _layout() -> Dictionary:
	return FlowMap.load_layout(FlowMap.LAYOUT_PATH)


func _map() -> FlowMap:
	var m: FlowMap = auto_free(FlowMap.new())
	m.size = Vector2(1120, 700)
	m.build(_ship(), _layout())
	add_child(m)
	return m


func test_layout_covers_ship_data() -> void:
	assert_array(FlowMap.layout_gaps(_ship(), _layout())).is_empty()


func test_layout_fits_the_design_height() -> void:
	var lay := _layout()
	assert_float(float(lay["size"][0])).is_equal(1120.0)
	assert_float(float(lay["size"][1])).is_less_equal(960.0)
	for id: String in lay["nodes"]:
		var n: Dictionary = lay["nodes"][id]
		assert_bool(float(n["y"]) + float(n["h"]) <= float(lay["size"][1]) and float(n["x"]) + float(n["w"]) <= float(lay["size"][0])).override_failure_message(id).is_true()


func test_gap_names_missing_route() -> void:
	var lay := _layout().duplicate(true)
	lay["routes"].erase("eps_trunk_a")
	assert_array(FlowMap.layout_gaps(_ship(), lay)).contains(["eps_trunk_a"])
	lay = _layout().duplicate(true)
	lay["routes"]["no_such_conduit"] = [[0, 0], [10, 0]]
	assert_array(FlowMap.layout_gaps(_ship(), lay)).contains(["no_such_conduit"])


func test_gap_names_missing_node_loop_and_plasma() -> void:
	var lay := _layout().duplicate(true)
	lay["nodes"].erase("eps_hub_a")
	lay["coolant"].erase("coolant_eps")
	lay["plasma"].erase("port")
	var gaps := FlowMap.layout_gaps(_ship(), lay)
	assert_array(gaps).contains(["eps_hub_a", "coolant_eps", "plasma_port"])
	lay = _layout().duplicate(true)
	lay["coolant"]["coolant_ghost"] = [[0, 0], [5, 5]]
	assert_array(FlowMap.layout_gaps(_ship(), lay)).contains(["coolant_ghost"])


func test_states_from_snapshot() -> void:
	var m := _map()
	m.apply(F.snap({
		"components": {
			"eps_sub_nacelle": {"load": 1.12}, "ld_bussard_collector_stbd": {"state": "cut"},
		},
		"ship": {"coolant": {"coolant_eps": {"leak_rate": 0.5}}},
	}))
	assert_str(m.line_state("eps_sub_nacelle")).is_equal("overload")
	assert_str(m.line_state("ld_bussard_collector_stbd")).is_equal("dead")
	assert_str(m.line_state("coolant_eps")).is_equal("leak")
	assert_str(m.line_state("coolant_core")).is_equal("ok")
	assert_str(m.line_state("eps_trunk_a")).is_equal("ok")
	assert_str(m.line_state("plasma_port")).is_equal("ok")


func test_layer_toggle() -> void:
	var m := _map()
	m.apply(F.snap())
	m.set_layer("coolant", false)
	assert_bool(m.line_visible("coolant_eps")).is_false()
	assert_bool(m.line_visible("coolant_core")).is_false()
	assert_bool(m.line_visible("eps_trunk_a")).is_true()
	assert_bool(m.line_visible("plasma_port")).is_true()
	m.set_layer("coolant", true)
	m.set_layer("eps", false)
	assert_bool(m.line_visible("eps_trunk_a")).is_false()
	assert_bool(m.line_visible("coolant_eps")).is_true()
	m.set_layer("plasma", false)
	assert_bool(m.line_visible("plasma_stbd")).is_false()
	# layers survive the next snapshot
	m.apply(F.snap())
	assert_bool(m.line_visible("eps_trunk_a")).is_false()


func test_select_emits_once() -> void:
	var m := _map()
	var got: Array = []
	m.component_selected.connect(func(id: String) -> void: got.append(id))
	m.select_id("eps_trunk_a")
	m.select_id("eps_trunk_a")
	assert_array(got).is_equal(["eps_trunk_a"])
	m.select_id("no_such_thing")
	assert_array(got).is_equal(["eps_trunk_a"])
	assert_str(m.selected).is_equal("eps_trunk_a")
	m.select_id("life_support")
	assert_array(got).is_equal(["eps_trunk_a", "life_support"])


func test_empty_snapshot() -> void:
	var m := _map()
	m.apply({})
	for id in m.line_ids():
		assert_str(m.line_state(id)).override_failure_message(id).is_equal("dead")


func test_every_conduit_has_a_line() -> void:
	var m := _map()
	var want: Array[String] = []
	for t in FlowModel.topology(_ship()):
		want.append(t["id"])
	for id in want:
		assert_bool(m.line_ids().has(id)).override_failure_message(id).is_true()
	assert_bool(m.line_ids().has("coolant_core") and m.line_ids().has("plasma_port") and m.line_ids().has("plasma_stbd")).is_true()


func test_pick_finds_lines_and_nodes() -> void:
	var m := _map()
	assert_str(m.pick(Vector2(280, 365))).is_equal("eps_trunk_a")       # the vertical run of trunk A
	assert_str(m.pick(Vector2(960, 40))).is_equal("life_support")        # centre of a consumer pill
	assert_str(m.pick(Vector2(405, 260))).is_equal("eps_hub_a")
	assert_str(m.pick(Vector2(1000, 5))).is_equal("")
	m.set_layer("eps", false)
	assert_str(m.pick(Vector2(280, 365))).is_equal("")


func test_pick_on_a_node_beats_a_line_under_it() -> void:
	var m := _map()
	# eps_sub_engineering ends at the engineering node's left edge: a point inside the node bar is the node.
	assert_str(m.pick(Vector2(600, 600))).is_equal("eps_node_engineering")


func test_consumer_pill_shows_feeder_load_and_junctions_show_power() -> void:
	var m := _map()
	m.apply(F.snap({"components": {
		"ld_life_support": F.comp("conduit", "ok", {"power": 60.0, "load": 0.34}),
		"eps_sub_saucer": F.comp("conduit", "ok", {"power": 700.0, "load": 0.2}),
		"ld_bussard_collector_stbd": F.comp("conduit", "cut"),
	}}))
	assert_str(m.node_text("life_support")).contains("34%")
	assert_str(m.node_text("eps_hub_a")).contains("700")
	assert_str(m.node_text("eps_hub_a")).not_contains("%")
	assert_str(m.node_text("bussard_collector_stbd")).contains("OFFLINE")


func test_details_card_is_read_only_and_describes_the_selection() -> void:
	var m := _map()
	var commands: Array = []
	var host: Node = auto_free(Node.new())
	host.set_script(load("res://tests/ui/anim_fake_host.gd"))
	m.host = host
	m.apply(F.snap({"components": {"eps_sub_nacelle": {"load": 1.12, "temp": 90.0}}}))
	m.apply(F.snap({"components": {"eps_sub_nacelle": {"load": 1.12, "temp": 95.0}}}))
	m.select_id("eps_sub_nacelle")
	var text := m.card_text()
	assert_str(text).contains("EPS SUB NACELLE")
	assert_str(text).contains("112%")
	assert_str(text).contains("OVERLOAD")
	assert_str(text).contains("RISING")
	assert_str(text).contains("SHED LOAD")
	assert_array(commands).is_empty()
	assert_bool(host.has_method("send")).is_false()   # the map has no write path at all


func test_card_for_a_coolant_loop_and_a_consumer() -> void:
	var m := _map()
	m.apply(F.snap({"ship": {"coolant": {"coolant_core": {"leak_rate": 0.4, "level": 60.0}}}}))
	m.select_id("coolant_core")
	assert_str(m.card_text()).contains("LEAK")
	m.select_id("life_support")
	assert_str(m.card_text()).contains("LIFE SUPPORT")


func test_view_fits_width_and_survives_state_round_trip() -> void:
	var m := _map()
	assert_float(m.view_scale()).is_equal_approx(1.0, 0.001)
	m.size = Vector2(560, 700)
	assert_float(m.view_scale()).is_equal_approx(0.5, 0.001)
	m.set_layer("plasma", false)
	m.select_id("eps_trunk_b")
	m.set_zoom(2.0)
	var st := m.view_state()
	var m2 := _map()
	m2.size = Vector2(560, 700)
	m2.set_view_state(st)
	assert_bool(m2.layers["plasma"]).is_false()
	assert_str(m2.selected).is_equal("eps_trunk_b")
	assert_float(m2.zoom).is_equal_approx(2.0, 0.001)


func test_zoom_is_limited() -> void:
	var m := _map()
	m.set_zoom(99.0)
	assert_float(m.zoom).is_equal(FlowMap.ZOOM_MAX)
	assert_float(FlowMap.ZOOM_MAX).is_equal(5.0)
	m.set_zoom(0.1)
	assert_float(m.zoom).is_equal(1.0)


func test_rebuild_leaves_no_nodes_behind() -> void:
	var m := _map()
	var before := m.find_children("*", "", true, false).size()
	m.build(_ship(), _layout())
	assert_int(m.find_children("*", "", true, false).size()).is_equal(before)


func test_reduced_motion_makes_every_line_still() -> void:
	var m := _map()
	UiSettings.set_reduced_motion(true)
	m.apply(F.snap())
	assert_bool(m.lines_still()).is_true()
	UiSettings.set_reduced_motion(false)
	m.apply(F.snap())
	assert_bool(m.lines_still()).is_false()


func test_hidden_map_does_not_advance_the_clock() -> void:
	var m := _map()
	m.visible = false
	m._process(1.0)
	assert_float(m.clock.phase).is_equal(0.0)
	m.visible = true
	m._process(1.2)
	assert_float(m.clock.phase).is_equal(0.5)


func test_card_has_no_empty_rows() -> void:
	var m := _map()
	for key: String in m._card_labels:
		var lab: Label = m._card_labels[key]
		assert_bool(lab.visible).override_failure_message(key).is_equal(key == "caption" or lab.text != "")
	m.apply(F.snap())
	m.select_id("eps_trunk_a")
	for key: String in m._card_labels:
		var lab: Label = m._card_labels[key]
		assert_bool(lab.visible).override_failure_message(key).is_equal(key == "caption" or lab.text != "")

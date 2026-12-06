extends GdUnitTestSuite
## Phase 8 Task 8: the two new panels (core cutaway, flow map), their registration and the compact core view in the Warp core
## panel. Panels run against the real ShipRuntime (paused) in a SubViewport at the three Phase 7 sizes.

const HostScript := preload("res://ui/sim_host.gd")
const F := preload("res://tests/ui/anim_fixtures.gd")
const SHIP := "res://ships/1701d.json"
const SET_PATH := "user://test_p8_settings.cfg"
const SAVE_DIR := "user://test_p8_saves"
const SIZES := {"desktop": [Vector2i(1280, 720), 1.0, 1.0], "landscape": [Vector2i(1440, 720), 2.5, 1.5], "portrait": [Vector2i(720, 1440), 2.5, 1.5]}
const NEW_PANELS := ["core_cutaway", "flow_map"]

var _vp: SubViewport


func before_test() -> void:
	_vp = null
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiScale.clear_override()
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")
	var d := DirAccess.open(SAVE_DIR)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute(SAVE_DIR + "/" + f)
		DirAccess.remove_absolute(SAVE_DIR)


func _real_host() -> Node:
	var host: Node = HostScript.new()
	host.auto_start = false
	host.paused = true
	host.save_dir = SAVE_DIR
	assert_bool(host.start(SHIP, 7)).is_true()
	add_child(host)
	return auto_free(host)


func _size(key: String) -> void:
	var cfg: Array = SIZES[key]
	UiScale.set_override(cfg[1], cfg[2])
	if _vp == null:
		_vp = SubViewport.new()
		_vp.disable_3d = true
		add_child(_vp)
		auto_free(_vp)
	_vp.size = cfg[0]


func _frames(n: int = 4) -> void:
	for i in n:
		await get_tree().process_frame


func _main(host: Node) -> Control:
	var main: Control = (load("res://ui/main.tscn") as PackedScene).instantiate()
	main.host = host
	main.load_settings = false
	main.resize_delay = 0.0
	_vp.add_child(main)
	return main


func _walk(n: Node, out: Array) -> void:
	out.append(n)
	for c in n.get_children():
		_walk(c, out)


func _in_scroll_h(c: Node) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer and (p as ScrollContainer).horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			return true
		p = p.get_parent()
	return false


## Cut captions, readouts cut by an ellipsis, buttons below 48 dp and anything pushed past the right edge (the Phase 7 sweep).
func _problems(main: Control, label: String, vp_w: float) -> Array:
	var out: Array = []
	var all: Array = []
	_walk(main._node, all)
	var min_px := UiScale.dp(48.0) - 0.5
	for n in all:
		if not (n is Control and (n as Control).is_visible_in_tree()):
			continue
		var c := n as Control
		if c is PanelButton:
			if c.is_truncated():
				out.append("%s button cut '%s' '%s'" % [label, c.caption, c.sub_caption])
		elif c is Readout or c is BarGauge or c is SegBar:
			if c.is_clipped():
				out.append("%s text cut '%s' '%s'" % [label, c.label, c.value_text])
		if c is BaseButton or c.is_in_group("touch_target"):
			if c.size.x < min_px or c.size.y < min_px:
				out.append("%s small %s %s" % [label, c.get_path(), c.size])
		if c.get_global_rect().end.x > vp_w + 1.0 and not _in_scroll_h(c):
			out.append("%s overflows right %s %s" % [label, c.get_path(), c.get_global_rect()])
	return out


func _open(host: Node, id: String) -> Control:
	var main := _main(host)
	await _frames(3)
	main.show_panel(id)
	await _frames(4)
	return main


# --- registration ----------------------------------------------------------------------------

func test_station_menu_lists_new_panels() -> void:
	var host := _real_host()
	assert_array(host.panel_ids()).contains(NEW_PANELS)
	assert_str(host.panel_title("core_cutaway")).is_equal("Core cutaway")
	assert_str(host.panel_title("flow_map")).is_equal("Flow map")


func test_panel_order() -> void:
	var ids: Array = _real_host().panel_ids()
	assert_int(ids.find("core_cutaway")).is_equal(ids.find("warp_core") + 1)
	assert_int(ids.find("flow_map")).is_equal(ids.find("eps") + 1)
	assert_int(ids.size()).is_equal(16)


func test_panel_components_exist_in_the_ship_data() -> void:
	var ship := ShipData.read_file(SHIP)
	var known := {}
	for section in ["producers", "stores", "conduits", "consumers", "junctions"]:
		for e: Dictionary in ship[section]:
			known[str(e["id"])] = true
	for id in NEW_PANELS:
		var comps: Array = ship["panels"][id]["components"]
		assert_int(comps.size()).is_greater(0)
		for c in comps:
			assert_bool(known.has(str(c))).override_failure_message("%s: unknown id %s" % [id, c]).is_true()


# --- layout at all sizes ---------------------------------------------------------------------

func test_panels_instantiate_at_all_sizes() -> void:
	var host := _real_host()
	for size_key: String in SIZES:
		_size(size_key)
		for id in NEW_PANELS:
			var main := await _open(host, id)
			assert_bool(main._node is AnimPanel).override_failure_message("%s at %s" % [id, size_key]).is_true()
			var problems := _problems(main, "%s %s" % [id, size_key], float(_vp.size.x))
			assert_array(problems).override_failure_message("\n".join(problems)).is_empty()
			main.queue_free()
			await _frames(2)


func test_text_scale_1_6_no_clipping() -> void:
	UiSettings.set_text_scale(1.6)
	var host := _real_host()
	for size_key: String in SIZES:
		_size(size_key)
		for id in NEW_PANELS:
			var main := await _open(host, id)
			var problems := _problems(main, "%s %s at 1.6" % [id, size_key], float(_vp.size.x))
			assert_array(problems).override_failure_message("\n".join(problems)).is_empty()
			main.queue_free()
			await _frames(2)


# --- live behaviour --------------------------------------------------------------------------

func test_reduced_motion_live() -> void:
	_size("desktop")
	var host := _real_host()
	var main := await _open(host, "flow_map")
	var panel: AnimPanel = main._node
	var map: FlowMap = panel.map
	assert_bool(map.lines_still()).is_false()
	panel.clock.set_phase(0.0)       # live frames moved it while the panel opened; no awaits from here on
	map._process(1.2)
	assert_float(panel.clock.phase).is_equal(0.5)
	UiSettings.set_reduced_motion(true)
	assert_bool(map.lines_still()).is_true()
	map._process(1.0)
	assert_float(panel.clock.phase).is_equal(0.5)       # frozen
	UiSettings.set_reduced_motion(false)
	assert_bool(map.lines_still()).is_false()
	map._process(0.6)
	assert_float(panel.clock.phase).is_greater(0.5)
	# the core view follows the same switch
	main.show_panel("core_cutaway")
	await _frames(3)
	var cv: CoreView = main._node.view
	cv.apply(F.snap())                  # a running core, whatever state the paused ship is in
	assert_bool(cv.particles_emitting()).is_true()
	UiSettings.set_reduced_motion(true)
	assert_bool(cv.particles_emitting()).is_false()
	main.queue_free()
	await _frames(2)


func test_rebuild_keeps_state() -> void:
	_size("desktop")
	var host := _real_host()
	var main := await _open(host, "flow_map")
	var map: FlowMap = main._node.map
	map.set_layer("coolant", false)
	map.select_id("eps_trunk_b")
	var state: Dictionary = main._node.capture_state()
	main.queue_free()
	await _frames(2)
	var main2 := await _open(host, "flow_map")
	main2._node.restore_state(state)
	var map2: FlowMap = main2._node.map
	assert_bool(map2.layers["coolant"]).is_false()
	assert_str(map2.selected).is_equal("eps_trunk_b")
	assert_bool((main2._node._buttons["coolant"] as PanelButton).is_on).is_false()
	main2.queue_free()
	await _frames(2)


func test_window_resize_rebuild_keeps_the_selection() -> void:
	_size("desktop")
	var host := _real_host()
	var main := await _open(host, "flow_map")
	main._node.map.select_id("life_support")
	_size("portrait")
	await _frames(8)
	assert_str(main._node.map.selected).is_equal("life_support")
	main.queue_free()
	await _frames(2)


func test_no_orphans_after_switching() -> void:
	_size("desktop")
	var host := _real_host()
	var main := _main(host)
	await _frames(3)
	var ids: Array = host.panel_ids()
	var orphans_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for i in 20:
		main.show_panel(ids[i % ids.size()])
		await get_tree().process_frame
	for id in NEW_PANELS:
		for i in 10:
			main.show_panel(id)
			main.show_panel("msd")
			await get_tree().process_frame
	main.queue_free()
	await _frames(5)
	assert_int(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))).override_failure_message("nodes left behind by the panel switches").is_less_equal(orphans_before)


func test_map_text_reaches_the_floor_at_max_zoom() -> void:
	# The map is fitted to the width, so its text is small on a phone held upright; zooming in must be able to reach the 12 dp floor.
	var host := _real_host()
	for size_key: String in SIZES:
		_size(size_key)
		var main := await _open(host, "flow_map")
		var map: FlowMap = main._node.map
		var smallest := float(FlowMap.FONT_BAR)
		var at_max := smallest * map.fit_scale() * FlowMap.ZOOM_MAX
		assert_float(at_max).override_failure_message("%s: %.1f layout units at max zoom, floor %.1f" % [size_key, at_max, UiScale.dp(12.0)]).is_greater_equal(UiScale.dp(12.0) - 0.5)
		main.queue_free()
		await _frames(2)


func test_flow_map_panel_card_is_read_only() -> void:
	_size("desktop")
	var host := _real_host()
	var main := await _open(host, "flow_map")
	var panel: AnimPanel = main._node
	panel.map.select_id("eps_trunk_a")
	assert_str(panel.map.card_text()).contains("EPS TRUNK A")
	assert_bool(panel.map.card.is_inside_tree()).is_true()
	main.queue_free()
	await _frames(2)


# --- the compact core view in the Warp core panel -----------------------------------------------

func test_warp_core_panel_embeds_compact_core() -> void:
	var host := _real_host()
	for size_key: String in SIZES:
		_size(size_key)
		var main := await _open(host, "warp_core")
		var found: Array = main._node.find_children("*", "CoreView", true, false)
		assert_int(found.size()).override_failure_message(size_key).is_equal(1)
		var v: CoreView = found[0]
		assert_bool(v.compact).is_true()
		assert_float(v.custom_minimum_size.y).is_equal_approx(UiScale.dp(160.0), 0.5)
		var toggle: PanelButton = main._node.find_child("core_view_toggle", true, false)
		assert_object(toggle).is_not_null()
		# expanded on desktop and landscape, collapsed by default on a phone held upright
		assert_bool(v.visible).override_failure_message(size_key).is_equal(size_key != "portrait")
		toggle.pressed.emit()
		assert_bool(v.visible).override_failure_message(size_key + " after toggle").is_equal(size_key == "portrait")
		toggle.pressed.emit()
		assert_bool(v.visible).is_equal(size_key != "portrait")
		var problems := _problems(main, "warp_core " + size_key, float(_vp.size.x))
		assert_array(problems).override_failure_message("\n".join(problems)).is_empty()
		main.queue_free()
		await _frames(2)


func test_core_view_default_follows_the_layout_after_a_rotation() -> void:
	# Rotated from portrait (collapsed by default) to landscape without touching the toggle: the new layout's default applies.
	var host := _real_host()
	_size("portrait")
	var main := await _open(host, "warp_core")
	var state: Dictionary = main._node.capture_state()
	assert_bool((state.get("local", {}) as Dictionary).has("core_view_open")).is_false()
	main.queue_free()
	await _frames(2)
	_size("landscape")
	var main2 := await _open(host, "warp_core")
	main2._node.restore_state(state)
	assert_bool((main2._node.find_children("*", "CoreView", true, false)[0] as CoreView).visible).is_true()
	main2.queue_free()
	await _frames(2)


func test_core_view_toggle_survives_a_rebuild() -> void:
	_size("desktop")
	var host := _real_host()
	var main := await _open(host, "warp_core")
	(main._node.find_child("core_view_toggle", true, false) as PanelButton).pressed.emit()
	var state: Dictionary = main._node.capture_state()
	main.queue_free()
	await _frames(2)
	var main2 := await _open(host, "warp_core")
	main2._node.restore_state(state)
	assert_bool((main2._node.find_children("*", "CoreView", true, false)[0] as CoreView).visible).is_false()
	main2.queue_free()
	await _frames(2)


# --- older saves -----------------------------------------------------------------------------

func test_old_save_refused_with_reason() -> void:
	var host := _real_host()
	assert_bool(host.save_slot("old")).is_true()
	var path: String = host.slot_path("old")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	# the ship file before this phase: the same data without the two new panels
	var before := ShipData.read_file(SHIP)
	for id in NEW_PANELS:
		before["panels"].erase(id)
	d["ship_sig"] = ShipRuntime.ship_sig(before)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var tick_before: int = host.snapshot["tick"]
	assert_bool(host.load_slot("old")).is_false()
	assert_str(host.last_error).contains("ship data changed")
	assert_bool(host.has_runtime()).is_true()
	assert_int(host.snapshot["tick"]).is_equal(tick_before)
	# a save made with the current ship file still loads
	assert_bool(host.save_slot("new")).is_true()
	assert_bool(host.load_slot("new")).is_true()

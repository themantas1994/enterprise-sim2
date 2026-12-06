extends GdUnitTestSuite
## Phase 7 UI (PLAN milestone 7): settings file, procedural audio, alert signatures and accessibility options,
## toggle look, rebuild on resize and rotation, text size, options, save and load, free play. Panels run against
## the fake runtime (fixed fixtures); save, load and free play run against the real ShipRuntime.

const P6 := preload("res://tests/ui/phase6_fixtures.gd")
const FakeRuntime := preload("res://tests/ui/fake_runtime.gd")
const HostScript := preload("res://ui/sim_host.gd")
const SHIP := "res://ships/1701d.json"
const SET_PATH := "user://test_settings.cfg"
const SAVE_DIR := "user://test_saves"
## [viewport px, density, px per unit]: 1280x720 desktop, 864x432 dp phone landscape, 432x864 dp portrait.
const SIZES := {"desktop": [Vector2i(1280, 720), 1.0, 1.0], "landscape": [Vector2i(1440, 720), 2.5, 1.5], "portrait": [Vector2i(720, 1440), 2.5, 1.5]}

var _vp: SubViewport


func before_test() -> void:
	_vp = null
	UiSettings.isolate(SET_PATH)
	UiAudio.reset_log()
	UiAudio.platform_feature = "android"


func after_test() -> void:
	UiScale.clear_override()
	UiSettings.isolate()
	UiAudio.platform_feature = "android"
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")
	_clean_saves()


func _clean_saves() -> void:
	var d := DirAccess.open(SAVE_DIR)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute(SAVE_DIR + "/" + f)
		DirAccess.remove_absolute(SAVE_DIR)


func _fake_host() -> Array:
	var rt := FakeRuntime.new(P6.components())
	rt.ship_extra = P6.ship_extra()
	var host: Node = auto_free(HostScript.new())
	host.auto_start = false
	host.save_dir = SAVE_DIR
	host.use_runtime(rt, P6.map_all(), "MW")
	return [host, rt]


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


# --- settings ------------------------------------------------------------------------------

func test_settings_defaults_roundtrip_and_clamping() -> void:
	assert_float(UiSettings.master_volume).is_equal(0.7)
	assert_bool(UiSettings.alert_shapes).is_true()
	assert_bool(UiSettings.reduced_motion).is_false()
	UiSettings.set_master_volume(2.0)
	assert_float(UiSettings.master_volume).is_equal(1.0)
	UiSettings.set_text_scale(5.0)
	assert_float(UiSettings.text_scale).is_equal(1.6)
	UiSettings.set_text_scale(0.1)
	assert_float(UiSettings.text_scale).is_equal(0.8)
	UiSettings.set_master_volume(0.35)
	UiSettings.set_muted(true)
	UiSettings.set_reduced_motion(true)
	UiSettings.set_alert_shapes(false)
	UiSettings.set_text_scale(1.3)
	UiSettings.reset_defaults()
	assert_bool(UiSettings.load_file()).is_true()
	assert_float(UiSettings.master_volume).is_equal_approx(0.35, 0.0001)
	assert_bool(UiSettings.muted).is_true()
	assert_bool(UiSettings.reduced_motion).is_true()
	assert_bool(UiSettings.alert_shapes).is_false()
	assert_float(UiSettings.text_scale).is_equal_approx(1.3, 0.0001)
	assert_bool(FileAccess.file_exists(SET_PATH + ".tmp")).is_false()


func test_missing_or_corrupt_settings_file_falls_back_to_defaults() -> void:
	UiSettings.set_muted(true)
	DirAccess.remove_absolute(SET_PATH)
	assert_bool(UiSettings.load_file()).is_false()
	assert_bool(UiSettings.muted).is_false()
	var f := FileAccess.open(SET_PATH, FileAccess.WRITE)
	f.store_string("this is [not a config\n{{{")
	f.close()
	UiSettings.load_file()
	assert_float(UiSettings.master_volume).is_equal(0.7)
	f = FileAccess.open(SET_PATH, FileAccess.WRITE)
	f.store_string("[ui]\nmaster_volume=\"loud\"\nmuted=3\ntext_scale=99.0\nalert_shapes=false\n")
	f.close()
	assert_bool(UiSettings.load_file()).is_true()
	assert_float(UiSettings.master_volume).is_equal(0.7)   # wrong type: default
	assert_bool(UiSettings.muted).is_false()
	assert_float(UiSettings.text_scale).is_equal(1.6)     # out of range: clamped
	assert_bool(UiSettings.alert_shapes).is_false()       # valid key still read


func test_settings_are_never_part_of_a_save() -> void:
	var host := _real_host()
	UiSettings.set_text_scale(1.4)
	assert_bool(host.save_slot("a")).is_true()
	var text := FileAccess.get_file_as_string(SAVE_DIR + "/a.json")
	for key in ["master_volume", "muted", "reduced_motion", "alert_shapes", "text_scale"]:
		assert_bool(text.contains(key)).override_failure_message(key).is_false()


# --- audio -------------------------------------------------------------------------------------

func test_every_button_touch_chirps_and_muted_plays_nothing() -> void:
	var b := TngButton.new()
	auto_free(b)
	b.button_down.emit()
	assert_array(UiAudio.played).is_equal(["tap"])
	UiSettings.set_muted(true)
	b.button_down.emit()
	UiAudio.alert("red")
	assert_array(UiAudio.played).is_equal(["tap"])
	UiSettings.set_muted(false)
	UiSettings.set_master_volume(0.0)
	b.button_down.emit()
	assert_array(UiAudio.played).is_equal(["tap"])
	UiSettings.set_master_volume(0.5)
	UiAudio.alert("yellow")
	assert_array(UiAudio.played).is_equal(["tap", "yellow"])


func test_chirps_are_generated_in_code_and_the_alert_ones_are_distinct() -> void:
	var seen := {}
	for kind in ["tap", "green", "yellow", "red"]:
		var s := UiAudio.stream_for(kind)
		assert_int(s.data.size()).is_greater(1000)
		assert_int(s.format).is_equal(AudioStreamWAV.FORMAT_16_BITS)
		seen[s.data.hex_encode()] = true
	assert_int(seen.size()).is_equal(4)
	assert_bool(FileAccess.get_file_as_string("res://ui/ui_audio.gd").contains("load(\"res://")).is_false()


func test_buses_master_and_ui_exist_and_master_follows_the_options() -> void:
	UiAudio.ensure_buses()
	var ui := AudioServer.get_bus_index("UI")
	assert_int(ui).is_greater(-1)
	assert_str(str(AudioServer.get_bus_send(ui))).is_equal("Master")
	UiSettings.set_master_volume(0.5)
	UiSettings.set_muted(true)
	UiAudio.apply_settings()
	assert_bool(AudioServer.is_bus_mute(0)).is_true()
	assert_float(AudioServer.get_bus_volume_db(0)).is_equal_approx(linear_to_db(0.5), 0.01)
	UiSettings.set_muted(false)
	UiAudio.apply_settings()
	assert_bool(AudioServer.is_bus_mute(0)).is_false()


func test_haptic_tick_only_where_the_platform_has_it() -> void:
	UiAudio.touch()
	assert_int(UiAudio.haptic_calls).is_equal(0)   # desktop: guarded, no vibrate call
	UiAudio.platform_feature = "linux"
	UiAudio.touch()
	assert_int(UiAudio.haptic_calls).is_equal(1)


func test_alert_change_in_main_plays_the_alert_chirp() -> void:
	_size("desktop")
	var hr := _fake_host()
	var main := _main(hr[0])
	await _frames()
	UiAudio.reset_log()
	hr[1].alert = "red"
	hr[0].step_once()
	assert_array(UiAudio.played).is_equal(["red"])
	hr[0].step_once()
	assert_array(UiAudio.played).is_equal(["red"])
	main.queue_free()
	await _frames(3)


# --- alerts, reduced motion -------------------------------------------------------------------

func test_alert_states_differ_by_shape_glyph_text_and_blink_not_colour() -> void:
	var sigs := {}
	for level in ["green", "yellow", "red"]:
		var b := TngAlertBanner.new()
		auto_free(b)
		b.set_alert(level)
		var s := b.signature()
		sigs[str(s)] = true
		assert_str(s["glyph"]).is_not_empty()
		assert_str(s["text"]).is_not_empty()
	assert_int(sigs.size()).is_equal(3)
	var glyphs := {}
	for level in ["green", "yellow", "red"]:
		glyphs[AlertBanner.glyph_for(level)] = true
	assert_int(glyphs.size()).is_equal(3)
	# greyscale-equivalent: drop the colour, the states still differ by outline, text and blink alone
	UiSettings.set_alert_shapes(false)
	var plain := {}
	for level in ["green", "yellow", "red"]:
		var b2 := TngAlertBanner.new()
		auto_free(b2)
		b2.set_alert(level)
		var s2 := b2.signature()
		assert_str(s2["glyph"]).is_empty()
		plain[str([s2["shape"], s2["text"]])] = true
	assert_int(plain.size()).is_equal(3)


func test_reduced_motion_makes_alerts_steady_but_keeps_shape_and_text() -> void:
	UiSettings.set_reduced_motion(true)
	for level in ["yellow", "red"]:
		var b := TngAlertBanner.new()
		auto_free(b)
		add_child(b)
		b.set_alert(level)
		assert_float(b.blink_period()).is_equal(0.0)
		for i in 20:
			b._process(0.11)
			assert_bool(b.phase_on).is_true()
		assert_bool(b.signature()["blinks"]).is_false()
		assert_str(b.signature()["glyph"]).is_not_empty()
	UiSettings.set_reduced_motion(false)
	var live := TngAlertBanner.new()
	auto_free(live)
	live.set_alert("red")
	assert_float(live.blink_period()).is_greater(0.0)


func test_a_live_banner_follows_the_option_change() -> void:
	var b := TngAlertBanner.new()
	add_child(b)
	auto_free(b)
	b.set_alert("red")
	assert_bool(b.signature()["blinks"]).is_true()
	UiSettings.set_reduced_motion(true)
	assert_bool(b.signature()["blinks"]).is_false()
	UiSettings.set_alert_shapes(false)
	assert_str(b.signature()["glyph"]).is_empty()


func test_the_ui_uses_no_tween_and_no_scanline_in_the_shell() -> void:
	for path in ["res://ui/main.gd", "res://ui/ui_audio.gd", "res://ui/widgets/alert_banner.gd", "res://ui/screens/options_screen.gd"]:
		assert_bool(FileAccess.get_file_as_string(path).contains("create_tween")).is_false()
	assert_bool(FileAccess.get_file_as_string("res://ui/main.tscn").contains("scanlines")).is_false()


# --- toggles and status ---------------------------------------------------------------------------

func test_toggles_read_as_active_controls_in_both_states() -> void:
	_size("desktop")
	var hr := _fake_host()
	var panel: PanelBase = (load("res://ui/panels/panel_fuel.tscn") as PackedScene).instantiate()
	panel.host = hr[0]
	_vp.add_child(panel)
	await _frames()
	for key in ["bussard", "generator"]:
		var b := panel.find_child("ctl_" + key, true, false) as TngButton
		assert_bool(b.toggle).is_true()
		assert_str(b.sub_caption).is_equal("OFF")
		assert_bool(b.is_on).is_false()
		assert_bool(b.base_color() == TngTokens.DIM).is_false()   # off keeps normal brightness
	hr[1].ship_extra["fuel"]["bussard_on"] = true
	hr[1].ship_extra["fuel"]["generator_on"] = true
	hr[0].step_once()
	await _frames(2)
	for key in ["bussard", "generator"]:
		var b2 := panel.find_child("ctl_" + key, true, false) as TngButton
		assert_str(b2.sub_caption).is_equal("ON")
		assert_bool(b2.is_on).is_true()
		assert_bool(b2.base_color() == TngTokens.DIM).is_false()
	panel.queue_free()


func test_status_strip_shows_no_bare_dash_without_a_scenario() -> void:
	_size("desktop")
	var hr := _fake_host()
	hr[1].scenario = {}
	hr[1].ship_extra.erase("scenario")
	hr[0].step_once()
	var strip := StatusStrip.new()
	strip.host = hr[0]
	strip.show_reason = true
	_vp.add_child(strip)
	await _frames(2)
	var all: Array = []
	_walk(strip, all)
	var texts: Array = all.filter(func(n: Node) -> bool: return n is Readout).map(func(n: Readout) -> String: return n.value_text)
	assert_array(texts).contains(["NO SCENARIO"])
	assert_bool(texts.has("-")).is_false()
	hr[1].ship_extra["freeplay"] = {"active": true, "seed": 5, "faults_raised": 2, "next_fault_ticks": -1, "active_faults": [{"id": "fp_002", "family": "fire", "target": "engineering", "raised_tick": 90, "warned_tick": 60, "resolved": false}], "facts": {"elapsed_ticks": 1200, "resolved": 1, "last_warning": "fire"}}
	hr[0].step_once()
	await _frames(2)
	texts = all.filter(func(n: Node) -> bool: return n is Readout).map(func(n: Readout) -> String: return n.value_text)
	assert_array(texts).contains(["FREE PLAY", "FAULT FIRE", "02:00"])
	assert_str(strip.reason_text()).is_equal("FAULTS: 2 RAISED, 1 RESOLVED, 1 OPEN")
	strip.queue_free()


func test_engineering_log_shows_free_play_facts_and_faults() -> void:
	_size("desktop")
	var hr := _fake_host()
	hr[1].ship_extra["freeplay"] = {"active": true, "seed": 5, "faults_raised": 1, "next_fault_ticks": -1, "active_faults": [{"id": "fp_001", "family": "coolant_leak", "target": "coolant_core", "raised_tick": -1, "warned_tick": 30, "resolved": false}], "facts": {"elapsed_ticks": 300, "resolved": 0, "last_warning": "coolant leak in 30 s"}}
	var panel: PanelBase = (load("res://ui/panels/panel_engineering_log.tscn") as PackedScene).instantiate()
	panel.host = hr[0]
	_vp.add_child(panel)
	hr[0].step_once()
	await _frames()
	var all: Array = []
	_walk(panel, all)
	var texts: Array = all.filter(func(n: Node) -> bool: return n is Readout).map(func(n: Readout) -> String: return n.value_text)
	assert_array(texts).contains(["ACTIVE", "5", "1 RAISED, 0 RESOLVED", "FAULT OPEN", "COOLANT LEAK IN 30 S", "COOLANT LEAK COOLANT CORE"])
	panel.queue_free()


# --- save slots (real runtime) ----------------------------------------------------------------------

func test_save_slot_writes_json_through_a_temp_file_and_load_slot_restores_the_tick() -> void:
	var host := _real_host()
	for i in 25:
		host.step_once()
	assert_bool(host.save_slot("alpha")).is_true()
	assert_bool(FileAccess.file_exists(SAVE_DIR + "/alpha.json")).is_true()
	assert_bool(FileAccess.file_exists(SAVE_DIR + "/alpha.json.tmp")).is_false()
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_DIR + "/alpha.json"))
	assert_int(int(d["tick"])).is_equal(25)
	for i in 10:
		host.step_once()
	assert_int(int(host.snapshot["tick"])).is_equal(35)
	assert_bool(host.save_slot("alpha")).is_true()   # overwrite
	assert_int(int(host.slot_info("alpha")["tick"])).is_equal(35)
	for i in 5:
		host.step_once()
	assert_bool(host.load_slot("alpha")).is_true()
	assert_int(int(host.snapshot["tick"])).is_equal(35)
	host.step_once()
	assert_int(int(host.snapshot["tick"])).is_equal(36)
	assert_array(host.slot_names()).is_equal(["alpha"])


func test_a_corrupt_or_foreign_save_leaves_the_running_game_untouched() -> void:
	var host := _real_host()
	for i in 5:
		host.step_once()
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	for pair in [["junk", "not json {{"], ["wrongkind", "{\"version\": 1, \"kind\": \"other\"}"], ["array", "[1,2]"]]:
		var f := FileAccess.open(SAVE_DIR + "/%s.json" % pair[0], FileAccess.WRITE)
		f.store_string(pair[1])
		f.close()
	var rt: Object = host._runtime
	for n in ["junk", "wrongkind", "array", "missing", "../x", ""]:
		assert_bool(host.load_slot(n)).override_failure_message(n).is_false()
		assert_str(host.last_error).is_not_empty()
		assert_object(host._runtime).is_same(rt)
		assert_int(int(host.snapshot["tick"])).is_equal(5)
	assert_bool(host.slot_info("junk")["ok"]).is_false()
	assert_bool(host.save_slot("bad name")).is_false()


func test_start_free_play_resets_the_ship_and_publishes_the_free_play_snapshot() -> void:
	var host := _real_host()
	var seen: Array = []
	host.scenario_changed.connect(func() -> void: seen.append(1))
	assert_bool(host.start_free_play(42)).is_true()
	assert_bool(seen.size() > 0).is_true()
	var fp: Dictionary = host.snapshot["ship"]["freeplay"]
	assert_bool(fp["active"]).is_true()
	assert_int(int(fp["seed"])).is_equal(42)
	assert_bool(host.snapshot["ship"]["scenario"].is_empty()).is_true()


# --- screens against the real host --------------------------------------------------------------------

func test_save_load_screen_saves_loads_with_a_second_press_and_shows_errors() -> void:
	_size("desktop")
	var host := _real_host()
	var main := _main(host)
	await _frames()
	main.find_child("tab_saves", true, false).pressed.emit()
	await _frames()
	assert_str(main.current()).is_equal("saves")
	var screen: SaveLoadScreen = main._node
	for i in 12:
		host.step_once()
	screen.find_child("slot_save", true, false).pressed.emit()
	await _frames(2)
	assert_array(host.slot_names()).is_equal(["slot1"])
	assert_object(screen.find_child("slot_load_slot1", true, false)).is_not_null()
	for i in 8:
		host.step_once()
	var load_btn := screen.find_child("slot_load_slot1", true, false) as PanelButton
	load_btn.pressed.emit()
	await _frames(2)
	assert_int(int(host.snapshot["tick"])).is_equal(20)   # first press only arms
	screen = main._node
	(screen.find_child("slot_load_slot1", true, false) as PanelButton).pressed.emit()
	await _frames(2)
	assert_int(int(host.snapshot["tick"])).is_equal(12)
	# a damaged file shows the error on the screen and keeps the game
	var f := FileAccess.open(SAVE_DIR + "/slot1.json", FileAccess.WRITE)
	f.store_string("garbage")
	f.close()
	screen = main._node
	screen._refresh(true)
	await _frames(2)
	(screen.find_child("slot_load_slot1", true, false) as PanelButton).pressed.emit()
	(screen.find_child("slot_load_slot1", true, false) as PanelButton).pressed.emit()
	await _frames(2)
	assert_int(int(host.snapshot["tick"])).is_equal(12)
	assert_str(screen._msg.text).contains("LOAD FAILED")
	assert_bool(screen._msg_error).is_true()
	main.queue_free()
	await _frames(3)


func test_free_play_button_uses_the_seed_field_and_rejects_a_bad_seed() -> void:
	_size("desktop")
	var host := _real_host()
	var main := _main(host)
	await _frames()
	var menu: StationMenu = main._node
	var seed_field := menu.find_child("free_seed", true, false) as LineEdit
	seed_field.text = "abc"
	menu.find_child("free_play", true, false).pressed.emit()
	assert_bool(host.snapshot["ship"]["freeplay"]["active"]).is_false()
	seed_field.text = "1234"
	menu.find_child("free_play", true, false).pressed.emit()
	await _frames(2)
	assert_bool(host.snapshot["ship"]["freeplay"]["active"]).is_true()
	assert_int(int(host.snapshot["ship"]["freeplay"]["seed"])).is_equal(1234)
	var all: Array = []
	_walk(menu, all)
	var texts: Array = all.filter(func(n: Node) -> bool: return n is Readout).map(func(n: Readout) -> String: return n.value_text)
	assert_array(texts).contains(["FREE PLAY"])
	main.queue_free()
	await _frames(3)


func test_options_screen_changes_the_settings_and_saves_the_file() -> void:
	_size("desktop")
	var hr := _fake_host()
	var main := _main(hr[0])
	await _frames()
	main.find_child("tab_options", true, false).pressed.emit()
	await _frames()
	var o: OptionsScreen = main._node
	o.find_child("opt_muted", true, false).pressed.emit()
	o.find_child("opt_reduced_motion", true, false).pressed.emit()
	o.find_child("opt_alert_shapes", true, false).pressed.emit()
	assert_bool(UiSettings.muted).is_true()
	assert_bool(UiSettings.reduced_motion).is_true()
	assert_bool(UiSettings.alert_shapes).is_false()
	assert_str((o.find_child("opt_muted", true, false) as PanelButton).sub_caption).is_equal("ON")
	(o.find_child("opt_volume", true, false) as PanelSlider).value = 0.25
	assert_float(UiSettings.master_volume).is_equal_approx(0.25, 0.001)
	UiSettings.reset_defaults()
	UiSettings.load_file()
	assert_bool(UiSettings.muted).is_true()
	assert_float(UiSettings.master_volume).is_equal_approx(0.25, 0.001)
	main.queue_free()
	await _frames(3)


# --- rebuild on resize, rotation and text size -------------------------------------------------------

func test_resize_and_rotation_keep_the_screen_selection_pending_confirm_and_scroll() -> void:
	_size("desktop")
	var hr := _fake_host()
	var main := _main(hr[0])
	await _frames()
	main.show_panel("nacelles")
	await _frames()
	var panel: PanelBase = main._node
	panel.select("nacelle_coil_stbd_02")
	panel._confirm_press("release_port", func() -> Dictionary: return {"type": "nacelle_eject", "target": "port"})
	assert_bool(panel.is_armed("release_port")).is_true()
	await _frames()
	var scrolls := panel._scrolls()
	(scrolls[0] as ScrollContainer).scroll_vertical = 60
	var rebuilds: int = main.rebuilds
	for key in ["landscape", "portrait", "desktop", "portrait", "landscape"]:
		_size(key)
		await _frames(6)
		assert_str(main.current()).is_equal("nacelles")
		var p: PanelBase = main._node
		assert_bool(p != panel).is_true()
		panel = p
		assert_str(p.selected).override_failure_message(key).is_equal("nacelle_coil_stbd_02")
		assert_bool(p.is_armed("release_port")).override_failure_message(key).is_true()
		assert_str((p.find_child("ctl_release_port", true, false) as PanelButton).caption).contains("CONFIRM")
		assert_int((p._scrolls()[0] as ScrollContainer).scroll_vertical).override_failure_message(key).is_equal(60)
	assert_int(main.rebuilds).is_greater(rebuilds + 4)
	main.queue_free()
	await _frames(3)


func test_screens_keep_their_state_through_a_rotation() -> void:
	_size("desktop")
	var host := _real_host()
	var main := _main(host)
	await _frames()
	(main._node.find_child("free_seed", true, false) as LineEdit).text = "77"
	_size("portrait")
	await _frames(6)
	assert_str((main._node.find_child("free_seed", true, false) as LineEdit).text).is_equal("77")
	main.show_saves()
	await _frames(2)
	host.save_slot("slot1")
	main._node._refresh(true)
	await _frames(2)
	(main._node.find_child("slot_load_slot1", true, false) as PanelButton).pressed.emit()
	assert_str(main._node._armed).is_equal("load:slot1")
	_size("landscape")
	await _frames(6)
	assert_str(main.current()).is_equal("saves")
	assert_str(main._node._armed).is_equal("load:slot1")
	assert_str((main._node.find_child("slot_load_slot1", true, false) as PanelButton).caption).contains("CONFIRM")
	main.queue_free()
	await _frames(3)


func test_text_size_change_rebuilds_the_ui_and_keeps_the_panel() -> void:
	_size("desktop")
	var hr := _fake_host()
	var main := _main(hr[0])
	await _frames()
	main.show_panel("shields")
	await _frames()
	var h1 := (main.find_child("tab_menu", true, false) as Control).custom_minimum_size.y
	UiSettings.set_text_scale(1.6)
	await _frames(5)
	assert_str(main.current()).is_equal("shields")
	assert_float((main.find_child("tab_menu", true, false) as Control).custom_minimum_size.y).is_greater_equal(h1)
	assert_int(main.theme.default_font_size).is_equal(int(UiScale.fs(18.0)))
	assert_bool(main.theme.default_font_size > int(UiScale.dp(18.0))).is_true()
	main.queue_free()
	await _frames(3)


# --- sweep: no clipping, no small targets, no cut captions ------------------------------------------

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
			if c.is_truncated() and not c.sub_caption.begins_with("NO:"):
				out.append("%s button cut '%s' '%s'" % [label, c.caption, c.sub_caption])
		elif c is Readout or c is BarGauge or c is SegBar:
			if c.is_clipped():
				out.append("%s text cut '%s' '%s'" % [label, c.label, c.value_text])
		if c is BaseButton or c is Range or c is LineEdit or c.is_in_group("touch_target"):
			if c.size.x < min_px or c.size.y < min_px:
				out.append("%s small %s %s" % [label, c.get_path(), c.size])
		if c.get_global_rect().end.x > vp_w + 1.0 and not _in_scroll_h(c):
			out.append("%s overflows right %s %s" % [label, c.get_path(), c.get_global_rect()])
	return out


func _in_scroll_h(c: Node) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer and (p as ScrollContainer).horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			return true
		p = p.get_parent()
	return false


func test_every_screen_fits_at_all_sizes_and_text_scales() -> void:
	var problems: Array = []
	for scale_value in [1.0, 1.6, 0.8]:
		UiSettings.text_scale = scale_value
		for key: String in SIZES:
			_size(key)
			var hr := _fake_host()
			var main := _main(hr[0])
			await _frames(3)
			var ids: Array = ["", "saves", "options"]
			ids.append_array(hr[0].panel_ids())
			for id: String in ids:
				main._open(id)
				hr[0].step_once()
				await _frames(3)
				problems.append_array(_problems(main, "%s %.1f '%s'" % [key, scale_value, id], float(_vp.size.x) / UiScale.dp(1.0) * UiScale.dp(1.0)))
				if id != "" and id != "saves" and id != "options":
					for cid: String in (main._node as PanelBase).wide_ids.slice(0, 2):
						(main._node as PanelBase).select(cid)
						await _frames(2)
						problems.append_array(_problems(main, "%s %.1f '%s' sel %s" % [key, scale_value, id, cid], float(_vp.size.x)))
			main.queue_free()
			await _frames(3)
	UiSettings.text_scale = 1.0
	assert_array(problems).override_failure_message("\n".join(PackedStringArray(problems.slice(0, 60)))).is_empty()


# --- fix round: notice, panel selections, restore, debounce, names, authority, orientation, text cap, layout ---

func test_a_notice_does_not_outlive_its_run() -> void:
	_size("desktop")
	var hr := _fake_host()
	hr[1].tick = 5000
	var main := _main(hr[0])
	await _frames()
	hr[1].ship_extra["events"] = [{"type": "free_play_warning", "text": "fire soon"}]
	hr[0].step_once()
	assert_str(main._banner.text).contains("WARNING")
	# a load: a runtime with a low tick replaces the running one
	var other := FakeRuntime.new(P6.components())
	other.ship_extra = P6.ship_extra()
	hr[0].use_runtime(other, P6.map_all(), "MW")
	await _frames(2)
	assert_str(main._banner.text).is_equal("CONDITION GREEN")
	# and a plain tick decrease clears it as well
	hr[1].tick = 100
	other.tick = 2000
	other.ship_extra["events"] = [{"type": "free_play_warning", "text": "again"}]
	hr[0].step_once()
	assert_str(main._banner.text).contains("WARNING")
	other.ship_extra.erase("events")
	other.tick = 3
	hr[0].step_once()
	assert_str(main._banner.text).is_equal("CONDITION GREEN")
	main.queue_free()
	await _frames(3)


func test_panel_local_selections_survive_a_rebuild() -> void:
	_size("desktop")
	var hr := _fake_host()
	var main := _main(hr[0])
	await _frames()
	main.show_panel("weapons")
	await _frames()
	main._node._set_by("xo")
	main.show_panel("computer")
	await _frames()
	var cmp: PanelBase = main._node
	var core_id := str(cmp.ids[1])
	cmp._set_target(core_id)
	main.show_panel("damage_control")
	await _frames()
	var dc: PanelBase = main._node
	dc.select("dc_team_2")
	for key in ["landscape", "portrait", "desktop"]:
		_size(key)
		await _frames(6)
		assert_str(main._node.team()).override_failure_message(key).is_equal("dc_team_2")
	main.show_panel("computer")
	await _frames(2)
	main._node._set_target(core_id)
	_size("landscape")
	await _frames(6)
	assert_str(main._node.diag_target()).is_equal(core_id)
	main.show_panel("weapons")
	await _frames(2)
	main._node._set_by("xo")
	_size("portrait")
	await _frames(6)
	assert_str(main._node.by()).is_equal("xo")
	main.queue_free()
	await _frames(3)


func test_resize_rebuilds_are_debounced_and_scroll_restore_is_single() -> void:
	_size("desktop")
	var hr := _fake_host()
	var main := _main(hr[0])
	main.resize_delay = 0.2
	await _frames()
	main.show_panel("nacelles")
	await _frames()
	(main._node._scrolls()[0] as ScrollContainer).scroll_vertical = 40
	var before: int = main.rebuilds
	for w in [1100, 1000, 900, 1200]:
		_vp.size = Vector2i(w, 720)
		await _frames(2)
	assert_int(main.rebuilds).is_equal(before)   # still waiting for the size to settle
	await get_tree().create_timer(0.5).timeout
	await _frames(4)
	assert_int(main.rebuilds).is_equal(before + 1)
	# two rebuilds in a row: the older scroll restore is cancelled, the newer one wins
	main.rebuild()
	var g1: int = main._restore_gen
	main.rebuild()
	assert_int(main._restore_gen).is_equal(g1 + 1)
	await _frames(6)
	assert_int((main._node._scrolls()[0] as ScrollContainer).scroll_vertical).is_equal(40)
	main.queue_free()
	await _frames(3)


func test_slot_names_reject_windows_device_names_and_match_case_insensitively() -> void:
	for bad in ["CON", "con", "Prn", "AUX", "nul", "COM1", "com9", "LPT1", "lpt9", "con.json", "NUL.txt"]:
		assert_bool(SimHostNames.valid(bad)).override_failure_message(bad).is_false()
	for good in ["slot1", "COM10", "console", "com", "LPT0", "a-b_c"]:
		assert_bool(SimHostNames.valid(good)).override_failure_message(good).is_true()
	var host := _real_host()
	assert_bool(host.save_slot("Alpha")).is_true()
	for i in 3:
		host.step_once()
	assert_bool(host.save_slot("alpha")).is_true()   # the same slot, not a second file
	assert_array(host.slot_names()).is_equal(["Alpha"])
	assert_int(int(host.slot_info("Alpha")["tick"])).is_equal(3)
	assert_bool(host.load_slot("ALPHA")).is_true()
	assert_bool(host.save_slot("CON")).is_false()
	# the screen asks for confirmation before overwriting a slot whose name differs only in case
	_size("desktop")
	var main := _main(host)
	await _frames()
	main.show_saves()
	await _frames(2)
	var screen: SaveLoadScreen = main._node
	screen._name.text = "aLPHA"
	screen.find_child("slot_save", true, false).pressed.emit()
	assert_str(screen._armed).is_not_empty()
	assert_int(int(host.slot_info("Alpha")["tick"])).is_equal(3)
	main.queue_free()
	await _frames(3)


func test_weapons_offers_only_the_authorities_the_real_sim_accepts() -> void:
	_size("desktop")
	var host := _real_host()
	var main := _main(host)
	await _frames()
	main.show_panel("weapons")
	await _frames(2)
	var p: PanelBase = main._node
	assert_array(p.allowed_authorities()).is_equal(["captain"])
	assert_bool((p.find_child("ctl_by_xo", true, false) as Control).visible).is_false()
	# the captain steps away through the screen control; the first officer may start
	p.find_child("ctl_avail_captain", true, false).pressed.emit()
	host.step_once()
	await _frames(2)
	assert_array(host.snapshot["ship"]["weapons"]["autodestruct"]["auth"]["unavailable"]).is_equal(["captain"])
	assert_array(p.allowed_authorities()).is_equal(["xo"])
	assert_str(p.by()).is_equal("xo")
	assert_bool((p.find_child("ctl_by_captain", true, false) as Control).visible).is_false()
	assert_str((p.find_child("ctl_avail_captain", true, false) as PanelButton).sub_caption).is_equal("OFF")
	var start := p.find_child("ctl_ad_start", true, false) as PanelButton
	start.pressed.emit()
	start.pressed.emit()
	host.step_once()
	assert_str(host.snapshot["ship"]["weapons"]["autodestruct"]["auth"]["started_by"]).is_equal("xo")
	await _frames(2)
	# every authority the panel offers is accepted by the sim at each step (no rejection shown)
	assert_array(p.allowed_authorities()).is_equal(["xo", "ops"])   # xo may still abort; ops confirms
	var confirm := p.find_child("ctl_ad_confirm", true, false) as PanelButton
	confirm.pressed.emit()
	confirm.pressed.emit()
	host.step_once()
	assert_str(host.snapshot["ship"]["weapons"]["autodestruct"]["state"]).is_equal("counting")
	main.queue_free()
	await _frames(3)


func test_lock_to_landscape_option_defaults_off_persists_and_picks_the_mode() -> void:
	assert_bool(UiSettings.lock_landscape).is_false()
	assert_int(UiSettings.orientation_mode(false)).is_equal(DisplayServer.SCREEN_SENSOR)
	assert_int(UiSettings.orientation_mode(true)).is_equal(DisplayServer.SCREEN_LANDSCAPE)
	assert_int(UiSettings.apply_orientation()).is_equal(DisplayServer.SCREEN_SENSOR)
	UiSettings.set_lock_landscape(true)
	assert_int(UiSettings.apply_orientation()).is_equal(DisplayServer.SCREEN_LANDSCAPE)
	UiSettings.reset_defaults()
	assert_bool(UiSettings.load_file()).is_true()
	assert_bool(UiSettings.lock_landscape).is_true()
	# the options screen has the control
	_size("desktop")
	var hr := _fake_host()
	var main := _main(hr[0])
	await _frames()
	main.show_options()
	await _frames(2)
	main._node.find_child("opt_lock_landscape", true, false).pressed.emit()
	assert_bool(UiSettings.lock_landscape).is_false()
	main.queue_free()
	await _frames(3)


func test_text_size_slider_shows_the_capped_value_on_a_narrow_window() -> void:
	_size("portrait")
	UiSettings.text_scale = 1.6
	var hr := _fake_host()
	var main := _main(hr[0])
	await _frames()
	main.show_options()
	await _frames(2)
	var s := main._node.find_child("opt_text_scale", true, false) as PanelSlider
	assert_float(UiScale.text_factor()).is_less(1.6)
	assert_str(s.value_text()).is_equal("%d%%" % int(round(UiScale.text_factor() * 100.0)))
	assert_str(s.label).contains("CAPPED")
	_size("desktop")
	await _frames(6)
	main.show_options()
	await _frames(2)
	s = main._node.find_child("opt_text_scale", true, false) as PanelSlider
	assert_str(s.value_text()).is_equal("160%")
	assert_str(s.label).is_equal("TEXT SIZE")
	main.queue_free()
	await _frames(3)


func _content_share(main: Control) -> float:
	var total := 0.0
	for sc: ScrollContainer in main._node._scrolls():
		if sc.is_visible_in_tree():
			total += sc.size.y
	return total / float(_vp.size.y)


func test_panel_content_gets_most_of_a_short_screen_at_every_text_size() -> void:
	for tscale in [1.0, 1.3, 1.6]:
		UiSettings.text_scale = tscale
		_size("landscape")
		var hr := _fake_host()
		var main := _main(hr[0])
		await _frames(3)
		for id in ["shields", "nacelles", "msd"]:
			main.show_panel(id)
			hr[0].step_once()
			await _frames(3)
			var share := _content_share(main)
			assert_float(share).override_failure_message("%s @ %.1f share %.2f" % [id, tscale, share]).is_greater_equal(0.6)
		main.queue_free()
		await _frames(3)
	UiSettings.text_scale = 1.0


func test_options_last_control_scrolls_fully_into_view() -> void:
	for key in ["landscape", "portrait", "desktop"]:
		for tscale in [1.0, 1.6]:
			UiSettings.text_scale = tscale
			_size(key)
			var hr := _fake_host()
			var main := _main(hr[0])
			await _frames(3)
			main.show_options()
			await _frames(3)
			var o: OptionsScreen = main._node
			o.scroll.scroll_vertical = 100000
			await _frames(2)
			var s := o.find_child("opt_text_scale", true, false) as Control
			var view := o.scroll.get_global_rect()
			var r := s.get_global_rect()
			assert_bool(r.position.y >= view.position.y - 0.5 and r.end.y <= view.end.y + 0.5).override_failure_message("%s %.1f slider %s in %s" % [key, tscale, r, view]).is_true()
			main.queue_free()
			await _frames(3)
	UiSettings.text_scale = 1.0


func test_station_menu_reason_wraps_and_priority_row_is_legible() -> void:
	_size("landscape")
	var hr := _fake_host()
	hr[1].ship_extra["scenario"]["reason"] = "shields collapsed while the warp core was offline and nobody answered the alert in time"
	hr[1].ship_extra["scenario"]["status"] = "lost"
	var main := _main(hr[0])
	await _frames(3)
	hr[0].step_once()
	await _frames(2)
	var all: Array = []
	_walk(main._node, all)
	var strips := all.filter(func(n: Node) -> bool: return n is StatusStrip and n.show_reason)
	assert_int(strips.size()).is_equal(1)
	var reason: Label = strips[0]._reason
	assert_str(reason.text).contains("NOBODY ANSWERED")
	assert_int(reason.autowrap_mode).is_not_equal(TextServer.AUTOWRAP_OFF)
	assert_bool(reason.get_global_rect().end.x <= float(_vp.size.x) + 1.0).is_true()
	main.show_panel("eps")
	await _frames(3)
	var p: PanelBase = main._node
	p.select("eps_trunk_a") if false else p.select(p.ids[0])
	await _frames(3)
	var prio := p.find_child("*", true, false)
	var buttons: Array = []
	_walk(p, buttons)
	var caps := buttons.filter(func(n: Node) -> bool: return n is PanelButton and n.caption.begins_with("PRIORITY")).map(func(n: PanelButton) -> String: return n.caption)
	if not caps.is_empty():
		assert_array(caps).contains(["PRIORITY - 1", "PRIORITY + 1"])
		var pbs := buttons.filter(func(n: Node) -> bool: return n is PanelButton and n.caption.begins_with("PRIORITY"))
		for b: PanelButton in pbs:
			assert_str(b.sub_caption).is_empty()
	main.queue_free()
	await _frames(3)


func _press_ctl(p: Node, key: String, times: int = 1) -> void:
	for i in times:
		(p.find_child("ctl_" + key, true, false) as PanelButton).pressed.emit()


func test_authority_rules_follow_the_sim_for_start_confirm_and_abort() -> void:
	_size("desktop")
	var host := _real_host()
	var main := _main(host)
	await _frames()
	main.show_panel("weapons")
	await _frames(2)
	var p: PanelBase = main._node
	_press_ctl(p, "avail_captain")
	_press_ctl(p, "avail_xo")
	host.step_once()
	await _frames(2)
	assert_array(p.allowed_authorities()).is_equal(["ops"])
	_press_ctl(p, "ad_start", 2)
	host.step_once()
	await _frames(2)
	var auth: Dictionary = host.snapshot["ship"]["weapons"]["autodestruct"]["auth"]
	assert_str(auth["started_by"]).is_equal("ops")
	# the captain returns: only the captain can confirm an ops start; ops cannot abort now
	_press_ctl(p, "avail_captain")
	host.step_once()
	await _frames(2)
	assert_array(p.allowed_authorities()).is_equal(["captain"])
	assert_bool(host.send({"type": "autodestruct_abort", "by": "ops"})["accepted"]).is_false()
	_press_ctl(p, "ad_confirm", 2)
	host.step_once()
	await _frames(2)
	assert_str(host.snapshot["ship"]["weapons"]["autodestruct"]["state"]).is_equal("counting")
	# both away again: now ops may abort, and the panel sends it as ops
	_press_ctl(p, "avail_captain")
	host.step_once()
	await _frames(2)
	assert_array(p.allowed_authorities()).is_equal(["ops"])
	assert_str(p.acting("abort")).is_equal("ops")
	_press_ctl(p, "ad_abort")
	host.step_once()
	assert_str(host.snapshot["ship"]["weapons"]["autodestruct"]["state"]).is_equal("aborted")
	main.queue_free()
	await _frames(3)


func test_a_refused_load_shows_the_reason_from_the_runtime() -> void:
	_size("desktop")
	var host := _real_host()
	for i in 4:
		host.step_once()
	assert_bool(host.save_slot("good")).is_true()
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_DIR + "/good.json"))
	var cases := {"future": {"version": 99}, "otherboat": {"ship_id": "not-this-ship"}}
	for k: String in cases:
		var bad: Dictionary = (d as Dictionary).duplicate(true)
		bad.merge(cases[k], true)
		var f := FileAccess.open(SAVE_DIR + "/%s.json" % k, FileAccess.WRITE)
		f.store_string(JSON.stringify(bad))
		f.close()
	var main := _main(host)
	await _frames()
	main.show_saves()
	await _frames(2)
	var reasons := {}
	for k: String in cases:
		assert_bool(host.load_slot(k)).is_false()
		assert_str(host.last_error).override_failure_message(k).is_not_empty()
		assert_bool(host.last_error.contains("damaged or from another ship")).is_false()
		reasons[host.last_error] = true
		assert_int(int(host.snapshot["tick"])).is_equal(4)
	assert_int(reasons.size()).is_equal(2)
	var screen: SaveLoadScreen = main._node
	screen._refresh(true)
	await _frames(2)
	_press_load_twice(screen, "future")
	assert_str(screen._msg.text).contains("LOAD FAILED")
	assert_str(screen._msg.text).contains(host.last_error.to_upper())
	main.queue_free()
	await _frames(3)


func _press_load_twice(screen: Node, slot: String) -> void:
	for i in 2:
		(screen.find_child("slot_load_" + slot, true, false) as PanelButton).pressed.emit()


func _slider_problems(main: Control, label: String) -> Array:
	var out: Array = []
	var all: Array = []
	_walk(main._node, all)
	var sliders := all.filter(func(n: Node) -> bool: return n is PanelSlider and (n as Control).is_visible_in_tree())
	var min_gap := UiScale.dp(10.0)
	for s: PanelSlider in sliders:
		if s.is_clipped():
			out.append("%s slider caption cut '%s' (%s px wide)" % [label, s.label, s.size.x])
		var r := s.text_rects()
		if not r.is_empty() and float(r["value"].position.x) - float(r["label"].end.x) < min_gap:
			out.append("%s slider '%s' label touches its value" % [label, s.label])
	# neighbours in one row: the value of the left one and the label of the right one keep a gap
	for a: PanelSlider in sliders:
		for b: PanelSlider in sliders:
			if a == b or a.get_parent() != b.get_parent():
				continue
			var ga := a.get_global_rect()
			var gb := b.get_global_rect()
			if absf(ga.position.y - gb.position.y) < 2.0 and gb.position.x >= ga.end.x - 1.0:
				var ra := a.text_rects()
				var rb := b.text_rects()
				var gap := (gb.position.x + float(rb["label"].position.x)) - (ga.position.x + float(ra["value"].end.x))
				if gap < min_gap:
					out.append("%s '%s' value and '%s' label only %.1f px apart" % [label, a.label, b.label, gap])
	return out


func test_slider_captions_are_whole_and_neighbours_keep_a_gap_at_text_1_6() -> void:
	var problems: Array = []
	var seen := 0
	UiSettings.text_scale = 1.6
	for key in ["desktop", "landscape"]:
		_size(key)
		var hr := _fake_host()
		var main := _main(hr[0])
		await _frames(3)
		for id: String in hr[0].panel_ids():
			main._open(id)
			hr[0].step_once()
			await _frames(3)
			for cid: String in (main._node as PanelBase).wide_ids.slice(0, 3):
				(main._node as PanelBase).select(cid)
				await _frames(2)
				problems.append_array(_slider_problems(main, "%s '%s' sel %s" % [key, id, cid]))
				seen += (main._node as PanelBase).find_children("*", "PanelSlider", true, false).size()
		main.queue_free()
		await _frames(3)
	UiSettings.text_scale = 1.0
	assert_int(seen).is_greater(10)
	assert_array(problems).override_failure_message("\n".join(PackedStringArray(problems.slice(0, 40)))).is_empty()


func test_button_regrows_for_a_bigger_text_size_with_the_same_caption() -> void:
	var b := TngButton.new()
	b.set_caption("A REASONABLY LONG CAPTION", "AND A SUB CAPTION")
	var before := b.custom_minimum_size
	UiSettings.set_text_scale(1.6)
	b.set_caption("A REASONABLY LONG CAPTION", "AND A SUB CAPTION")
	assert_bool(b.custom_minimum_size.y > before.y or b.custom_minimum_size.x > before.x).is_true()
	b.free()

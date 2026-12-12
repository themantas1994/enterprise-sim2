extends GdUnitTestSuite
## Phase 10 engineering sandbox, UI side: the host clock (pause, one tick, 1x 2x 4x, effective speed), the trend store, the
## flow-model relations, the selection dock, the sandbox screen and the clock bar. Real ShipRuntime and real SimHost; the host is
## stepped by hand (it is not in the tree, so no frame ever steps it).

const HostScript := preload("res://ui/sim_host.gd")
const SHIP := "res://ships/1701d.json"
const SET_PATH := "user://test_settings_p10.cfg"
const SAVE_DIR := "user://test_saves_p10"
const SIZES := {"desktop": [Vector2i(1280, 720), 1.0, 1.0], "landscape": [Vector2i(1440, 720), 2.5, 1.5], "portrait": [Vector2i(720, 1440), 2.5, 1.5]}

var _vp: SubViewport


func before_test() -> void:
	_vp = null
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiScale.clear_override()
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	var d := DirAccess.open(SAVE_DIR)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute(SAVE_DIR + "/" + f)
		DirAccess.remove_absolute(SAVE_DIR)


func _host(seed_value: int = 7) -> Node:
	var host: Node = HostScript.new()
	host.auto_start = false
	host.save_dir = SAVE_DIR
	host.budget_usec = 0   # no wall-time cap: the tests count steps
	assert_bool(host.start(SHIP, seed_value)).is_true()
	return auto_free(host)


func _frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func _size(key: String) -> void:
	var cfg: Array = SIZES[key]
	UiScale.set_override(cfg[1], cfg[2])
	if _vp == null:
		_vp = SubViewport.new()
		_vp.disable_3d = true
		add_child(_vp)
		auto_free(_vp)
	_vp.size = cfg[0]


func _main(host: Node) -> Control:
	var main: Control = (load("res://ui/main.tscn") as PackedScene).instantiate()
	main.host = host
	main.load_settings = false
	main.resize_delay = 0.0
	_vp.add_child(main)
	return main


## Runs the host to exactly `tick` with frames of `delta` (a multiple of the chunk each frame brings).
func _run_to(host: Node, tick: int, delta: float) -> void:
	while int(host.snapshot["tick"]) < tick:
		host.advance(delta)
	assert_int(int(host.snapshot["tick"])).is_equal(tick)


# ---- clock ------------------------------------------------------------------------------------------

func test_pause_holds_the_ship_and_one_step_is_exactly_one_tick() -> void:
	var host := _host()
	host.start_free_play(7, "warp_ready", "quiet")
	host.advance(0.35)
	assert_int(int(host.snapshot["tick"])).is_equal(3)
	host.set_paused(true)
	assert_int(host.advance(5.0)).is_equal(0)
	assert_int(int(host.snapshot["tick"])).is_equal(3)
	assert_bool(host.step_paused()).is_true()
	assert_int(int(host.snapshot["tick"])).is_equal(4)
	host.set_paused(false)
	assert_bool(host.step_paused()).is_false()   # only while paused
	assert_int(int(host.snapshot["tick"])).is_equal(4)


func test_speeds_are_1_2_and_4_and_scale_the_fixed_steps_per_frame() -> void:
	var host := _host()
	host.start_free_play(7)
	assert_bool(host.set_speed(3)).is_false()
	assert_int(host.speed).is_equal(1)
	for n: int in [1, 2, 4]:
		assert_bool(host.set_speed(n)).is_true()
		assert_int(host.advance(0.1)).is_equal(n)   # the step is always 0.1 s of ship time, only their number grows
	host.set_speed(4)
	assert_int(host.advance(2.0)).is_equal(20)   # a long frame is capped (5 steps per frame at 1x, 20 at 4x)


func test_the_same_commands_at_the_same_ticks_give_the_same_ship_at_any_speed() -> void:
	var cmds := {200: {"type": "set_warp", "value": 4.0}, 400: {"type": "sandbox_fault", "kind": "eps_conduit_cut", "target": "eps_trunk_a"}, 520: {"type": "sandbox_fault", "kind": "nacelle_injector", "target": "port"}}
	var snaps: Array = []
	for plan: String in ["1x", "4x", "mixed"]:
		var host := _host(13)
		host.start_free_play(13, "warp_ready", "manual")
		var delta := 0.1
		if plan == "4x":
			host.set_speed(4)
		var t := 0
		for at: int in cmds:
			if plan == "mixed":   # pause for a while, step once, resume at another speed
				host.set_speed(2 if at == 200 else 4)
			_run_to(host, at, delta)
			if plan == "mixed":
				host.set_paused(true)
				host.advance(3.0)
				assert_int(int(host.snapshot["tick"])).is_equal(at)
				host.set_paused(false)
			assert_bool(host.send(cmds[at]).get("accepted", false)).is_true()
			t = at
		_run_to(host, 800, delta)
		snaps.append(host.snapshot)
	assert_dict(snaps[1]).is_equal(snaps[0])
	assert_dict(snaps[2]).is_equal(snaps[0])


func test_the_effective_speed_shows_a_machine_that_cannot_keep_up() -> void:
	var host := _host()
	host.start_free_play(7)
	host.set_speed(4)
	for i in 4:
		host.advance(0.25)   # one second of wall time at 4x: 10 steps each, all of them done
	assert_float(host.effective_speed).is_equal_approx(4.0, 0.01)
	assert_bool(host.lagging()).is_false()
	host.budget_usec = 1   # a frame may spend one microsecond: one step per frame
	for i in 4:
		host.advance(0.25)
	assert_float(host.effective_speed).is_less(2.0)
	assert_bool(host.lagging()).is_true()
	host.set_paused(true)
	assert_float(host.effective_speed).is_equal(0.0)
	assert_bool(host.lagging()).is_false()


func test_restart_repeats_the_configuration_mode_and_seed_and_a_loaded_run_remembers_them() -> void:
	var host := _host()
	assert_bool(host.restart_sandbox()).is_false()   # no free play yet
	host.start_free_play(42, "warp_ready", "manual")
	var fresh: Dictionary = host.snapshot
	host.advance(5.0)
	host.send({"type": "set_warp", "value": 3.0})
	host.advance(1.0)
	assert_bool(host.save_slot("mid")).is_true()
	host.advance(1.0)
	assert_bool(host.restart_sandbox()).is_true()
	assert_dict(host.snapshot).is_equal(fresh)
	assert_bool(host.load_slot("mid")).is_true()   # the sim, not the UI, carries the options
	host.send({"type": "sandbox_fault_mode", "value": "quiet"})
	host.restart_sandbox()
	assert_dict(host.sandbox_info()).contains_key_value("mode", "quiet")
	assert_dict(host.sandbox_info()).contains_key_value("config", "warp_ready")
	assert_dict(host.sandbox_info()).contains_key_value("seed", 42)
	host.start_scenario("coolant_leak")
	assert_bool(host.restart_sandbox()).is_false()


# ---- trend store ------------------------------------------------------------------------------------

func test_the_trend_store_samples_marks_commands_and_faults_and_starts_over_on_a_load() -> void:
	var host := _host()
	host.start_free_play(7, "warp_ready", "manual")
	_run_to(host, 50, 0.1)
	var s: Dictionary = host.trends.series("warp_core")
	assert_int(s["ticks"].size()).is_equal(10)   # one sample per 5 ticks
	assert_int(s["power"].size()).is_equal(10)
	assert_int(host.trends.series("shield_grid")["demand"].size()).is_equal(10)   # consumers have a requested-power line
	assert_array(host.trends.series("eps_trunk_a")["demand"]).is_empty()
	host.send({"type": "set_warp", "value": 2.0})
	assert_bool(host.send({"type": "no_such_command"}).get("accepted", true)).is_false()   # refused commands leave no mark
	host.send({"type": "sandbox_fault", "kind": "eps_conduit_cut", "target": "eps_trunk_a"})
	host.advance(0.3)
	var kinds: Array = host.trends.marks.map(func(m: Dictionary) -> String: return m["kind"])
	assert_array(kinds).contains(["command", "command", "fault"])
	assert_int(kinds.count("command")).is_equal(2)
	host.start_free_play(7)   # a new run: a new history
	assert_array(host.trends.marks).is_empty()
	assert_array(host.trends.series("warp_core")["ticks"]).is_empty()


func test_the_trend_store_is_bounded() -> void:
	var t := TrendStore.new()
	for i in 2000:
		t.record({"tick": i * TrendStore.SAMPLE_TICKS, "components": {"a": {"power": float(i), "temp": 1.0}}, "ship": {}})
		t.mark(i, "command", "x")
	assert_int(t.ticks.size()).is_equal(TrendStore.MAX_SAMPLES)
	assert_int(t.series("a")["power"].size()).is_equal(TrendStore.MAX_SAMPLES)
	assert_int(t.marks.size()).is_equal(TrendStore.MAX_MARKS)


# ---- relations --------------------------------------------------------------------------------------

func _tiny(cut_c3: bool) -> Array:
	var topo: Array[Dictionary] = [
		{"id": "c1", "from": "P", "to": "J"}, {"id": "c2", "from": "J", "to": "L"},
		{"id": "c3", "from": "P", "to": "L"}, {"id": "c4", "from": "J", "to": "M"},
	]
	var comps := {
		"P": {"kind": "producer", "state": "online", "power": 100.0}, "J": {"kind": "junction", "state": "ok", "power": 0.0},
		"L": {"kind": "consumer", "state": "ok", "power": 60.0}, "M": {"kind": "consumer", "state": "ok", "power": 40.0},
		"c1": {"kind": "conduit", "state": "ok", "power": 100.0, "load": 0.5},
		"c2": {"kind": "conduit", "state": "ok", "power": 60.0, "load": 0.3},
		"c3": {"kind": "conduit", "state": "cut" if cut_c3 else "ok", "power": 0.0, "load": 0.0},
		"c4": {"kind": "conduit", "state": "ok", "power": 40.0, "load": 0.2},
	}
	return [topo, {"components": comps}]


func test_relations_name_feeds_loads_and_idle_routes_and_never_offer_a_cut_conduit() -> void:
	var tg := _tiny(false)
	var r := FlowModel.relations(tg[1], tg[0], "c2")
	assert_bool(r["carrying"]).is_true()
	assert_array(r["up"]).contains_exactly(["c1"])
	assert_array(r["down"]).is_empty()
	assert_array(r["standby"]).contains_exactly(["c3"])   # idle but usable: a route that could take over
	var n := FlowModel.relations(tg[1], tg[0], "J")
	assert_array(n["up"]).contains_exactly(["c1"])
	assert_array(n["down"]).contains_exactly(["c2", "c4"])
	var l := FlowModel.relations(tg[1], tg[0], "L")
	assert_array(l["up"]).contains_exactly(["c2", "c1"])
	assert_array(l["standby"]).contains_exactly(["c3"])
	var cut := _tiny(true)
	assert_array(FlowModel.relations(cut[1], cut[0], "L")["standby"]).is_empty()
	var dead := FlowModel.relations(cut[1], cut[0], "c3")
	assert_bool(dead["carrying"]).is_false()


func test_relations_on_the_real_ship_follow_the_flow_around_a_cut_trunk() -> void:
	var host := _host(3)
	host.start_free_play(3, "warp_ready", "manual")
	host.send({"type": "set_warp", "value": 5.0})
	_run_to(host, 600, 0.1)
	var topo := SelectionDock.topology()
	var before := FlowModel.relations(host.snapshot, topo, "eps_hub_a")
	assert_array(before["up"]).contains(["eps_trunk_a"])
	assert_array(before["down"]).contains(["eps_sub_saucer"])
	assert_array(before["standby"]).contains(["eps_cross_link"])   # idle, but a way for hub A to be fed from hub B
	host.send({"type": "sandbox_fault", "kind": "eps_conduit_cut", "target": "eps_trunk_a"})
	host.advance(1.0)
	var after := FlowModel.relations(host.snapshot, topo, "eps_hub_a")
	assert_array(after["up"]).contains(["eps_cross_link"])   # the backup route now carries the flow
	assert_array(after["up"]).not_contains(["eps_trunk_a"])
	assert_array(after["standby"]).not_contains(["eps_trunk_a"])
	assert_float(float(host.snapshot["components"]["eps_cross_link"]["power"])).is_greater(float(host.snapshot["components"]["eps_sub_saucer"]["power"]) - 1.0)


# ---- selection dock ---------------------------------------------------------------------------------

func _dock(host: Node) -> SelectionDock:
	var d := SelectionDock.new()
	d.host = host
	add_child(d)
	return auto_free(d)


func test_the_dock_isolates_and_restores_a_conduit_and_says_why_a_command_is_refused() -> void:
	var host := _host()
	host.start_free_play(7, "warp_ready", "manual")
	host.advance(1.0)
	var dock := _dock(host)
	dock.show_id("eps_trunk_a")
	assert_object(dock.find_child("dock_isolate", true, false)).is_not_null()
	(dock.find_child("dock_isolate", true, false) as PanelButton).pressed.emit()
	assert_str(dock.find_child("Result", true, false) if false else dock._result.value_text).contains("SENT")
	host.advance(0.3)
	assert_bool(host.snapshot["components"]["eps_trunk_a"]["cut"]).is_true()
	assert_object(dock.find_child("dock_restore", true, false)).is_not_null()   # the button follows the state
	assert_array(host.trends.marks.map(func(m: Dictionary) -> String: return m["kind"])).contains(["command"])
	(dock.find_child("dock_restore", true, false) as PanelButton).pressed.emit()
	host.advance(0.3)
	assert_bool(host.snapshot["components"]["eps_trunk_a"]["cut"]).is_false()
	var res := dock.command({"type": "cut_conduit", "target": "warp_core"})
	assert_bool(res["accepted"]).is_false()
	assert_str(dock._result.value_text).contains("REFUSED").contains("TARGET MUST BE A CONDUIT")


func test_the_dock_changes_a_consumers_allocation_and_priority() -> void:
	var host := _host()
	host.start_free_play(7, "warp_ready", "manual")
	host.advance(1.0)
	var dock := _dock(host)
	dock.show_id("shield_grid")
	var prio := int(host.snapshot["components"]["shield_grid"]["priority"])
	(dock.find_child("dock_prio_up", true, false) as PanelButton).pressed.emit()
	(dock.find_child("dock_alloc_down", true, false) as PanelButton).pressed.emit()
	host.advance(0.3)
	var c: Dictionary = host.snapshot["components"]["shield_grid"]
	assert_int(int(c["priority"])).is_equal(prio + 1)
	assert_float(float(c["allocation"])).is_equal_approx(0.9, 0.001)
	assert_str(dock._ro_power.value_text).contains("/")   # delivered / requested


func test_the_dock_goes_to_the_owning_station() -> void:
	var host := _host()
	host.advance(0.1)
	var dock := _dock(host)
	var got: Array = []
	host.station_requested.connect(func(pid: String) -> void: got.append(pid))
	dock.show_id("eps_trunk_a")
	var pid := dock.owning_station("eps_trunk_a")
	assert_str(pid).is_not_empty()
	assert_array(host.panel_components(pid)).contains(["eps_trunk_a"])
	assert_bool(dock.go_to_station()).is_true()
	assert_array(got).is_equal([pid])


# ---- sandbox screen and clock bar -------------------------------------------------------------------

func test_the_sandbox_screen_starts_resets_and_injects_with_confirmations() -> void:
	_size("desktop")
	var host := _host()
	var main := _main(host)
	await _frames()
	main.show_sandbox()
	await _frames()
	var screen := main._node as SandboxScreen
	assert_object(screen).is_not_null()
	(screen.find_child("cfg_warp_ready", true, false) as PanelButton).pressed.emit()
	(screen.find_child("mode_manual", true, false) as PanelButton).pressed.emit()
	(screen.find_child("sandbox_seed", true, false) as LineEdit).text = "77"
	(screen.find_child("sandbox_start", true, false) as PanelButton).pressed.emit()
	await _frames()
	assert_dict(host.sandbox_info()).contains_key_value("config", "warp_ready")
	assert_dict(host.sandbox_info()).contains_key_value("mode", "manual")
	assert_dict(host.sandbox_info()).contains_key_value("seed", 77)
	for i in 30:
		host.step_once()
	# a run is going: the first press of start only asks, the second discards it
	(screen.find_child("sandbox_start", true, false) as PanelButton).pressed.emit()
	assert_int(int(host.snapshot["tick"])).is_equal(30)
	assert_bool(screen.is_armed("sandbox_start")).is_true()
	(screen.find_child("sandbox_start", true, false) as PanelButton).pressed.emit()
	assert_int(int(host.snapshot["tick"])).is_equal(0)
	# faults, with the reason for a refusal
	for i in 5:
		host.step_once()
	(screen.find_child("fault_leak", true, false) as PanelButton).pressed.emit()
	assert_str(screen._result.value_text).contains("RAISED")
	(screen.find_child("fault_leak", true, false) as PanelButton).pressed.emit()
	assert_str(screen._result.value_text).contains("REFUSED")
	(screen.find_child("fault_inj_port", true, false) as PanelButton).pressed.emit()
	assert_str(screen._result.value_text).contains("RAISED")
	host.step_once()
	assert_int(host.snapshot["ship"]["freeplay"]["active_faults"].size()).is_equal(2)
	# reset needs the second press and brings back the chosen start
	(screen.find_child("sandbox_reset", true, false) as PanelButton).pressed.emit()
	assert_int(host.snapshot["ship"]["freeplay"]["active_faults"].size()).is_equal(2)
	(screen.find_child("sandbox_reset", true, false) as PanelButton).pressed.emit()
	assert_int(int(host.snapshot["tick"])).is_equal(0)
	assert_int(host.snapshot["ship"]["freeplay"]["active_faults"].size()).is_equal(0)
	assert_dict(host.sandbox_info()).contains_key_value("seed", 77)
	main.queue_free()
	await _frames()


func test_quiet_mode_refuses_manual_faults_on_the_screen() -> void:
	_size("desktop")
	var host := _host()
	var main := _main(host)
	await _frames()
	main.show_sandbox()
	await _frames()
	var screen := main._node as SandboxScreen
	(screen.find_child("mode_quiet", true, false) as PanelButton).pressed.emit()
	(screen.find_child("sandbox_start", true, false) as PanelButton).pressed.emit()
	for i in 3:
		host.step_once()
	(screen.find_child("fault_inj_stbd", true, false) as PanelButton).pressed.emit()
	assert_str(screen._result.value_text).contains("QUIET OPERATION")
	(screen.find_child("mode_manual", true, false) as PanelButton).pressed.emit()   # switching on a running sandbox is a command
	assert_dict(host.sandbox_info()).contains_key_value("mode", "manual")
	main.queue_free()
	await _frames()


func test_the_clock_bar_follows_the_host() -> void:
	_size("desktop")
	var host := _host()
	var main := _main(host)
	await _frames()
	var bar := main.find_child("sandbox_bar", true, false) as SandboxBar
	assert_bool(bar.visible).is_false()   # a scenario or the plain start has no sandbox clock
	host.start_free_play(7, "warp_ready", "quiet")
	await _frames()
	assert_bool(bar.visible).is_true()
	(bar.find_child("sb_pause", true, false) as PanelButton).pressed.emit()
	assert_bool(host.paused).is_true()
	var t0 := int(host.snapshot["tick"])
	(bar.find_child("sb_step", true, false) as PanelButton).pressed.emit()
	assert_int(int(host.snapshot["tick"])).is_equal(t0 + 1)
	(bar.find_child("sb_speed_4", true, false) as PanelButton).pressed.emit()
	(bar.find_child("sb_pause", true, false) as PanelButton).pressed.emit()
	assert_bool(host.paused).is_false()
	assert_int(host.speed).is_equal(4)
	assert_str((bar.find_child("sb_status", true, false) as Readout).value_text).contains("T+")
	host.start_scenario("coolant_leak")
	await _frames()
	assert_int(host.speed).is_equal(1)
	assert_bool(bar.visible).is_false()
	host.set_paused(true)   # a pause is never hidden: the bar must offer the way out
	await _frames()
	assert_bool(bar.visible).is_true()
	main.queue_free()
	await _frames()


func _problems(root: Node, label: String, vp_w: float) -> Array:
	var out: Array = []
	var all: Array = []
	_walk(root, all)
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
		if c is BaseButton or c is Range or c is LineEdit or c.is_in_group("touch_target"):
			if c.size.x < min_px or c.size.y < min_px:
				out.append("%s small %s %s" % [label, c.get_path(), c.size])
		if c.get_global_rect().end.x > vp_w + 1.0:
			out.append("%s overflows right %s %s" % [label, c.get_path(), c.get_global_rect()])
	return out


func _walk(n: Node, out: Array) -> void:
	out.append(n)
	for c in n.get_children():
		_walk(c, out)


func test_sandbox_screen_bar_and_flow_map_fit_phones_and_desktop_at_every_text_size() -> void:
	var problems: Array = []
	for scale_value in [1.0, 1.6, 0.8]:
		UiSettings.text_scale = scale_value
		for key: String in SIZES:
			_size(key)
			var host := _host()
			host.start_free_play(7, "warp_ready", "manual")
			host.set_paused(true)
			var main := _main(host)
			await _frames(3)
			host.step_paused()
			var bar := main.find_child("sandbox_bar", true, false)
			problems.append_array(_problems(bar, "%s %.1f bar" % [key, scale_value], float(_vp.size.x)))
			main.show_sandbox()
			await _frames(3)
			problems.append_array(_problems(main._node, "%s %.1f sandbox" % [key, scale_value], float(_vp.size.x)))
			main.show_panel("flow_map")
			await _frames(3)
			var fm: Node = main._node
			fm.map.select_id("eps_trunk_a")
			await _frames(2)
			problems.append_array(_problems(fm, "%s %.1f flow_map" % [key, scale_value], float(_vp.size.x)))
			main.show_panel("nacelles")
			await _frames(3)
			problems.append_array(_problems(main._node, "%s %.1f nacelles" % [key, scale_value], float(_vp.size.x)))
			main.queue_free()
			await _frames(3)
	UiSettings.text_scale = 1.0
	assert_array(problems).override_failure_message("\n".join(PackedStringArray(problems.slice(0, 60)))).is_empty()


# ---- flow map and nacelle display -------------------------------------------------------------------

func test_the_flow_map_halos_feeds_loads_and_the_backup_route_and_publishes_the_selection() -> void:
	_size("desktop")
	var host := _host(3)
	host.start_free_play(3, "warp_ready", "manual")
	host.send({"type": "set_warp", "value": 5.0})
	_run_to(host, 600, 0.1)
	var main := _main(host)
	await _frames(3)
	main.show_panel("flow_map")
	await _frames(3)
	var map: FlowMap = main._node.map
	map.select_id("eps_sub_saucer")
	assert_str(host.selection).is_equal("eps_sub_saucer")
	assert_str(map.related_role("eps_trunk_a")).is_equal("up")
	assert_str(map.related_role("ld_shield_grid")).is_equal("down")
	assert_str(map.related_role("eps_cross_link")).is_equal("standby")   # idle: thin halo, not flow
	host.send({"type": "sandbox_fault", "kind": "eps_conduit_cut", "target": "eps_trunk_a"})
	host.advance(1.0)
	await _frames(2)
	assert_str(map.line_state("eps_trunk_a")).is_equal(FlowModel.S_DEAD)   # stopped line, hollow with a cross
	assert_str(map.related_role("eps_trunk_a")).is_equal("")
	assert_str(map.related_role("eps_cross_link")).is_equal("up")   # the backup route carries the flow now
	assert_int(map.line_dir("eps_cross_link")).is_not_equal(0)
	assert_bool(main._node.dock.visible).is_true()
	main.queue_free()
	await _frames()


func test_the_nacelle_view_says_why_warp_is_limited_and_shows_each_nacelle_apart() -> void:
	var lim := func(p: Dictionary, q: Dictionary = {}) -> Dictionary: return NacelleModel.limit({"ship": {"propulsion": p}}, {"ship": {"propulsion": q}})
	assert_str(lim.call({"warp_stress": 0.2})["kind"]).is_equal("none")
	assert_str(NacelleModel.limit_text(lim.call({"warp_stress": 0.85, "throttled": true, "warp_sustained": 9.2}))).is_equal("THROTTLED TO WARP 9.2")
	assert_str(NacelleModel.limit_text(lim.call({"warp_stress": 0.95, "shutdown_left": 181}))).is_equal("PLASMA PURGE 19 S")
	assert_str(NacelleModel.limit_text(lim.call({"warp_stress": 0.6}, {"warp_stress": 0.7}))).is_equal("RECOVERING, STRESS 60%")
	assert_str(lim.call({"warp_stress": 0.7}, {"warp_stress": 0.6})["kind"]).is_equal("none")   # rising is not recovering
	var snap := {"ship": {"nacelles": {"port": {"attached": true, "plasma_flow": 0.9, "coil_heat": 0.7, "coils_ok": 18}, "stbd": {"attached": true, "plasma_flow": 0.4, "coil_heat": 0.1, "coils_ok": 18}},
		"propulsion": {"warp": 5.0}}, "components": {"warp_nacelle_port": {"power": 100.0, "demand": 174.0, "allocation": 1.0}, "warp_nacelle_stbd": {"power": 174.0, "demand": 174.0, "allocation": 1.0}}}
	var v := NacelleModel.view(snap, {})
	assert_float(v["sides"]["port"]["power"]).is_equal(100.0)
	assert_float(v["sides"]["port"]["want"]).is_equal(174.0)
	assert_str(v["sides"]["port"]["heat_style"]).is_not_equal(v["sides"]["stbd"]["heat_style"])   # hot coils differ by outline, not colour alone

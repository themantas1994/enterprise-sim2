extends GdUnitTestSuite
## Button-driven win and lose paths of the six Phase 6 scenarios (ADR 0003 section 5) against the real ShipRuntime and
## ships/1701d.json. The scripted player only presses screen controls (station menu, quick tabs, panel controls);
## it never calls SimHost.send. Pattern: test_ui_scenarios.gd.

const HostScript := preload("res://ui/sim_host.gd")
const SHIP := "res://ships/1701d.json"

var _host: Node
var _main: Control


func before_test() -> void:
	UiScale.set_override(1.0, 1.0)
	_host = HostScript.new()
	_host.auto_start = false
	_host.paused = true
	assert_bool(_host.start(SHIP, 1)).is_true()
	add_child(_host)
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child(vp)
	_main = (load("res://ui/main.tscn") as PackedScene).instantiate()
	_main.host = _host
	vp.add_child(_main)


func after_test() -> void:
	UiScale.clear_override()
	if is_instance_valid(_main):
		_main.get_parent().queue_free()
	if is_instance_valid(_host):
		remove_child(_host)
		_host.free()
	await get_tree().process_frame
	await get_tree().process_frame


func _press(name: String) -> void:
	var b := _main.find_child(name, true, false)
	assert_object(b).override_failure_message("no control named " + name).is_not_null()
	if b != null:
		b.pressed.emit()


func _panel() -> PanelBase:
	return _main._body.get_child(0) as PanelBase


func _go(tab: String) -> void:
	_press("tab_" + tab)
	_host.step_once()


func _start(id: String) -> void:
	_press("tab_menu")
	_press("scenario_" + id)
	_host.step_once()


func _run(ticks: int) -> void:
	for i in ticks:
		_host.step_once()


func _sc() -> Dictionary:
	return _host.snapshot["ship"]["scenario"]


func _ship(section: String) -> Dictionary:
	return _host.snapshot["ship"].get(section, {})


func _run_until_over(limit: int) -> void:
	for i in limit:
		if _sc().get("status", "running") != "running":
			return
		_host.step_once()


func _set_slider(name: String, v: float) -> void:
	var s := _main.find_child(name, true, false) as PanelSlider
	assert_object(s).override_failure_message("no slider " + name).is_not_null()
	if s != null:
		s.value = v
		_panel().flush_controls()


func test_the_injectors_button_closes_and_opens_both_nacelles_at_warp_0() -> void:
	_go("nacelles")
	_run(3)
	for side in ["port", "stbd"]:
		var was: bool = _ship("nacelles")[side]["injectors_closed"]
		assert_bool(was).is_false()
		_press("ctl_inj_" + side)       # open injectors: the press closes them
		_run(3)
		assert_bool(_ship("nacelles")[side]["injectors_closed"]).override_failure_message(side + " not closed").is_true()
		assert_str((_panel().find_child("ctl_inj_" + side, true, false) as PanelButton).sub_caption).is_equal("CLOSED")
		_press("ctl_inj_" + side)       # closed: the press opens them again
		_run(3)
		assert_bool(_ship("nacelles")[side]["injectors_closed"]).override_failure_message(side + " not opened").is_false()


func test_the_six_scenarios_are_in_the_station_menu() -> void:
	_press("tab_menu")
	for id in ["pod_containment_loss", "sif_idf_cascade", "saucer_separation_warp", "cold_start_aux", "bussard_refuel", "reduced_power_survival"]:
		assert_object(_main.find_child("scenario_" + id, true, false)).override_failure_message(id).is_not_null()


func test_pod_containment_loss_is_won_by_ejecting_the_pods_from_the_nacelles_panel() -> void:
	_start("pod_containment_loss")
	_go("nacelles")
	_press("ctl_pods")
	_run(2)
	assert_str(_sc()["status"]).is_equal("running")     # the first press only arms
	_press("ctl_pods")
	_run(5)
	assert_str(_sc()["status"]).is_equal("won")
	assert_bool(_ship("fuel")["pods_ejected"]).is_true()


func test_pod_containment_loss_is_lost_when_the_engineering_feed_is_cut_and_nothing_is_done() -> void:
	_start("pod_containment_loss")
	_go("eps")
	_panel().select("eps_sub_engineering")
	_host.step_once()
	var cut: PanelButton
	var stack: Array = [_panel()._ins_body]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is PanelButton and n.caption == "CUT":
			cut = n
		stack.append_array(n.get_children())
	assert_object(cut).is_not_null()
	cut.pressed.emit()                # the ejection system loses its power
	_run_until_over(1600)
	assert_str(_sc()["status"]).is_equal("lost")
	assert_str(str(_sc()["reason"])).is_not_empty()


func _assign_failed_generators(ticks: int) -> void:
	_go("damage_control")
	for t in ticks:
		if t % 5 == 0:
			var panel := _panel()
			var teams: Dictionary = _ship("damage_control").get("teams", {})
			for entry: Dictionary in _ship("damage_control").get("queue", []):
				var id := str(entry.get("id", ""))
				if id.begins_with("sif_gen_") and str(entry.get("team", "")) == "":
					for team: String in teams:
						if str(teams[team].get("state", "idle")) == "idle":
							panel.tile(team).pressed.emit()
							_press("row_" + id)
							break
		_host.step_once()


func test_sif_idf_cascade_is_won_by_sending_teams_to_the_failed_generators() -> void:
	_start("sif_idf_cascade")
	_assign_failed_generators(1750)
	_run_until_over(50)
	assert_str(_sc()["status"]).override_failure_message(str(_sc())).is_equal("won")


func test_sif_idf_cascade_is_won_by_a_level_1_diagnostic_of_the_sif_grid_at_the_start() -> void:
	_start("sif_idf_cascade")
	_go("computer")
	_panel().select("sif_grid")
	_host.step_once()
	_press("ctl_diag_1")
	assert_dict(_host.snapshot["ship"]["computer"].get("diag", {}).get("running", {})).is_empty()   # first press only arms
	_press("ctl_diag_1")
	_run_until_over(1800)
	assert_str(_sc()["status"]).override_failure_message(str(_sc())).is_equal("won")


func test_sif_idf_cascade_is_lost_when_nothing_is_done() -> void:
	_start("sif_idf_cascade")
	_run_until_over(1800)
	assert_str(_sc()["status"]).is_equal("lost")
	assert_str(str(_sc()["reason"])).is_not_empty()


func test_saucer_separation_is_won_by_crew_shields_separate_wait_release() -> void:
	_start("saucer_separation_warp")
	_go("computer")
	_press("ctl_crew")
	_go("shields")
	_set_slider("ctl_level", 1.0)
	_go("computer")
	_press("ctl_sep_start")
	_press("ctl_sep_start")
	_run(1100)
	assert_str(_sc()["status"]).override_failure_message(str(_sc())).is_equal("running")
	_run_until_over(600)       # the saucer sheds its warp field; no nacelle release (fatal at warp, D2)
	assert_str(_sc()["status"]).override_failure_message(str(_sc())).is_equal("won")


func test_saucer_separation_is_lost_by_releasing_a_nacelle_while_docked_at_warp() -> void:
	_start("saucer_separation_warp")
	_go("nacelles")
	_press("ctl_release_port")
	_press("ctl_release_port")
	_run_until_over(50)
	assert_str(_sc()["status"]).is_equal("lost")


func test_cold_start_is_won_by_the_warp_core_panel_buttons() -> void:
	_start("cold_start_aux")
	_go("warp_core")
	_press("ctl_start")
	for t in 1500:
		_run(5)
		var step := int(_ship("warp").get("step", 0))
		if step <= 1:
			_press("ctl_inject")          # refused until the chamber is heated
		elif step == 2:
			_press("ctl_pressurize")      # refused until the chamber is idle
		elif step >= 3:
			break
	assert_int(int(_ship("warp").get("step", 0))).override_failure_message(str(_ship("warp"))).is_equal(3)
	for t in 600:
		if str(_host.snapshot["components"]["warp_core"]["state"]) == "online":
			break
		_press("ctl_online")          # refused until the start-up has reached standby
		_run(5)
	assert_str(str(_host.snapshot["components"]["warp_core"]["state"])).override_failure_message(str(_sc())).is_equal("online")
	_press("ctl_mode")
	_set_slider("ctl_warp", 1.0)
	_run_until_over(2400)
	assert_str(_sc()["status"]).override_failure_message(str(_sc())).is_equal("won")


func test_cold_start_is_lost_when_nothing_is_done() -> void:
	_start("cold_start_aux")
	_run_until_over(2500)
	assert_str(_sc()["status"]).is_equal("lost")


func test_bussard_refuel_is_won_by_warp_4_and_the_collectors_on_the_fuel_panel() -> void:
	_start("bussard_refuel")
	_go("warp_core")
	_set_slider("ctl_warp", 4.0)
	_go("fuel")
	_press("ctl_bussard")
	_run_until_over(3100)
	assert_str(_sc()["status"]).override_failure_message(str(_sc())).is_equal("won")


func test_bussard_refuel_is_lost_when_the_deflector_is_stopped_and_the_collectors_are_refused() -> void:
	_start("bussard_refuel")
	_go("deflector")
	_press("ctl_gens_0")
	_go("fuel")
	_press("ctl_bussard")
	_run(3)
	assert_bool((_panel().find_child("ctl_bussard", true, false) as PanelButton).sub_caption.begins_with("NO:")).is_true()
	_run_until_over(3100)
	assert_str(_sc()["status"]).is_equal("lost")


func test_reduced_power_survival_is_won_by_mode_standby_and_supply_limit() -> void:
	_start("reduced_power_survival")
	_go("msd")
	_press("ctl_mode_reduced_power")
	_go("weapons")
	_press("ctl_standby_cold")
	_go("environment")
	_set_slider("ctl_limit", 0.5)
	_run_until_over(1600)
	assert_str(_sc()["status"]).override_failure_message(str(_sc())).is_equal("won")


func test_reduced_power_survival_is_lost_when_the_ship_stays_in_cruise() -> void:
	_start("reduced_power_survival")
	_run_until_over(1600)
	assert_str(_sc()["status"]).is_equal("lost")


# --- readability: nothing cut at the two target sizes, real ship file ---------------------------------

func test_no_text_is_cut_on_any_panel_at_1280x720_and_864x432_dp() -> void:
	var sizes := {"desktop": [Vector2i(1280, 720), 1.0, 1.0], "phone": [Vector2i(1440, 720), 2.5, 1.5]}
	var cut: Dictionary = {}
	for key: String in sizes:
		var cfg: Array = sizes[key]
		UiScale.set_override(cfg[1], cfg[2])
		for pid: String in _host.panel_ids():
			var vp := SubViewport.new()
			vp.size = cfg[0]
			add_child(vp)
			var inst: Control = (load("res://ui/panels/panel_%s.tscn" % pid) as PackedScene).instantiate()
			if not (inst is PanelBase):
				inst.free()      # the animated Phase 8 panels are swept in tests/ui/test_ui_phase8.gd
				vp.queue_free()
				continue
			var panel: PanelBase = inst
			panel.host = _host
			vp.add_child(panel)
			for i in 3:
				_host.step_once()
				await get_tree().process_frame
			var seen := {}
			var picks: Array = [""]
			for id: String in panel.wide_ids:
				var c := panel.comp(id)
				var sig := "%s|%s" % [c.get("kind", ""), c.has("countdown")]
				if not seen.has(sig):
					seen[sig] = true
					picks.append(id)
			for pick: String in picks:
				if pick != "":
					panel.select(pick)
				await get_tree().process_frame
				await get_tree().process_frame
				var stack: Array = [panel]
				while not stack.is_empty():
					var n: Node = stack.pop_back()
					stack.append_array(n.get_children())
					if not (n is Control and (n as Control).is_visible_in_tree()):
						continue
					if n is PanelButton:
						if n.is_truncated() and not n.sub_caption.begins_with("NO:"):
							cut["button %s @ %s '%s' '%s'" % [pid, key, n.caption, n.sub_caption]] = true
					elif n is Readout or n is BarGauge or n is SegBar:
						if n.is_clipped():
							cut["text %s @ %s '%s' '%s'" % [pid, key, n.label, n.value_text]] = true
			vp.queue_free()
		await get_tree().process_frame
	assert_array(cut.keys()).override_failure_message("cut: " + "\n".join(PackedStringArray(cut.keys()))).is_empty()

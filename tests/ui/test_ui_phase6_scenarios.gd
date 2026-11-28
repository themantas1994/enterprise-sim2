extends GdUnitTestSuite
## Button-driven win and lose paths of the six Phase 6 scenarios (ADR 0003 section 5), against the fake runtime
## with a scripted rule table. The scripted player only presses screen controls (station menu, quick tabs, panel
## controls); it never calls SimHost.send. PENDING: the real-runtime variants (pattern: test_ui_scenarios.gd)
## wait for ScenarioRegistry.ids() to list the six ids; until then these run against the fake only.

const P6 := preload("res://tests/ui/phase6_fixtures.gd")
const FakeRuntime := preload("res://tests/ui/fake_runtime.gd")
const HostScript := preload("res://ui/sim_host.gd")

var _host: Node
var _rt
var _main: Control


func _rules() -> Dictionary:
	return {
		"pod_containment_loss": {"ticks": 600, "steps": [{"cmd": {"type": "pods_eject"}}], "lose": [{"cmd": {"type": "cut_conduit"}}]},
		"sif_idf_cascade": {"ticks": 600, "steps": [{"cmd": {"type": "set_warp", "value": 0.0}}, {"cmd": {"type": "set_alert", "value": "yellow"}}, {"cmd": {"type": "assign_team", "team": "dc_team_1", "target": "sif_gen_p1"}}, {"cmd": {"type": "diag_run", "level": 4, "target": "sif_grid"}}], "lose": []},
		"saucer_separation_warp": {"ticks": 3000, "steps": [{"cmd": {"type": "sep_crew_battle_bridge", "value": true}}, {"cmd": {"type": "shield_set_level", "value": 1.0}}, {"cmd": {"type": "sep_start"}}, {"cmd": {"type": "nacelle_eject", "target": "port"}, "wait": 1200}], "lose": [{"cmd": {"type": "nacelle_eject", "target": "port"}, "unless_seen": "sep_start"}]},
		"cold_start_aux": {"ticks": 600, "steps": [{"cmd": {"type": "reactor_start", "target": "warp_core"}}, {"cmd": {"type": "core_inject"}}, {"cmd": {"type": "core_pressurize"}}, {"cmd": {"type": "reactor_online", "target": "warp_core"}}, {"cmd": {"type": "core_set_mode", "value": "warp"}}, {"cmd": {"type": "set_warp", "value": 1.0}}], "lose": []},
		"bussard_refuel": {"ticks": 600, "steps": [{"cmd": {"type": "deflector_set", "gens": 3}}, {"cmd": {"type": "bussard_set", "value": true}}, {"cmd": {"type": "set_warp", "value": 4.0}}], "lose": []},
		"reduced_power_survival": {"ticks": 600, "steps": [{"cmd": {"type": "set_mode", "value": "reduced_power"}}, {"cmd": {"type": "phaser_standby_set", "value": "cold"}}, {"cmd": {"type": "env_limit_set", "value": 0.5}}], "lose": []},
	}


func before_test() -> void:
	UiScale.set_override(1.0, 1.0)
	_rt = FakeRuntime.new(P6.components())
	_rt.scenario_list = _rules().keys()
	_rt.rules = _rules()
	var extra := P6.ship_extra()
	extra.erase("scenario")
	_rt.ship_extra = extra
	_host = HostScript.new()
	_host.auto_start = false
	_host.paused = true
	_host.use_runtime(_rt, P6.map_all(), "MW")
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


func _status() -> String:
	return str(_host.snapshot["ship"]["scenario"].get("status", ""))


func _set_slider(name: String, v: float) -> void:
	var s := _main.find_child(name, true, false) as PanelSlider
	assert_object(s).is_not_null()
	s.value = v
	_panel().flush_controls()


func test_the_six_ids_are_offered_by_the_station_menu() -> void:
	_press("tab_menu")
	for id: String in _rules():
		assert_object(_main.find_child("scenario_" + id, true, false)).override_failure_message(id).is_not_null()


func test_pod_containment_loss_win_by_ejecting_pods_lose_by_cutting_the_conduit() -> void:
	_start("pod_containment_loss")
	_go("nacelles")
	_press("ctl_pods")
	_run(2)
	assert_str(_status()).is_equal("running")
	_press("ctl_pods")
	_run(2)
	assert_str(_status()).is_equal("won")
	_start("pod_containment_loss")
	_go("eps")
	_panel().select("eps_trunk_a")
	_host.step_once()
	var cut: PanelButton
	var stack: Array = [_panel()._ins_body]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is PanelButton and n.caption == "CUT":
			cut = n
		stack.append_array(n.get_children())
	assert_object(cut).is_not_null()
	cut.pressed.emit()
	_run(2)
	assert_str(_status()).is_equal("lost")


func test_sif_idf_cascade_win_by_the_recovery_sequence_lose_by_waiting() -> void:
	_start("sif_idf_cascade")
	_go("warp_core")
	_set_slider("ctl_warp", 1.0)
	_set_slider("ctl_warp", 0.0)
	_go("msd")
	_press("ctl_alert_yellow")
	_go("damage_control")
	_panel().tile("dc_team_1").pressed.emit()
	_press("row_sif_gen_p1")
	_go("computer")
	_press("row_sif_grid")
	_press("ctl_diag_4")
	_run(2)
	assert_str(_status()).is_equal("won")
	_start("sif_idf_cascade")
	_run(700)
	assert_str(_status()).is_equal("lost")
	assert_str(str(_host.snapshot["ship"]["scenario"]["reason"])).is_not_empty()


func test_saucer_separation_win_by_the_sequence_lose_by_early_release() -> void:
	_start("saucer_separation_warp")
	_go("computer")
	_press("ctl_crew")
	_go("shields")
	_set_slider("ctl_level", 0.9)
	_set_slider("ctl_level", 1.0)
	_go("computer")
	_press("ctl_sep_start")
	_press("ctl_sep_start")
	_run(1200)
	_go("nacelles")
	_press("ctl_release_port")
	_press("ctl_release_port")
	_run(2)
	assert_str(_status()).is_equal("won")
	_start("saucer_separation_warp")
	_go("nacelles")
	_press("ctl_release_port")
	_press("ctl_release_port")
	_run(2)
	assert_str(_status()).is_equal("lost")


func test_cold_start_win_by_the_warp_core_panel_lose_by_waiting() -> void:
	_start("cold_start_aux")
	_go("warp_core")
	for c in ["ctl_start", "ctl_inject", "ctl_pressurize", "ctl_online", "ctl_mode"]:
		_press(c)
	_set_slider("ctl_warp", 1.0)
	_run(2)
	assert_str(_status()).is_equal("won")
	_start("cold_start_aux")
	_run(700)
	assert_str(_status()).is_equal("lost")


func test_bussard_refuel_win_by_deflector_then_bussard_lose_when_rejected() -> void:
	_start("bussard_refuel")
	_go("deflector")
	_press("ctl_gens_3")
	_go("nacelles")
	_press("ctl_bussard")
	_go("warp_core")
	_set_slider("ctl_warp", 4.0)
	_run(2)
	assert_str(_status()).is_equal("won")
	_start("bussard_refuel")
	_rt.reject_types = {"bussard_set": "no deflector generator running"}
	_go("nacelles")
	_press("ctl_bussard")
	assert_str((_panel().find_child("ctl_bussard", true, false) as PanelButton).sub_caption).contains("NO DEFLECTOR GENERATOR RUNNING")
	_run(700)
	assert_str(_status()).is_equal("lost")


func test_reduced_power_survival_win_by_three_controls_lose_by_staying_in_cruise() -> void:
	_start("reduced_power_survival")
	_go("engineering_log")
	_press("ctl_mode_reduced_power")
	_go("weapons")
	_press("ctl_standby_cold")
	_go("environment")
	_set_slider("ctl_limit", 0.5)
	_run(2)
	assert_str(_status()).is_equal("won")
	_start("reduced_power_survival")
	_run(700)
	assert_str(_status()).is_equal("lost")

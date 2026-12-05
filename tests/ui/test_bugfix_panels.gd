extends GdUnitTestSuite
## Bug-fix round before Phase 10 (panels): shields up/down toggle, impulse locked at warp, repair progress bars,
## fuel levels and the generator / Bussard status lines.

const F := preload("res://tests/ui/ui_fixtures.gd")
const P6 := preload("res://tests/ui/phase6_fixtures.gd")
const FakeRuntime := preload("res://tests/ui/fake_runtime.gd")
const HostScript := preload("res://ui/sim_host.gd")
const FuelPanel := preload("res://ui/panels/panel_fuel.gd")
const DcPanel := preload("res://ui/panels/panel_damage_control.gd")


func after_test() -> void:
	UiScale.clear_override()


func _mount(panel_id: String) -> Array:
	var cfg: Array = F.SIZES["desktop"]
	UiScale.set_override(cfg[1], cfg[2])
	var vp := SubViewport.new()
	vp.size = cfg[0]
	vp.disable_3d = true
	add_child(vp)
	auto_free(vp)
	var rt := FakeRuntime.new(P6.components())
	rt.ship_extra = P6.ship_extra()
	var host: Node = auto_free(HostScript.new())
	host.auto_start = false
	host.use_runtime(rt, P6.map_all(), "MW")
	var panel: PanelBase = (load("res://ui/panels/panel_%s.tscn" % panel_id) as PackedScene).instantiate()
	panel.host = host
	vp.add_child(panel)
	for i in 3:
		await get_tree().process_frame
	return [panel, rt, host, vp]


# --- shields ------------------------------------------------------------------------------------------------

func test_shield_toggle_lowers_and_raises_the_shields() -> void:
	var m := await _mount("shields")
	var b := m[0].find_child("ctl_raised", true, false) as PanelButton
	assert_object(b).is_not_null()
	assert_str(b.sub_caption).is_equal("UP")
	b.pressed.emit()
	assert_dict(m[1].commands[-1]).is_equal({"type": "shield_set_raised", "value": false})
	m[1].ship_extra["shields"]["raised"] = false
	m[2].step_once()
	assert_str(b.sub_caption).is_equal("DOWN")
	b.pressed.emit()
	assert_dict(m[1].commands[-1]).is_equal({"type": "shield_set_raised", "value": true})


func test_shield_gauge_reads_down_when_lowered() -> void:
	var m := await _mount("shields")
	m[1].ship_extra["shields"]["raised"] = false
	m[1].ship_extra["shields"]["strength"] = 0.0
	m[2].step_once()
	assert_str((m[0]._grid as BarGauge).value_text).is_equal("DOWN")


# --- impulse ------------------------------------------------------------------------------------------------

func test_impulse_slider_is_locked_and_explained_at_warp() -> void:
	var m := await _mount("impulse")   # the fixture is at warp 6
	var s := m[0].find_child("ctl_impulse", true, false) as PanelSlider
	assert_bool(s.editable).is_false()
	assert_str(m[0]._ro["drive"].value_text).contains("AT WARP")
	m[1].ship_extra["propulsion"]["warp"] = 0.0
	m[1].ship_extra["propulsion"]["warp_target"] = 0.0
	m[2].step_once()
	assert_bool(s.editable).is_true()
	assert_str(m[0]._ro["drive"].value_text).contains("SUBLIGHT")


# --- damage control -------------------------------------------------------------------------------------------

func test_repair_team_bar_shows_progress_and_countdown() -> void:
	var m := await _mount("damage_control")
	m[1].ship_extra["damage_control"]["teams"]["dc_team_1"] = {"state": "working", "target": "sif_gen_p1", "left": 51, "total": 200, "done": 0}
	m[1].ship_extra["damage_control"]["queue"][0] = {"id": "sif_gen_p1", "integrity": 50.0, "state": "ok", "repairable": true, "team": "dc_team_1", "eta": 200, "left": 51, "total": 200}
	m[2].step_once()
	var bar := m[0]._gg["team_dc_team_1"] as BarGauge
	assert_float(bar.fraction()).is_equal_approx(0.745, 0.001)
	assert_str(bar.value_text).contains("74%")
	assert_str(bar.value_text).contains("6s LEFT")   # 5.1 s rounds up: a running job never shows 0 s
	assert_str((m[0]._gg["team_dc_team_2"] as BarGauge).value_text).is_equal("IDLE")
	var row := m[0].find_child("row_sif_gen_p1", true, false) as PanelButton
	assert_str(row.sub_caption).contains("6S LEFT")
	assert_str(row.sub_caption).contains("REPAIR 74%")


func test_seconds_round_up() -> void:
	assert_int(DcPanel.secs(0)).is_equal(0)
	assert_int(DcPanel.secs(1)).is_equal(1)
	assert_int(DcPanel.secs(10)).is_equal(1)
	assert_int(DcPanel.secs(11)).is_equal(2)


# --- fuel -----------------------------------------------------------------------------------------------------

func test_fuel_panel_shows_levels_with_decimals_and_states() -> void:
	var m := await _mount("fuel")
	var f: Dictionary = m[1].ship_extra["fuel"]
	f.merge({
		"antimatter_m3": 2999.5, "antimatter_max_m3": 3000.0, "deuterium_main_m3": 62499.25, "deuterium_main_max_m3": 62500.0,
		"deuterium_aux_m3": 3616.0, "deuterium_aux_max_m3": 3616.0, "bussard_tank_m3": 12.5, "bussard_tank_max_m3": 600.0,
		"generator_state": "producing", "generator_rate_m3h": 0.08, "bussard_state": "no_speed", "bussard_on": true,
		"bussard_transfer_m3h": 0.0, "burn_m3h": 2.0,
	}, true)
	m[2].step_once()
	assert_str((m[0]._gg["am"] as BarGauge).value_text).is_equal("2999.500 M3")
	assert_str((m[0]._gg["dmain"] as BarGauge).value_text).is_equal("62499.250 M3")
	assert_float((m[0]._gg["bussard_bar"] as BarGauge).fraction()).is_equal_approx(12.5 / 600.0, 0.0001)
	assert_str(m[0]._ro["generator"].value_text).is_equal("MAKING 0.080 M3/H")
	assert_str(m[0]._ro["bussard"].value_text).is_equal("ON, NO SPEED")
	assert_str(m[0]._ro["bussard_flow"].value_text).is_equal("IDLE")
	assert_str(m[0]._ro["endurance"].value_text).contains("YEARS")


func test_bussard_waits_when_the_main_tank_is_full() -> void:
	var m := await _mount("fuel")
	m[1].ship_extra["fuel"].merge({"deuterium_main_m3": 62500.0, "deuterium_main_max_m3": 62500.0, "bussard_tank_m3": 40.0, "bussard_transfer_m3h": 0.0}, true)
	m[2].step_once()
	assert_str(m[0]._ro["bussard_flow"].value_text).is_equal("MAIN TANK FULL")


func test_endurance_uses_the_largest_sensible_unit() -> void:
	assert_str(FuelPanel.lasts(100.0, 0.0)).is_equal("NOT BURNING")
	assert_str(FuelPanel.lasts(62500.0, 2.38)).contains("YEARS")
	assert_str(FuelPanel.lasts(100.0, 1.0)).contains("DAYS")
	assert_str(FuelPanel.lasts(10.0, 1.0)).contains("HOURS")


# --- overdrive and warp stress ------------------------------------------------------------------------------------

func test_overdrive_toggle_sends_the_command_and_opens_the_slider_range() -> void:
	var m := await _mount("warp_core")
	var b := m[0].find_child("ctl_overdrive", true, false) as PanelButton
	assert_object(b).is_not_null()
	assert_str(b.sub_caption).is_equal("SAFE")
	var s := m[0].find_child("ctl_warp", true, false) as PanelSlider
	assert_float(s.max_value).is_equal_approx(9.6, 0.0001)
	b.pressed.emit()
	assert_dict(m[1].commands[-1]).is_equal({"type": "warp_overdrive_set", "value": true})
	m[1].ship_extra["propulsion"]["overdrive"] = true
	m[2].step_once()
	assert_str(b.sub_caption).is_equal("ARMED")
	assert_float(s.max_value).is_equal_approx(9.975, 0.0001)
	m[1].ship_extra["propulsion"]["overdrive"] = false
	m[2].step_once()
	assert_float(s.max_value).is_equal_approx(9.6, 0.0001)


func test_warp_stress_bar_and_cause_are_shown() -> void:
	var m := await _mount("warp_core")
	m[1].ship_extra["propulsion"].merge({"warp_stress": 0.62, "stress_cause": "both", "overdrive": true}, true)
	m[2].step_once()
	var bar := m[0]._gg["stress"] as BarGauge
	assert_float(bar.fraction()).is_equal_approx(0.62, 0.001)
	assert_str(bar.value_text).is_equal("62%")
	assert_str(m[0]._ro["stress_why"].value_text).contains("OVERDRIVE")
	m[1].ship_extra["propulsion"].merge({"warp_stress": 0.0, "stress_cause": "none"}, true)
	m[2].step_once()
	assert_str(m[0]._ro["stress_why"].value_text).is_equal("NONE")


func test_deflector_panel_shows_protection() -> void:
	var m := await _mount("deflector")
	m[1].ship_extra["deflector"]["protection"] = 0.8
	m[2].step_once()
	assert_str((m[0]._gg["protection"] as BarGauge).value_text).is_equal("80%")


func test_override_toggle_and_computer_status_lines() -> void:
	var m := await _mount("warp_core")
	var b := m[0].find_child("ctl_override", true, false) as PanelButton
	assert_object(b).is_not_null()
	assert_str(b.sub_caption).is_equal("OFF")
	b.pressed.emit()
	assert_dict(m[1].commands[-1]).is_equal({"type": "warp_override_set", "value": true})
	var pr: Dictionary = m[1].ship_extra["propulsion"]
	pr.merge({"override": true, "warp_stress": 0.9}, true)
	m[2].step_once()
	assert_str(b.sub_caption).is_equal("ON")
	assert_str(m[0]._ro["computer"].value_text).contains("OVERRIDE")
	pr.merge({"override": false, "throttled": true, "warp_sustained": 9.2}, true)
	m[2].step_once()
	assert_str(m[0]._ro["computer"].value_text).is_equal("THROTTLED TO 9.2")
	pr.merge({"throttled": false, "shutdown_left": 123}, true)
	m[2].step_once()
	assert_str(m[0]._ro["computer"].value_text).contains("13 S")   # 12.3 s rounds up
	pr.merge({"shutdown_left": 0, "warp_stress": 0.0}, true)
	m[2].step_once()
	assert_str(m[0]._ro["computer"].value_text).is_equal("NORMAL")


func test_last_failure_names_the_mode_and_a_failing_core_advises_ejection() -> void:
	var m := await _mount("warp_core")
	assert_str(m[0]._ro["failure"].value_text).is_equal("NONE")
	var pr: Dictionary = m[1].ship_extra["propulsion"]
	pr["last_failure"] = {"mode": "conduit_damage", "parts": ["ld_warp_nacelle_port"], "tick": 5, "core": true}
	m[2].step_once()
	assert_str(m[0]._ro["failure"].value_text).is_equal("PLASMA CONDUIT, CORE STRESSED")
	pr["eject_advised"] = true
	m[2].step_once()
	assert_str(m[0]._ro["computer"].value_text).contains("EJECT")

extends GdUnitTestSuite
## Phase 6 panels (ADR 0003 section 4) against the fake runtime: each panel instantiates at both test sizes, shows its
## keys, every control sends the exact command and honours a rejection, destructive controls need a second press,
## touch targets are at least 48 dp, and the panels read and write only what the note lists.

const F := preload("res://tests/ui/ui_fixtures.gd")
const P6 := preload("res://tests/ui/phase6_fixtures.gd")
const FakeRuntime := preload("res://tests/ui/fake_runtime.gd")
const HostScript := preload("res://ui/sim_host.gd")
const NEW_PANELS := ["nacelles", "deflector", "weapons", "environment", "computer", "engineering_log"]

# panel -> control key -> [command, destructive]. Values follow P6.ship_extra().
const CONTROLS := {
	"msd": {
		"mode_cruise": [{"type": "set_mode", "value": "cruise"}, false],
		"mode_yellow_alert": [{"type": "set_mode", "value": "yellow_alert"}, false],
		"mode_red_alert": [{"type": "set_mode", "value": "red_alert"}, false],
		"mode_reduced_power": [{"type": "set_mode", "value": "reduced_power"}, false],
		"mode_external_support": [{"type": "set_mode", "value": "external_support"}, false],
		"mode_separated_flight": [{"type": "set_mode", "value": "separated_flight"}, false],
	},
	"shields": {"compensation": [{"type": "shield_compensation_set", "value": false}, false]},
	"fuel": {"bussard": [{"type": "bussard_set", "value": true}, false]},
	"nacelles": {
		"release_port": [{"type": "nacelle_eject", "target": "port"}, true],
		"release_stbd": [{"type": "nacelle_eject", "target": "stbd"}, true],
		"inj_port": [{"type": "nacelle_injector_set", "target": "port", "value": false}, false],
		"inj_stbd": [{"type": "nacelle_injector_set", "target": "stbd", "value": true}, false],
		"pods": [{"type": "pods_eject"}, true],
		"generator": [{"type": "antimatter_generator_set", "value": true}, false],
		"bussard": [{"type": "bussard_set", "value": true}, false],
		"compensation": [{"type": "shield_compensation_set", "value": false}, false],
	},
	"deflector": {
		"gens_0": [{"type": "deflector_set", "gens": 0}, false],
		"gens_1": [{"type": "deflector_set", "gens": 1}, false],
		"gens_2": [{"type": "deflector_set", "gens": 2}, false],
		"gens_3": [{"type": "deflector_set", "gens": 3}, false],
		"sensor_narrow": [{"type": "sensor_mode_set", "value": "narrow"}, false],
		"sensor_wide": [{"type": "sensor_mode_set", "value": "wide"}, false],
		"rcs": [{"type": "rcs_set", "value": false}, false],
		"engage_fore": [{"type": "tractor_engage", "emitter": "fore", "range_km": 100.0, "mass_t": 1000.0}, false],
		"engage_aft": [{"type": "tractor_engage", "emitter": "aft", "range_km": 100.0, "mass_t": 1000.0}, false],
		"engage_dorsal": [{"type": "tractor_engage", "emitter": "dorsal", "range_km": 100.0, "mass_t": 1000.0}, false],
		"release_fore": [{"type": "tractor_release", "emitter": "fore"}, false],
		"release_aft": [{"type": "tractor_release", "emitter": "aft"}, false],
		"release_dorsal": [{"type": "tractor_release", "emitter": "dorsal"}, false],
	},
	"weapons": {
		"standby_cold": [{"type": "phaser_standby_set", "value": "cold"}, false],
		"standby_partial": [{"type": "phaser_standby_set", "value": "partial"}, false],
		"standby_full": [{"type": "phaser_standby_set", "value": "full"}, false],
		"load_fwd": [{"type": "torpedo_load", "launcher": "fwd", "count": 1}, false],
		"load_aft": [{"type": "torpedo_load", "launcher": "aft", "count": 1}, false],
		"load_saucer": [{"type": "torpedo_load", "launcher": "saucer", "count": 1}, false],
		"prime_fwd": [{"type": "torpedo_prime", "launcher": "fwd"}, false],
		"prime_aft": [{"type": "torpedo_prime", "launcher": "aft"}, false],
		"prime_saucer": [{"type": "torpedo_prime", "launcher": "saucer"}, false],
		"fire_fwd": [{"type": "torpedo_fire", "launcher": "fwd"}, true],
		"fire_aft": [{"type": "torpedo_fire", "launcher": "aft"}, true],
		"fire_saucer": [{"type": "torpedo_fire", "launcher": "saucer"}, true],
		"ad_start": [{"type": "autodestruct_start", "by": "captain", "seconds": 60}, true],
		"ad_confirm": [{"type": "autodestruct_confirm", "by": "captain"}, true],
		"ad_abort": [{"type": "autodestruct_abort", "by": "captain"}, false],
	},
	"environment": {
		"system_a": [{"type": "env_system_set", "value": "a"}, false],
		"system_b": [{"type": "env_system_set", "value": "b"}, false],
		"reserve": [{"type": "env_reserve_set", "value": true}, false],
		"shelter": [{"type": "shelter_order", "value": true}, false],
		"contain_saucer": [{"type": "fire_contain", "zone": "saucer"}, false],
		"contain_engineering": [{"type": "fire_contain", "zone": "engineering"}, false],
		"contain_nacelles": [{"type": "fire_contain", "zone": "nacelles"}, false],
		"isolate_saucer": [{"type": "fire_isolate", "zone": "saucer", "value": true}, false],
		"isolate_engineering": [{"type": "fire_isolate", "zone": "engineering", "value": false}, false],
		"isolate_nacelles": [{"type": "fire_isolate", "zone": "nacelles", "value": true}, false],
		"vent_saucer": [{"type": "fire_vent", "zone": "saucer", "co_order": true}, true],
		"vent_engineering": [{"type": "fire_vent", "zone": "engineering", "co_order": true}, true],
		"vent_nacelles": [{"type": "fire_vent", "zone": "nacelles", "co_order": true}, true],
	},
	"computer": {
		"core_p1": [{"type": "computer_core_set", "target": "p1", "value": false}, true],
		"core_p2": [{"type": "computer_core_set", "target": "p2", "value": true}, false],
		"core_e1": [{"type": "computer_core_set", "target": "e1", "value": true}, false],
		"diag_1": [{"type": "diag_run", "level": 1, "target": "computer_core_p1"}, true],
		"diag_2": [{"type": "diag_run", "level": 2, "target": "computer_core_p1"}, false],
		"diag_3": [{"type": "diag_run", "level": 3, "target": "computer_core_p1"}, false],
		"diag_4": [{"type": "diag_run", "level": 4, "target": "computer_core_p1"}, false],
		"diag_5": [{"type": "diag_run", "level": 5, "target": "computer_core_p1"}, false],
		"diag_cancel": [{"type": "diag_cancel"}, false],
		"crew": [{"type": "sep_crew_battle_bridge", "value": true}, false],
		"sep_start": [{"type": "sep_start"}, true],
		"sep_abort": [{"type": "sep_abort"}, false],
		"rejoin": [{"type": "sep_rejoin", "manual": false}, false],
		"rejoin_manual": [{"type": "sep_rejoin", "manual": true}, false],
		"assign": [{"type": "assign_team", "team": "dc_team_1", "target": "computer_core_p1"}, false],
	},
	"engineering_log": {
		"alert_green": [{"type": "set_alert", "value": "green"}, false],
		"alert_yellow": [{"type": "set_alert", "value": "yellow"}, false],
		"alert_red": [{"type": "set_alert", "value": "red"}, false],
		"mode_cruise": [{"type": "set_mode", "value": "cruise"}, false],
		"mode_yellow_alert": [{"type": "set_mode", "value": "yellow_alert"}, false],
		"mode_red_alert": [{"type": "set_mode", "value": "red_alert"}, false],
		"mode_reduced_power": [{"type": "set_mode", "value": "reduced_power"}, false],
		"mode_external_support": [{"type": "set_mode", "value": "external_support"}, false],
		"mode_separated_flight": [{"type": "set_mode", "value": "separated_flight"}, false],
		"dock": [{"type": "dock_set", "value": true}, false],
		"undock": [{"type": "dock_set", "value": false}, false],
	},
}

# Commands the note lets each panel send (ADR 0003 section 4), and the ship sections it may read.
const ALLOWED_CMDS := {
	"nacelles": ["nacelle_eject", "nacelle_injector_set", "pods_eject", "reactor_eject", "antimatter_generator_set", "bussard_set", "shield_compensation_set"],
	"deflector": ["deflector_set", "sensor_mode_set", "tractor_engage", "tractor_release", "rcs_set", "set_allocation"],
	"weapons": ["phaser_standby_set", "torpedo_load", "torpedo_prime", "torpedo_fire", "autodestruct_start", "autodestruct_confirm", "autodestruct_abort", "officer_available"],
	"environment": ["env_system_set", "env_reserve_set", "env_limit_set", "shelter_order", "fire_contain", "fire_isolate", "fire_vent"],
	"computer": ["computer_core_set", "diag_run", "diag_cancel", "sep_crew_battle_bridge", "sep_start", "sep_abort", "sep_rejoin", "assign_team"],
	"engineering_log": ["set_alert", "set_mode", "dock_set"],
}
const ALLOWED_SECTIONS := {
	"nacelles": ["nacelles", "fuel", "warp", "separation", "shields", "propulsion"],
	"deflector": ["deflector", "tractor", "rcs", "propulsion"],
	"weapons": ["weapons", "separation", "modes"],
	"environment": ["environment", "modes"],
	"computer": ["computer", "damage_control", "separation"],
	"engineering_log": ["scenario", "modes"],
}


func after_test() -> void:
	UiScale.clear_override()


func _host() -> Array:
	var rt := FakeRuntime.new(P6.components())
	rt.ship_extra = P6.ship_extra()
	var host: Node = auto_free(HostScript.new())
	host.auto_start = false
	host.use_runtime(rt, P6.map_all(), "MW")
	return [host, rt]


func _viewport(size_key: String) -> SubViewport:
	var cfg: Array = F.SIZES[size_key]
	UiScale.set_override(cfg[1], cfg[2])
	var vp := SubViewport.new()
	vp.size = cfg[0]
	vp.disable_3d = true
	add_child(vp)
	return auto_free(vp)


func _mount(panel_id: String, size_key: String) -> Array:
	var vp := _viewport(size_key)
	var hr := _host()
	var panel: PanelBase = (load("res://ui/panels/panel_%s.tscn" % panel_id) as PackedScene).instantiate()
	panel.host = hr[0]
	vp.add_child(panel)
	for i in 3:
		await get_tree().process_frame
	return [panel, hr[1], hr[0], vp]


func _walk(n: Node, out: Array) -> void:
	out.append(n)
	for c in n.get_children():
		_walk(c, out)


func _touch_targets(root: Node) -> Array:
	var all: Array = []
	_walk(root, all)
	return all.filter(func(n: Node) -> bool: return n is Control and (n is BaseButton or n is Range or n.is_in_group("touch_target")) and (n as Control).is_visible_in_tree())


func _ro(panel: PanelBase, key: String) -> Readout:
	return panel._ro[key]


func _bar(panel: PanelBase, key: String) -> Control:
	return panel._gg[key]


# --- instantiation and keys --------------------------------------------------------------

func test_every_new_panel_instantiates_at_both_sizes_and_covers_its_ids() -> void:
	for size_key: String in F.SIZES:
		for pid: String in NEW_PANELS:
			var m := await _mount(pid, size_key)
			var panel: PanelBase = m[0]
			var vp: SubViewport = m[3]
			assert_vector(panel.size).override_failure_message("%s @ %s" % [pid, size_key]).is_equal(Vector2(vp.size))
			var shown: Array = panel.tile_keys()
			for id: String in P6.MAP6[pid]["components"]:
				var covered := shown.has(id)
				for k: String in shown:
					if k.ends_with("_*") and id.begins_with(k.trim_suffix("*")):
						covered = true
				assert_bool(covered).override_failure_message("%s: no tile for %s" % [pid, id]).is_true()
			assert_object(panel.find_child("ctl_*", true, false)).is_not_null()


func test_nacelles_shows_coils_injectors_ejection_and_fuel_keys() -> void:
	var m := await _mount("nacelles", "desktop")
	var p: PanelBase = m[0]
	assert_int((p._gg["coils_port"] as SegBar).on).is_equal(17)
	assert_int((p._gg["coils_port"] as SegBar).total).is_equal(18)
	assert_str((p._gg["coils_port"] as SegBar).level).is_equal(UiStatus.CAUTION)
	assert_str((p._gg["coils_stbd"] as SegBar).level).is_equal(UiStatus.OK)
	assert_str(_ro(p, "inj_port").value_text).is_equal("42 HZ / 33 NS")
	assert_str((p._gg["heat_port"] as BarGauge).level).is_equal(UiStatus.ALARM)
	assert_str((p._gg["wear_stbd"] as BarGauge).level).is_equal(UiStatus.ALARM)
	assert_str(_ro(p, "shape").value_text).is_equal("ALTERED")
	assert_str(_ro(p, "retune").value_text).is_equal("RETUNING")
	assert_str(_ro(p, "eject_ready").value_text).is_equal("READY")
	assert_str(_ro(p, "auto_eject").value_text).is_equal("ARMED")
	assert_str(_ro(p, "bussard").value_text).is_equal("OFF")
	assert_str(_ro(p, "comp").value_text).is_equal("ON, OK")
	assert_str(_ro(p, "coupling").value_text).is_equal("4.5 %")
	assert_str(_ro(p, "sep").value_text).is_equal("DOCKED")
	# a changed snapshot is shown
	m[1].ship_extra["warp"]["eject_ready"] = false
	m[1].ship_extra["nacelles"]["port"]["attached"] = false
	m[2].step_once()
	assert_str(_ro(p, "eject_ready").value_text).is_equal("NOT READY")
	assert_str(_ro(p, "eject_ready").level).is_equal(UiStatus.ALARM)
	assert_str(_ro(p, "att_port").value_text).is_equal("RELEASED")


func test_deflector_shows_output_blind_zone_tractor_and_rcs() -> void:
	var m := await _mount("deflector", "desktop")
	var p: PanelBase = m[0]
	assert_int((p._gg["gens"] as SegBar).on).is_equal(2)
	assert_str((p._gg["output"] as BarGauge).value_text).is_equal("72%")
	assert_str(_ro(p, "blind").value_text).is_equal("BLIND")
	assert_str(_ro(p, "blind").level).is_equal(UiStatus.ALARM)
	assert_str((p._gg["sensor_gravimetric"] as BarGauge).value_text).is_equal("BLIND")
	assert_str((p._gg["sensor_subspace"] as BarGauge).value_text).is_equal("80%")
	assert_str(_ro(p, "steer").value_text).is_equal("-3.5 DEG")
	assert_str(_ro(p, "held").value_text).is_equal("HOLDING")
	assert_str(_ro(p, "capacity").value_text).is_equal("5000 / 4000 T")
	assert_str(_ro(p, "capacity").level).is_equal(UiStatus.ALARM)
	assert_int((p._gg["quads"] as SegBar).on).is_equal(4)
	assert_int((p._gg["saucer"] as SegBar).on).is_equal(3)
	assert_str(_ro(p, "ractive").value_text).is_equal("ACTIVE")


func test_weapons_shows_phasers_torpedoes_and_the_destruct_countdown() -> void:
	var m := await _mount("weapons", "desktop")
	var p: PanelBase = m[0]
	assert_int((p._gg["arrays"] as SegBar).on).is_equal(8)
	assert_str(_ro(p, "stock").value_text).is_equal("200 / 275")
	assert_int((p._gg["tube_fwd"] as SegBar).on).is_equal(6)
	assert_str(_ro(p, "state_fwd").value_text).is_equal("PRIMED")
	assert_str(_ro(p, "state_aft").value_text).contains("ARMED")
	assert_str(_ro(p, "state_aft").value_text).contains("RELOAD 5S")
	assert_str(_ro(p, "state_saucer").value_text).is_equal("CLOSED")
	assert_str(_ro(p, "ad").value_text).is_equal("COUNTING T-02:05 PRIMARY")
	assert_str(_ro(p, "ad").level).is_equal(UiStatus.ALARM)
	var abort_b := p.find_child("ctl_ad_abort", true, false) as PanelButton
	assert_str(abort_b.sub_caption).is_equal("LIVE")


func test_environment_shows_atmosphere_gravity_reserve_and_fire_zones() -> void:
	var m := await _mount("environment", "desktop")
	var p: PanelBase = m[0]
	assert_str(_ro(p, "kpa").value_text).is_equal("101.0 KPA")
	assert_str(_ro(p, "g_sync").value_text).is_equal("SPLIT")
	assert_str(_ro(p, "g_sync").level).is_equal(UiStatus.CAUTION)
	assert_str(_ro(p, "reserve").value_text).contains("24.0 H")
	assert_str((p._gg["fire_engineering"] as BarGauge).value_text).is_equal("FIRE 70%")
	assert_str((p._gg["fire_engineering"] as BarGauge).level).is_equal(UiStatus.ALARM)
	assert_str((p._gg["fire_saucer"] as BarGauge).value_text).is_equal("CLEAR")
	assert_str(_ro(p, "fire_state_engineering").value_text).is_equal("CONTAINED ISOLATED")
	assert_str(_ro(p, "fire_state_nacelles").value_text).is_equal("VENTED")
	assert_float(p.find_child("ctl_limit", true, false).value).is_equal_approx(0.8, 0.001)


func test_computer_shows_cores_diagnostics_queue_and_separation() -> void:
	var m := await _mount("computer", "desktop")
	var p: PanelBase = m[0]
	assert_str(_ro(p, "core_p2").value_text).is_equal("FAILED")
	assert_str(_ro(p, "core_p2").level).is_equal(UiStatus.ALARM)
	assert_str(_ro(p, "failover").value_text).is_equal("2.0 S")
	assert_str(_ro(p, "shed").value_text).is_equal("SHED")
	assert_str(_ro(p, "bridge_battle").value_text).is_equal("DOWN")
	assert_str(_ro(p, "running").value_text).is_equal("L3 SIF_GRID 12S")
	assert_str(_ro(p, "last").value_text).is_equal("L2 EPS_TRUNK_A: 1 FOUND")
	assert_str(_ro(p, "pairs").value_text).is_equal("1 / 9")
	assert_int((p._gg["latches"] as SegBar).on).is_equal(18)
	assert_str((p._gg["side_battle"] as BarGauge).level).is_equal(UiStatus.ALARM)
	assert_str((p._gg["side_saucer"] as BarGauge).level).is_equal(UiStatus.OK)
	assert_object(p.find_child("row_sif_gen_p1", true, false)).is_not_null()
	assert_object(p.find_child("row_eps_trunk_b", true, false)).is_not_null()


func test_a_queue_row_picks_the_diagnostic_target() -> void:
	var m := await _mount("computer", "desktop")
	var p: PanelBase = m[0]
	(p.find_child("row_eps_trunk_b", true, false) as PanelButton).pressed.emit()
	(p.find_child("ctl_diag_4", true, false) as PanelButton).pressed.emit()
	assert_dict(m[1].commands[-1]).is_equal({"type": "diag_run", "level": 4, "target": "eps_trunk_b"})


func test_engineering_log_shows_the_log_newest_first_objectives_and_state() -> void:
	var m := await _mount("engineering_log", "desktop")
	var p: PanelBase = m[0]
	assert_int(p._lines.get_child_count()).is_equal(3)
	assert_str((p._lines.get_child(0) as Readout).label).is_equal("T3 EVENT")
	assert_str((p._lines.get_child(1) as Readout).level).is_equal(UiStatus.CAUTION)
	assert_int(p._objectives.get_child_count()).is_equal(2)
	assert_str((p._objectives.get_child(0) as Readout).label).is_equal("DONE")
	assert_str(_ro(p, "load").value_text).is_equal("24 % REDUCED ADVISED")
	assert_str(_ro(p, "restricted").value_text).contains("HOLODECKS")
	m[1].ship_extra["destroyed_reason"] = "autodestruct"
	m[1].ship_extra["destroyed"] = true
	m[2].step_once()
	assert_str(_ro(p, "destroyed").value_text).is_equal("DESTROYED: AUTODESTRUCT")
	assert_str(_ro(p, "destroyed").level).is_equal(UiStatus.ALARM)


# --- commands -------------------------------------------------------------------------------

func _press_ctl(m: Array, key: String, destructive: bool) -> PanelButton:
	var b := (m[0] as PanelBase).find_child("ctl_" + key, true, false) as PanelButton
	assert_object(b).override_failure_message("no control " + key).is_not_null()
	b.pressed.emit()
	if destructive:
		b.pressed.emit()
	return b


func test_every_button_sends_the_exact_command() -> void:
	for pid: String in CONTROLS:
		var m := await _mount(pid, "desktop")
		for key: String in CONTROLS[pid]:
			var spec: Array = CONTROLS[pid][key]
			var before: int = m[1].commands.size()
			_press_ctl(m, key, spec[1])
			assert_int(m[1].commands.size()).override_failure_message("%s/%s sent %d commands" % [pid, key, m[1].commands.size() - before]).is_equal(before + 1)
			assert_dict(m[1].commands[-1]).override_failure_message("%s/%s" % [pid, key]).is_equal(spec[0])


func test_cold_start_steps_and_fuel_readouts_on_the_existing_panels() -> void:
	var m := await _mount("warp_core", "desktop")
	assert_int((m[0]._gg["step"] as SegBar).on).is_equal(3)
	assert_int((m[0]._gg["step"] as SegBar).total).is_equal(3)
	assert_str((m[0]._gg["step"] as SegBar).value_text).is_equal("ONLINE")
	assert_str(m[0]._core.label).is_equal("CORE ONLINE")     # the stage word is not repeated
	m[1].ship_extra["warp"]["step"] = 1
	m[1].ship_extra["warp"]["stage"] = "heated"
	m[1].comps["warp_core"]["state"] = "cold"
	m[2].step_once()
	assert_int((m[0]._gg["step"] as SegBar).on).is_equal(1)
	assert_str(m[0]._core.label).is_equal("CORE COLD HEATED")
	var f := await _mount("fuel", "desktop")
	assert_str(_ro(f[0], "bussard_level").value_text).is_equal("12.5 M3")
	assert_str(_ro(f[0], "bussard").value_text).is_equal("OFF")
	assert_str(_ro(f[0], "gen_rate").value_text).is_equal("0.040 M3/H")
	var sh := await _mount("shields", "desktop")
	assert_str((sh[0].find_child("ctl_compensation", true, false) as PanelButton).sub_caption).is_equal("ON")
	sh[1].ship_extra["shields"]["compensation_ok"] = false
	sh[2].step_once()
	assert_str((sh[0].find_child("ctl_compensation", true, false) as PanelButton).sub_caption).is_equal("ON, FAILED")


func test_shelter_order_cancels_instead_of_restarting_an_evacuation() -> void:
	var m := await _mount("environment", "desktop")
	var b := (m[0] as PanelBase).find_child("ctl_shelter", true, false) as PanelButton
	b.pressed.emit()
	assert_dict(m[1].commands[-1]).is_equal({"type": "shelter_order", "value": true})
	m[1].ship_extra["environment"]["evacuating"] = true
	m[2].step_once()
	assert_str(b.caption).is_equal("CANCEL SHELTER")
	assert_str(b.sub_caption).is_equal("EVACUATING")
	var n: int = m[1].commands.size()
	b.pressed.emit()
	assert_int(m[1].commands.size()).is_equal(n + 1)
	assert_dict(m[1].commands[-1]).is_equal({"type": "shelter_order", "value": false})
	m[1].ship_extra["environment"]["evacuating"] = false
	m[1].ship_extra["environment"]["evacuated"] = true
	m[2].step_once()
	b.pressed.emit()
	assert_dict(m[1].commands[-1]).is_equal({"type": "shelter_order", "value": false})


func test_injectors_button_uses_the_closed_flag_both_ways() -> void:
	var m := await _mount("nacelles", "desktop")
	var p: PanelBase = m[0]
	var b := p.find_child("ctl_inj_port", true, false) as PanelButton
	assert_str(b.sub_caption).is_equal("OPEN")
	b.pressed.emit()
	assert_dict(m[1].commands[-1]).is_equal({"type": "nacelle_injector_set", "target": "port", "value": false})
	m[1].ship_extra["nacelles"]["port"]["injectors_closed"] = true
	m[1].ship_extra["nacelles"]["port"]["inj_hz"] = 40.0     # the flag decides, not the frequency
	m[2].step_once()
	assert_str(b.sub_caption).is_equal("CLOSED")
	b.pressed.emit()
	assert_dict(m[1].commands[-1]).is_equal({"type": "nacelle_injector_set", "target": "port", "value": true})


func test_assign_team_never_takes_a_busy_team_and_says_so() -> void:
	var m := await _mount("computer", "desktop")
	m[1].ship_extra["damage_control"]["teams"]["dc_team_1"]["state"] = "busy"
	m[2].step_once()
	var b := (m[0] as PanelBase).find_child("ctl_assign", true, false) as PanelButton
	var n: int = m[1].commands.size()
	b.pressed.emit()
	assert_int(m[1].commands.size()).is_equal(n)
	assert_str(b.sub_caption).contains("NO TEAM FREE")


func test_destructive_buttons_need_a_second_press_and_disarm_after_three_seconds() -> void:
	for pid: String in CONTROLS:
		var m := await _mount(pid, "desktop")
		for key: String in CONTROLS[pid]:
			var spec: Array = CONTROLS[pid][key]
			if not spec[1]:
				continue
			var b := (m[0] as PanelBase).find_child("ctl_" + key, true, false) as PanelButton
			var before: int = m[1].commands.size()
			b.pressed.emit()
			assert_int(m[1].commands.size()).override_failure_message(pid + "/" + key + " sent on the first press").is_equal(before)
			assert_str(b.caption).override_failure_message(pid + "/" + key).starts_with("CONFIRM")
			assert_str(b.level).is_equal(UiStatus.ALARM)
			for i in PanelBase.CONFIRM_TICKS + 2:
				m[2].step_once()
			assert_bool((m[0] as PanelBase).is_armed(key)).is_false()
			assert_bool(b.caption.begins_with("CONFIRM")).override_failure_message(pid + "/" + key + " stayed armed").is_false()
			b.pressed.emit()
			assert_int(m[1].commands.size()).is_equal(before)
			b.pressed.emit()
			assert_int(m[1].commands.size()).is_equal(before + 1)


func test_every_button_shows_a_rejection_and_the_next_tick_event() -> void:
	for pid: String in CONTROLS:
		var m := await _mount(pid, "desktop")
		for key: String in CONTROLS[pid]:
			var spec: Array = CONTROLS[pid][key]
			var type := str(spec[0]["type"])
			m[1].reject_types = {type: "not now"}
			var b := _press_ctl(m, key, spec[1])
			assert_str(b.sub_caption).override_failure_message(pid + "/" + key).contains("NO: NOT NOW")
			m[1].reject_types = {}
			m[1].queue_reject = {type: "later no"}
			_press_ctl(m, key, spec[1])
			m[2].step_once()
			m[2].step_once()
			assert_str(b.sub_caption).override_failure_message(pid + "/" + key + " event").contains("NO: LATER NO")
			m[1].queue_reject = {}
			_press_ctl(m, key, spec[1])
			assert_str(b.sub_caption).override_failure_message(pid + "/" + key + " cleared").not_contains("NO:")


func test_weapons_authority_choice_and_destruct_values_reach_the_command() -> void:
	var m := await _mount("weapons", "desktop")
	var p: PanelBase = m[0]
	# the captain is away: the first officer may start (D-DEST-001)
	m[1].ship_extra["weapons"]["autodestruct"] = {"state": "idle", "kind": "primary", "left_s": 0.0, "auth": {"started_by": "", "confirmed_by": "", "unavailable": ["captain"]}}
	m[2].step_once()
	await get_tree().process_frame
	assert_bool((p.find_child("ctl_by_captain", true, false) as Control).visible).is_false()
	assert_bool((p.find_child("ctl_by_ops", true, false) as Control).visible).is_false()
	(p.find_child("ctl_by_xo", true, false) as PanelButton).pressed.emit()
	(p.find_child("val_seconds", true, false) as PanelSlider).value = 300.0
	_press_ctl(m, "ad_start", true)
	assert_dict(m[1].commands[-1]).is_equal({"type": "autodestruct_start", "by": "xo", "seconds": 300})
	# started by the first officer: the operations manager confirms (D-DEST-002)
	m[1].ship_extra["weapons"]["autodestruct"] = {"state": "started", "kind": "primary", "left_s": 300.0, "auth": {"started_by": "xo", "confirmed_by": "", "unavailable": ["captain"]}}
	m[2].step_once()
	await get_tree().process_frame
	assert_array(p.allowed_authorities()).is_equal(["xo", "ops"])   # the starter may still abort
	_press_ctl(m, "ad_confirm", true)
	assert_dict(m[1].commands[-1]).is_equal({"type": "autodestruct_confirm", "by": "ops"})
	(p.find_child("val_count", true, false) as PanelSlider).value = 7.0
	_press_ctl(m, "load_aft", false)
	assert_dict(m[1].commands[-1]).is_equal({"type": "torpedo_load", "launcher": "aft", "count": 7})


func test_tractor_values_reach_the_command() -> void:
	var m := await _mount("deflector", "desktop")
	var p: PanelBase = m[0]
	(p.find_child("val_range", true, false) as PanelSlider).value = 2500.0
	(p.find_child("val_mass", true, false) as PanelSlider).value = 40000.0
	_press_ctl(m, "engage_aft", false)
	assert_dict(m[1].commands[-1]).is_equal({"type": "tractor_engage", "emitter": "aft", "range_km": 2500.0, "mass_t": 40000.0})


func test_supply_limit_slider_sends_env_limit_set() -> void:
	var m := await _mount("environment", "desktop")
	var s := (m[0] as PanelBase).find_child("ctl_limit", true, false) as PanelSlider
	assert_float(s.min_value).is_equal(0.5)
	assert_float(s.max_value).is_equal(1.0)
	s.value = 0.5
	m[0].flush_controls()
	assert_dict(m[1].commands[-1]).is_equal({"type": "env_limit_set", "value": 0.5})
	m[1].reject_types = {"env_limit_set": "no"}
	s.value = 0.7
	m[0].flush_controls()
	assert_str(s.label).contains("NO: NO")


func test_toggles_follow_the_snapshot() -> void:
	var m := await _mount("nacelles", "desktop")
	m[1].ship_extra["fuel"]["bussard_on"] = true
	m[1].ship_extra["shields"]["compensation"] = false
	m[2].step_once()
	_press_ctl(m, "bussard", false)
	assert_dict(m[1].commands[-1]).is_equal({"type": "bussard_set", "value": false})
	_press_ctl(m, "compensation", false)
	assert_dict(m[1].commands[-1]).is_equal({"type": "shield_compensation_set", "value": true})
	assert_str((m[0].find_child("ctl_bussard", true, false) as PanelButton).sub_caption).is_equal("ON")


# --- sizes and shapes -------------------------------------------------------------------------------

func _undersized(root: Node) -> Array:
	var min_px := UiScale.dp(48.0) - 0.5
	return _touch_targets(root).filter(func(n: Control) -> bool: return n.size.x < min_px or n.size.y < min_px)


func test_touch_targets_of_the_new_panels_are_at_least_48_dp_at_both_sizes() -> void:
	for size_key: String in F.SIZES:
		for pid: String in NEW_PANELS:
			var m := await _mount(pid, size_key)
			var panel: PanelBase = m[0]
			var seen := {}
			var picks: Array = [""]
			for id: String in panel.wide_ids:
				var c := panel.comp(id)
				var sig := "%s|%s" % [c.get("kind", ""), c.has("countdown")]
				if not seen.has(sig):
					seen[sig] = true
					picks.append(id)
			var count := 0
			for pick: String in picks:
				if pick != "":
					panel.select(pick)
				await get_tree().process_frame
				await get_tree().process_frame
				count += _touch_targets(panel).size()
				var small := _undersized(panel)
				assert_array(small.map(func(n: Control) -> String: return "%s %s" % [n.get_path(), n.size])).override_failure_message("%s @ %s select %s" % [pid, size_key, pick]).is_empty()
			assert_bool(count > 0).is_true()


func test_no_button_caption_is_cut_on_the_new_panels() -> void:
	for size_key: String in F.SIZES:
		for pid: String in NEW_PANELS:
			var m := await _mount(pid, size_key)
			var all: Array = []
			_walk(m[0], all)
			for n: Node in all:
				if n is PanelButton and n.is_visible_in_tree():
					assert_bool(n.is_truncated()).override_failure_message("%s @ %s: '%s' '%s'" % [pid, size_key, n.caption, n.sub_caption]).is_false()


func test_alert_states_differ_by_shape_not_by_colour_alone() -> void:
	# Readouts, gauges and buttons draw a marker whose shape encodes the level (TngTokens.draw_marker); the segmented
	# bar adds filled versus outlined blocks and always carries its number as text.
	var m := await _mount("deflector", "desktop")
	var p: PanelBase = m[0]
	assert_str(_ro(p, "blind").level).is_equal(UiStatus.ALARM)
	assert_str(_ro(p, "blind").value_text).is_not_equal(_ro(p, "mw").value_text)
	var seg := p._gg["gens"] as SegBar
	assert_str(seg.value_text).is_equal("2/3")
	var armed := (await _mount("nacelles", "desktop"))
	var b := armed[0].find_child("ctl_pods", true, false) as PanelButton
	b.pressed.emit()
	assert_str(b.caption).starts_with("CONFIRM")
	assert_str(b.level).is_equal(UiStatus.ALARM)


func test_seg_bar_clamps_and_reports() -> void:
	var s := TngSegBar.new()
	auto_free(s)
	s.set_segments(30, 18, UiStatus.OK)
	assert_int(s.on).is_equal(18)
	s.set_segments(-2, 0, UiStatus.OFF)
	assert_int(s.on).is_equal(0)
	assert_int(s.total).is_equal(1)


# --- menu and tabs -------------------------------------------------------------------------------------

func test_station_menu_and_quick_tabs_list_the_new_panels() -> void:
	var vp := _viewport("phone")
	var hr := _host()
	var main: Control = (load("res://ui/main.tscn") as PackedScene).instantiate()
	main.host = hr[0]
	vp.add_child(main)
	for i in 3:
		await get_tree().process_frame
	assert_array(hr[0].panel_ids().slice(8)).is_equal(NEW_PANELS)
	for pid: String in NEW_PANELS:
		assert_object(main.find_child("station_" + pid, true, false)).is_not_null()
		assert_object(main.find_child("tab_" + pid, true, false)).is_not_null()
		(main.find_child("tab_" + pid, true, false) as PanelButton).pressed.emit()
		await get_tree().process_frame
		assert_str(main.current()).is_equal(pid)
		(main.find_child("tab_menu", true, false) as PanelButton).pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
	(main.find_child("station_weapons", true, false) as PanelButton).pressed.emit()
	await get_tree().process_frame
	assert_str(main.current()).is_equal("weapons")


# --- static rules ------------------------------------------------------------------------------------------

func test_new_panels_write_and_read_only_what_the_note_lists() -> void:
	var cmd_re := RegEx.new()
	cmd_re.compile("\"type\": \"([a-z_]+)\"")
	var sec_re := RegEx.new()
	sec_re.compile("ship\\(\"([a-z_]+)\"\\)")
	for pid: String in NEW_PANELS:
		var src := FileAccess.get_file_as_string("res://ui/panels/panel_%s.gd" % pid)
		for mt in cmd_re.search_all(src):
			assert_array(ALLOWED_CMDS[pid]).override_failure_message("panel_%s sends %s" % [pid, mt.get_string(1)]).contains([mt.get_string(1)])
		for mt in sec_re.search_all(src):
			assert_array(ALLOWED_SECTIONS[pid]).override_failure_message("panel_%s reads ship section %s" % [pid, mt.get_string(1)]).contains([mt.get_string(1)])
		assert_bool(src.contains("host.send") or src.contains("_runtime")).override_failure_message("panel_%s bypasses send_ctl" % pid).is_false()

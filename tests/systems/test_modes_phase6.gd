extends GdUnitTestSuite
## Phase 6 rules D1 to D5, cold start (D-WARP-032), external support, separated flight, reduced power (D-MODE-001..027).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func after_test() -> void:
	_rt.dispose()


func _ship() -> Dictionary:
	return _rt.snapshot()["ship"]


func _events_during(ticks: int) -> Array:
	var all: Array = []
	for i in ticks:
		_rt.step()
		all.append_array(_rt.ship_events)
	return all


func test_cold_start_runs_in_three_steps() -> void:
	_rt = H.make(7, func(raw: Dictionary) -> void: H.set_state(raw, "warp_core", "cold"))
	H.run(_rt, 5)
	assert_int(_ship()["warp"]["step"]).is_equal(0)
	assert_bool(H.accepted(_rt, {"type": "reactor_start", "target": "warp_core"})).is_true()
	H.run(_rt, 3)
	assert_int(_ship()["warp"]["step"]).is_equal(1)  # 2.5 million K via EPS (D-WARP-011)
	H.run_until(_rt, func() -> bool: return _rt.warp.stage == "heated", 400)
	assert_bool(H.accepted(_rt, {"type": "core_inject"})).is_true()
	H.run(_rt, 3)
	assert_int(_ship()["warp"]["step"]).is_equal(2)  # first small antimatter amount at 25:1 (D-WARP-012)
	H.run_until(_rt, func() -> bool: return _rt.warp.stage == "idle", 400)
	assert_bool(H.accepted(_rt, {"type": "core_pressurize"})).is_true()
	H.run(_rt, 3)
	assert_int(_ship()["warp"]["step"]).is_equal(3)  # 72,000 kPa (D-WARP-013)
	H.run_until(_rt, func() -> bool: return H.comp(_rt, "warp_core")["state"] == "standby", 600)
	assert_bool(H.accepted(_rt, {"type": "reactor_online", "target": "warp_core"})).is_true()
	H.run(_rt, 20)
	assert_str(H.comp(_rt, "warp_core")["state"]).is_equal("online")
	assert_int(_ship()["warp"]["step"]).is_equal(3)  # the three steps are done once the core is up


func test_cold_start_stalls_without_auxiliary_power() -> void:
	_rt = H.make(7, func(raw: Dictionary) -> void: H.set_state(raw, "warp_core", "cold"))
	H.run(_rt, 5)
	_rt.send({"type": "reactor_start", "target": "warp_core"})
	_rt.send({"type": "cut_conduit", "target": "ld_warp_core_aux"})
	H.run(_rt, 40)
	assert_str(_ship()["warp"]["stage"]).is_equal("heating")
	assert_float(_ship()["warp"]["chamber_k"]).is_less(100000.0)  # stalled far below 2.5 million K (D-WARP-011)


func test_d1_core_is_ejected_automatically_when_the_forcefield_fails_and_ejection_is_powered() -> void:
	_rt = H.make(8)
	_rt.start_scenario("core_breach")
	var ev := _events_during(1600)
	var kinds := ev.map(func(e: Dictionary) -> String: return e["type"])
	assert_array(kinds).contains(["core_auto_eject"])
	assert_str(H.comp(_rt, "warp_core")["state"]).is_equal("ejected")
	assert_bool(_ship()["warp"]["auto_eject"]).is_true()
	assert_bool(_ship()["destroyed"]).is_false()


func test_d1_nothing_fires_when_the_ejection_system_is_unpowered() -> void:
	_rt = H.make(8)
	_rt.start_scenario("core_breach")
	_rt.send({"type": "cut_conduit", "target": "ld_warp_core_aux"})
	H.run(_rt, 1600)
	assert_bool(_ship()["warp"]["auto_eject"]).is_false()
	assert_bool(_ship()["destroyed"]).is_true()


func test_d1_a_holding_forcefield_prevents_the_automatic_ejection() -> void:
	_rt = H.make(8)
	_rt.start_scenario("core_breach")
	H.run(_rt, 5)
	_rt.send({"type": "containment_field", "value": true})
	H.run(_rt, 1600)
	assert_bool(_ship()["warp"]["auto_eject"]).is_false()
	assert_str(_ship()["warp"]["breach"]).is_equal("contained")


func test_d4_impulse_goes_to_hot_standby_when_the_core_carries_warp_and_takes_over_on_ejection() -> void:
	_rt = H.make(9)
	H.run(_rt, 5)
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_output", "target": "warp_core", "value": 5000})
	_rt.send({"type": "set_warp", "value": 4.0})
	H.run(_rt, 300)
	assert_str(_ship()["propulsion"]["impulse_main_state"]).is_equal("hot_standby")  # D-MODE-016
	assert_float(H.comp(_rt, "impulse_main")["power"]).is_less(1.0)
	assert_bool(H.accepted(_rt, {"type": "reactor_eject", "target": "warp_core"})).is_true()
	var ev := _events_during(30)
	var kinds := ev.map(func(e: Dictionary) -> String: return e["type"])
	assert_array(kinds).contains(["impulse_takeover"])  # D-SAFE-002
	assert_str(_ship()["propulsion"]["impulse_main_state"]).is_equal("active")
	assert_float(H.comp(_rt, "impulse_main")["power"]).is_greater(500.0)
	assert_str(H.comp(_rt, "life_support")["state"]).is_equal("ok")


func test_d4_impulse_stays_active_when_the_core_cannot_carry_the_load() -> void:
	_rt = H.make(9)
	H.run(_rt, 5)
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_warp", "value": 6.0})
	H.run(_rt, 250)
	assert_str(_ship()["propulsion"]["impulse_main_state"]).is_equal("active")
	assert_float(_ship()["propulsion"]["warp"]).is_equal_approx(6.0, 0.001)


func test_d5_backup_generators_draw_20_percent_at_hot_standby_in_alerts_only() -> void:
	_rt = H.make(10)
	H.run(_rt, 20)
	assert_float(_ship()["sif_idf"]["sif_standby_mw"]).is_equal(0.0)
	_rt.send({"type": "set_alert", "value": "yellow"})
	H.run(_rt, 20)
	assert_float(_ship()["sif_idf"]["sif_standby_mw"]).is_equal_approx((3.0 + 4.0) * 240.0 * 0.2, 0.01)  # 3 main generators (D-SIF-028) + 4 backup units (D-SIF-027)
	assert_float(_ship()["sif_idf"]["idf_standby_mw"]).is_equal_approx((2.0 + 6.0) * 6.0 * 0.2, 0.01)  # 2 main generators (D-IDF-023) + 6 backup units (D-IDF-022)
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 20)
	assert_float(_ship()["sif_idf"]["sif_standby_mw"]).is_greater(100.0)
	_rt.send({"type": "set_alert", "value": "green"})
	H.run(_rt, 20)
	assert_float(_ship()["sif_idf"]["sif_standby_mw"]).is_equal(0.0)


func test_d3_compensation_removes_the_coupling_loss_unless_off_or_failing() -> void:
	_rt = H.make(11)
	H.run(_rt, 5)
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_output", "target": "warp_core", "value": 5000})
	_rt.send({"type": "set_warp", "value": 3.0})
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 120)
	assert_bool(_ship()["shields"]["compensation_ok"]).is_true()
	assert_float(_ship()["propulsion"]["coupling_loss_pct"]).is_equal(0.0)  # no extra nacelle load at Red Alert
	assert_bool(H.accepted(_rt, {"type": "shield_compensation_set", "value": false})).is_true()
	H.run(_rt, 5)
	assert_float(_ship()["propulsion"]["coupling_loss_pct"]).is_greater(10.0)  # up to 32% (D-SHLD-020)
	assert_float(_ship()["propulsion"]["coupling_loss_pct"]).is_less_equal(32.0)
	_rt.send({"type": "shield_compensation_set", "value": true})
	H.run(_rt, 5)
	assert_float(_ship()["propulsion"]["coupling_loss_pct"]).is_equal(0.0)
	_rt.send({"type": "computer_core_set", "target": "p1", "value": false})
	for i in 20:
		_rt.step()
		assert_bool(_ship()["shields"]["compensation_ok"]).is_true()  # D-COMP-006: p2 takes over with no interruption
		assert_float(_ship()["propulsion"]["coupling_loss_pct"]).is_equal(0.0)
	assert_float(_ship()["propulsion"]["warp"]).is_greater(2.9)
	_rt.send({"type": "computer_core_set", "target": "p2", "value": false})
	H.run(_rt, 3)
	assert_bool(_ship()["shields"]["compensation_ok"]).is_false()  # the engineering core takes over after a delay (D-COMP-014)
	H.run(_rt, 60)
	assert_bool(_ship()["shields"]["compensation_ok"]).is_true()
	_rt.send({"type": "computer_core_set", "target": "e1", "value": false})
	H.run(_rt, 10)
	assert_bool(_ship()["shields"]["compensation_ok"]).is_false()  # no core left


func test_external_support_needs_a_hard_dock_at_rest() -> void:
	_rt = H.make(12)
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "set_mode", "value": "external_support"})).is_false()
	_rt.send({"type": "set_impulse", "value": 0.5})
	H.run(_rt, 80)
	assert_bool(H.accepted(_rt, {"type": "dock_set", "value": true})).is_false()  # moving
	_rt.send({"type": "set_impulse", "value": 0.0})
	H.run(_rt, 120)
	assert_bool(H.accepted(_rt, {"type": "dock_set", "value": true})).is_true()
	assert_bool(H.accepted(_rt, {"type": "set_mode", "value": "external_support"})).is_true()
	H.run(_rt, 20)
	assert_str(_ship()["mode"]).is_equal("external_support")
	assert_str(_ship()["alert"]).is_equal("green")
	assert_bool(H.accepted(_rt, {"type": "reactor_shutdown", "target": "warp_core"})).is_true()  # D-MODE-023
	assert_bool(H.accepted(_rt, {"type": "dock_set", "value": false})).is_true()
	assert_str(_rt.snapshot()["ship"]["mode"]).is_equal("cruise")


func test_separated_flight_cannot_be_set_while_joined() -> void:
	_rt = H.make(12)
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "set_mode", "value": "separated_flight"})).is_false()


func test_reduced_power_lists_restrictions_caps_the_environment_and_refuses_fractional_warp() -> void:
	_rt = H.make(13)
	H.run(_rt, 20)
	assert_float(_ship()["modes"]["load_pct_cruise"]).is_between(85.0, 115.0)
	assert_array(_ship()["modes"]["restricted"]).is_empty()
	_rt.send({"type": "set_mode", "value": "reduced_power"})
	H.run(_rt, 30)
	assert_array(_ship()["modes"]["restricted"]).contains(["phasers", "torpedo_launchers"])  # D-MODE-027
	assert_float(_ship()["modes"]["env_limit"]).is_equal(0.5)  # D-MODE-025
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": 2.5})).is_false()  # D-MODE-026
	assert_bool(H.accepted(_rt, {"type": "phaser_standby_set", "value": "full"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "env_limit_set", "value": 0.8})).is_false()
	H.run(_rt, 100)
	assert_float(_ship()["modes"]["load_pct_cruise"]).is_less(60.0)


func test_separated_flight_holds_the_core_at_90_percent() -> void:
	_rt = H.make(14)
	H.run(_rt, 5)
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send({"type": "sep_start"})
	H.run_until(_rt, func() -> bool: return _rt.separation.state == "separated", 300)
	H.run(_rt, 10)
	assert_str(_ship()["mode"]).is_equal("separated_flight")
	assert_float(_rt.setpoints["warp_core"]).is_greater_equal(0.9 * 5000.0 - 0.01)  # D-MODE-009


func test_alert_brings_a_core_with_a_finished_start_up_online_at_20_and_75_percent() -> void:
	_rt = H.make(15, func(raw: Dictionary) -> void: H.set_state(raw, "warp_core", "standby"))
	H.run(_rt, 5)
	assert_str(H.comp(_rt, "warp_core")["state"]).is_equal("standby")
	_rt.send({"type": "set_alert", "value": "yellow"})
	H.run(_rt, 40)
	assert_str(H.comp(_rt, "warp_core")["state"]).is_equal("online")  # D-MODE-001, D-WARP-033
	assert_float(_rt.setpoints["warp_core"]).is_greater_equal(0.2 * 5000.0 - 0.01)
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 20)
	assert_float(_rt.setpoints["warp_core"]).is_greater_equal(0.75 * 5000.0 - 0.01)  # D-MODE-005


# Phase 7 (D-WARP-033): the alert now starts a cold core by itself; the old test expected it to stay cold
func test_alert_starts_a_cold_core_through_the_three_steps() -> void:
	_rt = H.make(15, func(raw: Dictionary) -> void: H.set_state(raw, "warp_core", "cold"))
	H.run(_rt, 5)
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 20)
	var evs: Array = _rt.snapshot()["ship"]["log"].filter(func(e: Dictionary) -> bool: return e["kind"] == "core_start_auto")
	assert_int(evs.size()).is_equal(1)
	var n := H.run_until(_rt, func() -> bool: return H.comp(_rt, "warp_core")["state"] == "online", 6000)
	assert_str(H.comp(_rt, "warp_core")["state"]).override_failure_message("core did not come online").is_equal("online")
	assert_int(_rt.snapshot()["ship"]["warp"]["step"]).is_equal(3)
	assert_float(_rt.setpoints["warp_core"]).is_greater_equal(0.75 * 5000.0 - 0.01)  # D-MODE-005, D-WARP-033
	assert_int(n).is_less(6000)


func test_green_alert_leaves_a_cold_core_cold() -> void:
	_rt = H.make(15, func(raw: Dictionary) -> void: H.set_state(raw, "warp_core", "cold"))
	H.run(_rt, 200)
	assert_str(H.comp(_rt, "warp_core")["state"]).is_equal("cold")


func test_external_support_stays_while_docked_whatever_the_alert() -> void:
	_rt = H.make(16)
	H.run(_rt, 5)
	_rt.send({"type": "dock_set", "value": true})
	_rt.send({"type": "set_mode", "value": "external_support"})
	H.run(_rt, 5)
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 10)
	assert_str(_ship()["mode"]).is_equal("external_support")
	_rt.send({"type": "dock_set", "value": false})
	assert_str(_ship()["mode"]).is_equal("cruise")

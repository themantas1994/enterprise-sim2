extends GdUnitTestSuite
## Environment (D-ENVS-001..012), fire suppression (D-FIRE-001..005) and the engineering log.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(61)
	H.run(_rt, 5)


func after_test() -> void:
	_rt.dispose()


func _e() -> Dictionary:
	return _rt.snapshot()["ship"]["environment"]


func test_nominal_class_m_atmosphere_and_gravity() -> void:
	assert_str(_e()["class"]).is_equal("M")
	assert_float(_e()["kpa"]).is_equal_approx(101.0, 0.5)  # D-ENVS-005
	assert_float(_e()["temp_c"]).is_equal(26.0)
	assert_float(_e()["quality"]).is_equal(1.0)
	assert_float(_e()["support_pct"]).is_equal_approx(100.0, 0.5)
	assert_str(_e()["active_system"]).is_equal("a")
	assert_float(_e()["cycle_h_left"]).is_between(95.9, 96.0)  # D-ENVS-003
	assert_float(_e()["gravity_g"]["saucer"]).is_equal_approx(1.0, 0.001)
	assert_float(_e()["gravity_g"]["battle"]).is_equal_approx(1.0, 0.001)
	assert_bool(_e()["gravity_sync"]).is_true()


func test_system_switch_and_failure() -> void:
	assert_bool(H.accepted(_rt, {"type": "env_system_set", "value": "b"})).is_true()
	H.run(_rt, 3)
	assert_str(_e()["active_system"]).is_equal("b")
	assert_bool(H.accepted(_rt, {"type": "env_system_set", "value": "c"})).is_false()
	_rt.send_debug({"type": "damage", "target": "env_primary_a", "amount": 100})
	H.run(_rt, 3)
	assert_bool(H.accepted(_rt, {"type": "env_system_set", "value": "a"})).is_false()  # failed (D-ENVS-001)
	_rt.send_debug({"type": "damage", "target": "env_primary_b", "amount": 100})
	H.run(_rt, 3)
	assert_float(_e()["support_pct"]).is_equal(0.0)


func test_the_active_system_failing_switches_to_the_other() -> void:
	_rt.send_debug({"type": "damage", "target": "env_primary_a", "amount": 100})
	H.run(_rt, 3)
	assert_str(_e()["active_system"]).is_equal("b")


func test_reserve_carries_half_for_24_hours() -> void:
	_rt.send({"type": "cut_conduit", "target": "ld_life_support"})
	H.run(_rt, 400)
	var q0: float = _e()["quality"]
	assert_float(q0).is_less(1.0)  # no supply: the atmosphere degrades
	assert_bool(H.accepted(_rt, {"type": "env_reserve_set", "value": true})).is_true()
	H.run(_rt, 200)
	assert_float(_e()["support_pct"]).is_equal_approx(50.0, 0.5)  # D-ENVS-004
	assert_float(_e()["reserve_h_left"]).is_less(24.0)
	assert_float(_e()["reserve_h_left"]).is_greater(23.9)
	H.run(_rt, 400)
	assert_float(_e()["quality"]).is_greater(q0)  # recovering on the reserve


func test_supply_limit_to_50_percent_keeps_the_atmosphere() -> void:
	assert_bool(H.accepted(_rt, {"type": "env_limit_set", "value": 0.3})).is_false()
	assert_bool(H.accepted(_rt, {"type": "env_limit_set", "value": 0.5})).is_true()
	H.run(_rt, 60)
	assert_float(_e()["support_pct"]).is_equal_approx(50.0, 0.5)
	assert_float(_e()["quality"]).is_equal(1.0)  # D-MODE-025
	assert_float(H.comp(_rt, "life_support")["power"]).is_less(25.0)


func test_gravity_holds_08_g_for_240_minutes_after_the_eps_fails() -> void:
	_rt.send({"type": "cut_conduit", "target": "ld_life_support"})
	H.run(_rt, 20)
	assert_bool(_e()["gravity_sync"]).is_false()
	assert_float(_e()["gravity_g"]["saucer"]).is_equal_approx(0.8, 0.001)  # D-ENVS-008
	assert_float(_e()["gravity_h_left"]).is_less(4.0)
	assert_float(_e()["gravity_h_left"]).is_greater(3.9)
	_rt.environment.gravity_left = 1
	H.run(_rt, 5)
	assert_float(_e()["gravity_g"]["saucer"]).is_equal(0.0)


func test_shelters_take_time_and_then_hold_36_hours() -> void:
	assert_bool(_e()["evacuated"]).is_false()
	assert_bool(_e()["evacuating"]).is_false()
	assert_bool(H.accepted(_rt, {"type": "shelter_order", "value": true})).is_true()
	H.run(_rt, 200)
	assert_bool(_e()["evacuated"]).is_false()
	assert_bool(_e()["evacuating"]).is_true()
	H.run(_rt, 150)
	assert_bool(_e()["evacuated"]).is_true()
	assert_bool(_e()["evacuating"]).is_false()
	_rt.send({"type": "shelter_order", "value": false})
	H.run(_rt, 3)
	assert_bool(_e()["evacuating"]).is_false()
	H.run(_rt, 20)
	assert_float(_e()["shelter_h_left"]).is_less(36.0)  # D-ENVS-006
	assert_float(_e()["shelter_h_left"]).is_greater(35.9)


func test_a_fire_grows_until_it_is_contained() -> void:
	assert_bool(H.accepted(_rt, {"type": "fire_contain", "zone": "saucer"})).is_false()  # no fire
	assert_bool(_rt.send({"type": "fire_ignite", "zone": "saucer", "level": 0.3})["accepted"]).is_false()  # not a player command
	_rt.send_debug({"type": "fire_ignite", "zone": "saucer", "level": 0.3})
	H.run(_rt, 50)
	assert_float(_e()["fire"]["saucer"]["level"]).is_greater(0.3)
	assert_float(_e()["quality"]).is_less(1.0)  # it burns air
	assert_bool(H.accepted(_rt, {"type": "fire_contain", "zone": "saucer"})).is_true()  # D-FIRE-001
	H.run(_rt, 100)
	assert_float(_e()["fire"]["saucer"]["level"]).is_equal(0.0)
	assert_bool(_e()["fire"]["saucer"]["contained"]).is_false()  # out: the field drops


func test_isolation_slows_a_fire_and_red_alert_closes_the_doors() -> void:
	_rt.send_debug({"type": "fire_ignite", "zone": "engineering", "level": 0.4})
	_rt.send_debug({"type": "fire_ignite", "zone": "nacelles", "level": 0.4})
	assert_bool(H.accepted(_rt, {"type": "fire_isolate", "zone": "engineering", "value": true})).is_true()  # D-FIRE-002
	H.run(_rt, 50)
	assert_float(_e()["fire"]["engineering"]["level"]).is_less(_e()["fire"]["nacelles"]["level"])
	assert_bool(_e()["fire"]["nacelles"]["isolated"]).is_false()
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 5)
	assert_bool(_e()["fire"]["nacelles"]["isolated"]).is_true()  # D-MODE-021
	assert_bool(H.accepted(_rt, {"type": "fire_isolate", "zone": "hangar", "value": true})).is_false()


func test_venting_needs_an_evacuation_or_the_captains_order() -> void:
	_rt.send_debug({"type": "fire_ignite", "zone": "nacelles", "level": 0.9})
	assert_bool(H.accepted(_rt, {"type": "fire_vent", "zone": "nacelles"})).is_false()  # D-FIRE-003
	assert_bool(H.accepted(_rt, {"type": "fire_vent", "zone": "nacelles", "co_order": true})).is_true()
	H.run(_rt, 5)
	assert_float(_e()["fire"]["nacelles"]["level"]).is_equal(0.0)
	assert_bool(_e()["fire"]["nacelles"]["vented"]).is_true()
	assert_float(_e()["kpa"]).is_less(90.0)
	_rt.send({"type": "shelter_order", "value": true})
	H.run(_rt, 320)
	_rt.send_debug({"type": "fire_ignite", "zone": "saucer", "level": 0.5})
	assert_bool(H.accepted(_rt, {"type": "fire_vent", "zone": "saucer"})).is_true()


func test_a_big_fire_damages_its_zone() -> void:
	_rt.send_debug({"type": "fire_ignite", "zone": "saucer", "level": 1.0})
	H.run(_rt, 80)
	assert_float(H.comp(_rt, "fire_zone_saucer")["integrity"]).is_less(100.0)


func test_the_log_records_orders_and_events() -> void:
	_rt.send({"type": "set_alert", "value": "yellow"})
	_rt.send({"type": "env_system_set", "value": "b"})
	H.run(_rt, 3)
	var log: Array = _rt.snapshot()["ship"]["log"]
	var kinds: Array = log.map(func(e: Dictionary) -> String: return e["kind"])
	assert_array(kinds).contains(["order", "env_switch"])
	for e: Dictionary in log:
		assert_array(e.keys()).contains(["tick", "kind", "id", "text"])
	for i in 250:
		_rt.send({"type": "env_system_set", "value": "a" if i % 2 == 0 else "b"})
		_rt.step()
	assert_int((_rt.snapshot()["ship"]["log"] as Array).size()).is_equal(200)


func test_cancelling_the_shelter_order_stops_the_evacuation() -> void:
	_rt.send({"type": "shelter_order", "value": true})
	H.run(_rt, 50)
	assert_bool(_e()["evacuating"]).is_true()
	_rt.send({"type": "shelter_order", "value": false})
	H.run(_rt, 400)
	assert_bool(_e()["evacuating"]).is_false()
	assert_bool(_e()["evacuated"]).is_false()

extends GdUnitTestSuite
## Payload checks of every Phase 6 command: wrong or missing fields are rejected with a reason and a `rejected` event, never
## coerced; the debug-only hooks are not player commands.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(91)
	H.run(_rt, 5)


func after_test() -> void:
	_rt.dispose()


func _bad_payloads() -> Array:
	return [
		{"type": "antimatter_generator_set"}, {"type": "antimatter_generator_set", "value": "on"},
		{"type": "bussard_set"}, {"type": "bussard_set", "value": 1},
		{"type": "nacelle_eject"}, {"type": "nacelle_eject", "target": 5}, {"type": "nacelle_eject", "target": "keel"},
		{"type": "nacelle_injector_set", "target": "port"}, {"type": "nacelle_injector_set", "target": "port", "value": "off"},
		{"type": "nacelle_injector_set", "target": 1, "value": true},
		{"type": "deflector_set"}, {"type": "deflector_set", "gens": "2"}, {"type": "deflector_set", "gens": 1.5}, {"type": "deflector_set", "gens": true},
		{"type": "sensor_mode_set"}, {"type": "sensor_mode_set", "value": 1}, {"type": "sensor_mode_set", "value": "huge"},
		{"type": "rcs_set"}, {"type": "rcs_set", "value": "yes"},
		{"type": "tractor_engage"}, {"type": "tractor_engage", "emitter": "tractor_fore", "range_km": "1", "mass_t": 5},
		{"type": "tractor_engage", "emitter": 3, "range_km": 1, "mass_t": 5}, {"type": "tractor_engage", "emitter": "tractor_fore", "range_km": 1},
		{"type": "tractor_engage", "emitter": "tractor_fore", "range_km": -1, "mass_t": 5},
		{"type": "tractor_release"}, {"type": "tractor_release", "emitter": 7},
		{"type": "sep_crew_battle_bridge"}, {"type": "sep_crew_battle_bridge", "value": "true"},
		{"type": "sep_rejoin", "manual": "yes"},
		{"type": "computer_core_set"}, {"type": "computer_core_set", "target": "p1"}, {"type": "computer_core_set", "target": 1, "value": true},
		{"type": "computer_core_set", "target": "p1", "value": 0},
		{"type": "diag_run"}, {"type": "diag_run", "level": "4", "target": "sif_grid"}, {"type": "diag_run", "level": 4}, {"type": "diag_run", "level": 4, "target": 9},
		{"type": "phaser_standby_set"}, {"type": "phaser_standby_set", "value": 1}, {"type": "phaser_standby_set", "value": "loud"},
		{"type": "torpedo_load"}, {"type": "torpedo_load", "launcher": "fwd"}, {"type": "torpedo_load", "launcher": "fwd", "count": "3"},
		{"type": "torpedo_load", "launcher": 1, "count": 1}, {"type": "torpedo_prime", "launcher": null}, {"type": "torpedo_fire"},
		{"type": "autodestruct_start"}, {"type": "autodestruct_start", "by": "captain"}, {"type": "autodestruct_start", "by": "captain", "seconds": "30"},
		{"type": "autodestruct_start", "by": 1, "seconds": 30}, {"type": "autodestruct_confirm"}, {"type": "autodestruct_abort", "by": false},
		{"type": "env_system_set"}, {"type": "env_system_set", "value": 1}, {"type": "env_reserve_set"}, {"type": "env_reserve_set", "value": "off"},
		{"type": "env_limit_set"}, {"type": "env_limit_set", "value": "0.5"}, {"type": "shelter_order"}, {"type": "shelter_order", "value": "yes"},
		{"type": "fire_contain"}, {"type": "fire_contain", "zone": 2}, {"type": "fire_isolate", "zone": "saucer"}, {"type": "fire_isolate", "zone": "saucer", "value": "x"},
		{"type": "fire_vent", "zone": "saucer", "co_order": "yes"}, {"type": "fire_vent"},
		{"type": "shield_compensation_set"}, {"type": "shield_compensation_set", "value": "off"},
		{"type": "dock_set"}, {"type": "dock_set", "value": 1},
	]


func test_wrong_types_and_missing_fields_are_rejected_for_every_command() -> void:
	for c: Dictionary in _bad_payloads():
		var r := _rt.send(c)
		assert_bool(r["accepted"]).override_failure_message("accepted a bad payload: " + str(c)).is_false()
		assert_str(str(r.get("reason", ""))).override_failure_message("no reason for " + str(c)).is_not_empty()


func test_a_rejected_command_leaves_an_event_and_a_log_line() -> void:
	_rt.send({"type": "env_reserve_set", "value": "off"})
	var log: Array = _rt.snapshot()["ship"]["log"]
	var found := false
	for e: Dictionary in log:
		if e["kind"] == "rejected" and e["text"].contains("true or false"):
			found = true
	assert_bool(found).is_true()
	var kinds: Array = _rt.snapshot()["ship"]["events"].map(func(e: Dictionary) -> String: return e["type"])
	assert_array(kinds).contains(["rejected"])


func test_nothing_is_coerced_state_stays_as_it_was() -> void:
	_rt.send({"type": "env_reserve_set", "value": "off"})
	_rt.send({"type": "shelter_order"})
	_rt.send({"type": "shield_compensation_set", "value": "off"})
	_rt.send({"type": "rcs_set", "value": "false"})
	_rt.send({"type": "antimatter_generator_set", "value": "on"})
	H.run(_rt, 5)
	var s: Dictionary = _rt.snapshot()["ship"]
	assert_bool(s["environment"]["reserve_on"]).is_false()
	assert_bool(s["environment"]["evacuated"]).is_false()
	assert_bool(_rt.environment.shelter_ordered).is_false()
	assert_bool(s["shields"]["compensation"]).is_true()
	assert_bool(s["fuel"]["generator_on"]).is_false()


func test_good_payloads_are_still_accepted() -> void:
	for c: Dictionary in [
		{"type": "env_reserve_set", "value": true}, {"type": "shelter_order", "value": false}, {"type": "rcs_set", "value": false},
		{"type": "sensor_mode_set", "value": "narrow"}, {"type": "deflector_set", "gens": 1}, {"type": "env_limit_set", "value": 0.75},
		{"type": "computer_core_set", "target": "e1", "value": true}, {"type": "sep_crew_battle_bridge", "value": true},
		{"type": "phaser_standby_set", "value": "partial"}, {"type": "torpedo_load", "launcher": "fwd", "count": 2},
	]:
		assert_bool(_rt.send(c)["accepted"]).override_failure_message("rejected a good payload: " + str(c)).is_true()


func test_the_debug_only_hooks_are_not_player_commands() -> void:
	for c: Dictionary in [
		{"type": "latent_fault", "target": "sif_gen_p1", "amount": 100, "at": 50},
		{"type": "nacelle_fault", "target": "port", "rate": 0.01},
		{"type": "fire_ignite", "zone": "saucer", "level": 0.5},
		{"type": "damage", "target": "sif_gen_p1", "amount": 10},
		{"type": "repair", "target": "sif_gen_p1"},
		{"type": "add_heat", "target": "warp_core", "amount": 1},
	]:
		var r := _rt.send(c)
		assert_bool(r["accepted"]).override_failure_message("a player sent " + str(c)).is_false()
		assert_str(r["reason"]).contains("not a player command")
	H.run(_rt, 150)
	assert_float(H.comp(_rt, "sif_gen_p1")["integrity"]).is_equal(100.0)
	assert_float(_rt.snapshot()["ship"]["nacelles"]["port"]["coil_heat"]).is_less(0.01)


func test_the_debug_hooks_check_their_own_payload() -> void:
	assert_bool(_rt.send_debug({"type": "latent_fault", "target": "sif_gen_p1", "amount": "x", "at": 5})["accepted"]).is_false()
	assert_bool(_rt.send_debug({"type": "latent_fault", "target": "sif_gen_p1", "amount": 50})["accepted"]).is_false()
	assert_bool(_rt.send_debug({"type": "nacelle_fault", "target": "keel", "rate": 0.01})["accepted"]).is_false()
	assert_bool(_rt.send_debug({"type": "nacelle_fault", "target": "port", "rate": "hot"})["accepted"]).is_false()
	assert_bool(_rt.send_debug({"type": "fire_ignite", "zone": "saucer", "level": 5.0})["accepted"]).is_false()
	assert_bool(_rt.send_debug({"type": "latent_fault", "target": "sif_gen_p1", "amount": 50, "at": 500})["accepted"]).is_true()
	assert_bool(_rt.send_debug({"type": "nacelle_fault", "target": "port", "rate": 0.0})["accepted"]).is_true()

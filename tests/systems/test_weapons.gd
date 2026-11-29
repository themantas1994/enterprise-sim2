extends GdUnitTestSuite
## Weapons power (D-PHAS-001..013), 3 torpedo launchers (D-TORP-001..013), auto-destruct (D-DEST-001..007).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(51)
	H.run(_rt, 5)


func after_test() -> void:
	_rt.dispose()


func _w() -> Dictionary:
	return _rt.snapshot()["ship"]["weapons"]


func test_phaser_standby_sets_the_array_power() -> void:
	assert_str(_w()["phasers"]["standby"]).is_equal("cold")
	assert_bool(H.accepted(_rt, {"type": "phaser_standby_set", "value": "full"})).is_true()
	H.run(_rt, 80)
	assert_str(_w()["phasers"]["standby"]).is_equal("full")
	assert_int(_w()["phasers"]["arrays_on"]).is_equal(12)  # D-PHAS-013
	assert_float(_w()["phasers"]["mw"]).is_greater(40.0)
	assert_float(_w()["phasers"]["charge"]).is_greater(0.9)
	_rt.send({"type": "phaser_standby_set", "value": "partial"})
	H.run(_rt, 5)
	assert_int(_w()["phasers"]["arrays_on"]).is_equal(6)
	assert_bool(H.accepted(_rt, {"type": "phaser_standby_set", "value": "loud"})).is_false()


func test_alert_modes_set_the_phaser_standby() -> void:
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 20)
	assert_str(_w()["phasers"]["standby"]).is_equal("full")  # D-MODE-020
	_rt.send({"type": "set_alert", "value": "yellow"})
	H.run(_rt, 20)
	assert_str(_w()["phasers"]["standby"]).is_equal("partial")  # D-MODE-019


func test_lost_arrays_reduce_the_count() -> void:
	_rt.send({"type": "phaser_standby_set", "value": "full"})
	_rt.send_debug({"type": "damage", "target": "phaser_arr_04", "amount": 100})
	H.run(_rt, 10)
	assert_int(_w()["phasers"]["arrays_on"]).is_equal(11)


func test_three_launchers_load_prime_and_fire() -> void:
	var t: Dictionary = _w()["torpedoes"]
	assert_int(t["stock"]).is_equal(275)  # D-TORP-004
	assert_bool(t["fwd"]["usable"]).is_true()
	assert_bool(t["aft"]["usable"]).is_true()
	assert_bool(t["saucer"]["usable"]).is_false()  # closed to space while joined (D-TORP-010)
	assert_bool(H.accepted(_rt, {"type": "torpedo_fire", "launcher": "fwd"})).is_false()  # nothing loaded
	assert_bool(H.accepted(_rt, {"type": "torpedo_load", "launcher": "fwd", "count": 3})).is_true()
	assert_bool(H.accepted(_rt, {"type": "torpedo_load", "launcher": "fwd", "count": 8})).is_false()  # over 10 (D-TORP-003)
	assert_bool(H.accepted(_rt, {"type": "torpedo_fire", "launcher": "fwd"})).is_false()  # not primed
	assert_bool(H.accepted(_rt, {"type": "torpedo_prime", "launcher": "fwd"})).is_true()
	H.run(_rt, 3)
	assert_bool(_w()["torpedoes"]["fwd"]["armed"]).is_false()
	assert_bool(H.accepted(_rt, {"type": "torpedo_fire", "launcher": "fwd"})).is_false()  # arming takes 1.02 s (D-TORP-008)
	H.run(_rt, 15)
	assert_bool(_w()["torpedoes"]["fwd"]["armed"]).is_true()
	assert_float(H.comp(_rt, "torpedo_launcher_fwd")["power"]).is_greater(1.0)
	assert_bool(H.accepted(_rt, {"type": "torpedo_fire", "launcher": "fwd"})).is_true()
	H.run(_rt, 2)
	assert_int(_w()["torpedoes"]["fwd"]["loaded"]).is_equal(2)
	assert_int(_w()["torpedoes"]["stock"]).is_equal(272)
	assert_float(_w()["torpedoes"]["fwd"]["reload_s"]).is_greater(0.0)
	assert_bool(H.accepted(_rt, {"type": "torpedo_fire", "launcher": "fwd"})).is_false()  # reloading
	H.run(_rt, 60)
	assert_bool(H.accepted(_rt, {"type": "torpedo_fire", "launcher": "fwd"})).is_true()


func test_load_is_limited_by_the_casings_aboard_and_bad_input() -> void:
	_rt.weapons.stock = 2
	assert_bool(H.accepted(_rt, {"type": "torpedo_load", "launcher": "aft", "count": 3})).is_false()
	assert_bool(H.accepted(_rt, {"type": "torpedo_load", "launcher": "aft", "count": 0})).is_false()
	assert_bool(H.accepted(_rt, {"type": "torpedo_load", "launcher": "side", "count": 1})).is_false()
	assert_bool(H.accepted(_rt, {"type": "torpedo_prime", "launcher": "aft"})).is_false()  # nothing loaded


func test_the_saucer_launcher_opens_when_separated() -> void:
	_rt.send({"type": "sep_crew_battle_bridge", "value": true})
	_rt.send({"type": "sep_start"})
	H.run_until(_rt, func() -> bool: return _rt.separation.state == "separated", 200)
	assert_bool(_w()["torpedoes"]["saucer"]["usable"]).is_true()
	assert_bool(H.accepted(_rt, {"type": "torpedo_load", "launcher": "saucer", "count": 1})).is_true()
	assert_str(_w()["autodestruct"]["kind"]).is_equal("secondary")  # D-DEST-005


func test_launchers_are_shut_in_reduced_power() -> void:
	_rt.send({"type": "set_mode", "value": "reduced_power"})
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "torpedo_load", "launcher": "fwd", "count": 1})).is_false()  # D-MODE-027


func test_auto_destruct_sequence_and_end_state() -> void:
	assert_str(_w()["autodestruct"]["state"]).is_equal("idle")
	assert_str(_w()["autodestruct"]["kind"]).is_equal("primary")
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "chief", "seconds": 30})).is_false()  # D-DEST-001
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "captain", "seconds": 1})).is_false()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "xo"})).is_false()  # not started
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "captain", "seconds": 20})).is_true()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "captain"})).is_false()  # a different officer (D-DEST-002)
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "xo"})).is_true()
	H.run(_rt, 50)
	assert_str(_w()["autodestruct"]["state"]).is_equal("counting")
	assert_float(_w()["autodestruct"]["left_s"]).is_between(10.0, 16.0)
	assert_bool(H.accepted(_rt, {"type": "autodestruct_abort", "by": "ops"})).is_false()  # D-DEST-003
	H.run(_rt, 160)
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_true()
	assert_str(_rt.snapshot()["ship"]["destroyed_reason"]).is_equal("autodestruct")
	assert_str(_w()["autodestruct"]["state"]).is_equal("done")


func test_auto_destruct_can_be_aborted_before_t_zero() -> void:
	# the authority order is enforced now (D-DEST-001, D-DEST-002): captain starts, first officer confirms
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "captain", "seconds": 30})).is_true()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "xo"})).is_true()
	H.run(_rt, 20)
	assert_bool(H.accepted(_rt, {"type": "autodestruct_abort", "by": "captain"})).is_true()
	assert_str(_w()["autodestruct"]["state"]).is_equal("aborted")
	H.run(_rt, 400)
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_false()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_abort", "by": "captain"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "captain", "seconds": 30})).is_true()  # can start again


func test_cruise_keeps_five_of_twelve_arrays_ready_at_cold_standby() -> void:
	assert_str(_w()["phasers"]["standby"]).is_equal("cold")
	assert_int(_w()["phasers"]["arrays_on"]).is_equal(5)  # at least 40 percent (D-MODE-017), whatever the charge allocation
	_rt.send_debug({"type": "damage", "target": "phaser_arr_02", "amount": 100})
	_rt.send_debug({"type": "damage", "target": "phaser_arr_03", "amount": 100})
	H.run(_rt, 10)
	assert_int(_w()["phasers"]["arrays_on"]).is_equal(5)
	_rt.send({"type": "set_mode", "value": "reduced_power"})
	H.run(_rt, 30)
	assert_int(_w()["phasers"]["arrays_on"]).is_equal(0)  # D-MODE-027


func test_autodestruct_authority_order_and_fallback() -> void:
	var start := {"type": "autodestruct_start", "by": "xo", "seconds": 30}
	assert_bool(H.accepted(_rt, start)).is_false()  # the captain starts (D-DEST-001)
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "ops", "seconds": 30})).is_false()
	assert_bool(H.accepted(_rt, {"type": "officer_available", "officer": "captain", "value": false})).is_true()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "captain", "seconds": 30})).is_false()  # unavailable
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "ops", "seconds": 30})).is_false()  # xo still available
	assert_bool(H.accepted(_rt, start)).is_true()  # fallback: first officer starts
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "captain"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "ops"})).is_true()  # xo started, ops confirms
	H.run(_rt, 2)
	var auth: Dictionary = _w()["autodestruct"]["auth"]
	assert_str(auth["started_by"]).is_equal("xo")
	assert_str(auth["confirmed_by"]).is_equal("ops")
	assert_array(auth["unavailable"]).contains_exactly(["captain"])
	assert_bool(H.accepted(_rt, {"type": "officer_available", "officer": "chief", "value": false})).is_false()
	assert_bool(H.accepted(_rt, {"type": "officer_available", "officer": "xo"})).is_false()


func test_ops_confirms_only_when_the_first_officer_is_unavailable() -> void:
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "captain", "seconds": 30})).is_true()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "ops"})).is_false()
	H.accepted(_rt, {"type": "officer_available", "officer": "xo", "value": false})
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "xo"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "ops"})).is_true()


# review round G: an ops start must never leave nobody able to confirm or abort
func test_ops_start_can_be_aborted_by_ops_while_both_are_unavailable_and_confirmed_by_the_captain_afterwards() -> void:
	H.accepted(_rt, {"type": "officer_available", "officer": "captain", "value": false})
	H.accepted(_rt, {"type": "officer_available", "officer": "xo", "value": false})
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "ops", "seconds": 30})).is_true()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "ops"})).is_false()  # one officer cannot do both
	assert_bool(H.accepted(_rt, {"type": "autodestruct_abort", "by": "ops"})).is_true()  # but can undo it
	assert_str(_w()["autodestruct"]["state"]).is_equal("aborted")
	assert_str(_w()["autodestruct"]["auth"]["confirmed_by"]).is_empty()
	assert_bool(H.accepted(_rt, {"type": "autodestruct_start", "by": "ops", "seconds": 30})).is_true()
	H.accepted(_rt, {"type": "officer_available", "officer": "captain", "value": true})
	assert_bool(H.accepted(_rt, {"type": "autodestruct_abort", "by": "ops"})).is_false()  # the captain is back: ops may not abort
	assert_bool(H.accepted(_rt, {"type": "autodestruct_confirm", "by": "captain"})).is_true()
	assert_str(_w()["autodestruct"]["auth"]["started_by"]).is_equal("ops")
	H.run(_rt, 3)
	assert_bool(H.accepted(_rt, {"type": "autodestruct_abort", "by": "captain"})).is_true()
	assert_str(_w()["autodestruct"]["auth"]["confirmed_by"]).is_empty()

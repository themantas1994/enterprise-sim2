extends GdUnitTestSuite
## Free play (ADR 0004 section 2 and 3).

const H := preload("res://tests/systems/ship_helpers.gd")


func test_freeplay_key_is_inactive_outside_free_play() -> void:
	var rt := H.make(1)
	H.run(rt, 3)
	var fp: Dictionary = rt.snapshot()["ship"]["freeplay"]
	assert_bool(fp["active"]).is_false()
	assert_int(fp["faults_raised"]).is_equal(0)
	assert_array(fp["active_faults"]).is_empty()
	assert_int(fp["next_fault_ticks"]).is_equal(-1)
	assert_dict(rt.snapshot()["ship"]["scenario"]).is_empty()
	rt.dispose()


func test_start_free_play_resets_and_activates() -> void:
	var rt := H.make(1)
	H.run(rt, 30)
	assert_bool(rt.start_free_play(42)).is_true()
	assert_int(rt.tick).is_equal(0)
	var fp: Dictionary = rt.snapshot()["ship"]["freeplay"]
	assert_bool(fp["active"]).is_true()
	assert_int(fp["seed"]).is_equal(42)
	assert_int(fp["next_fault_ticks"]).is_greater(0)
	assert_dict(rt.snapshot()["ship"]["scenario"]).is_empty()
	assert_bool(rt.start_scenario("coolant_leak")).is_true()
	assert_bool(rt.snapshot()["ship"]["freeplay"]["active"]).is_false()
	rt.dispose()

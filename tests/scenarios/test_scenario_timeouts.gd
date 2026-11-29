extends GdUnitTestSuite
## Every scenario with a timer is lost when the time runs out ("time ran out"), using a short limit in the ship data.

const H := preload("res://tests/systems/ship_helpers.gd")


func _timeout_run(id: String, limit: int, prep: Callable = Callable()) -> Dictionary:
	var rt := H.make(95, func(raw: Dictionary) -> void:
		raw["systems"][id]["time_limit"]["value"] = limit)
	assert_bool(rt.start_scenario(id)).is_true()
	if prep.is_valid():
		prep.call(rt)
	H.run(rt, limit + 20)
	var sc: Dictionary = rt.snapshot()["ship"]["scenario"]
	rt.dispose()
	return sc


func test_pod_containment_loss_times_out_when_the_containment_is_held_below_the_ok_level() -> void:
	# the containment is neither restored enough nor collapsed within the limit
	var sc := _timeout_run("pod_containment_loss", 60)
	assert_str(sc["status"]).is_equal("lost")
	assert_str(sc["reason"]).contains("time ran out")
	assert_int(sc["time_left"]).is_equal(0)


func test_sif_idf_cascade_has_no_time_loss_but_a_win_at_the_end() -> void:
	var sc := _timeout_run("sif_idf_cascade", 50)
	assert_str(sc["status"]).is_equal("won")  # the end of the timer with the ladder below 3 is the win


func test_saucer_separation_warp_times_out() -> void:
	var sc := _timeout_run("saucer_separation_warp", 50)
	assert_str(sc["status"]).is_equal("lost")
	assert_str(sc["reason"]).contains("time ran out")


func test_cold_start_aux_times_out() -> void:
	var sc := _timeout_run("cold_start_aux", 50)
	assert_str(sc["status"]).is_equal("lost")
	assert_str(sc["reason"]).contains("time ran out")


func test_bussard_refuel_times_out() -> void:
	var sc := _timeout_run("bussard_refuel", 50)
	assert_str(sc["status"]).is_equal("lost")
	assert_str(sc["reason"]).contains("time ran out")


func test_reduced_power_survival_times_out() -> void:
	var sc := _timeout_run("reduced_power_survival", 50)
	assert_str(sc["status"]).is_equal("lost")
	assert_str(sc["reason"]).contains("time ran out")

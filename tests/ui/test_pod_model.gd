extends GdUnitTestSuite
## Phase 9 L1 (A9): PodModel, the pure model of the antimatter pod containment strip.

const DEAD := {"state": "destroyed", "integrity": 0.0}


func _pods(over: Dictionary = {}) -> Dictionary:
	var c := {}
	for i in range(1, 31):
		c["antimatter_pod_%02d" % i] = {"state": "ok", "integrity": 100.0}
	c["antimatter_containment"] = {"state": "ok", "power": 2.0, "integrity": 100.0}
	c.merge(over, true)
	return c


func _snap(fuel: Dictionary = {}, comps: Dictionary = {}) -> Dictionary:
	var f := {"antimatter_m3": 3000.0, "containment": 1.0, "pods_ejected": false, "generator_on": true}
	f.merge(fuel, true)
	return {"ship": {"fuel": f}, "components": _pods(comps)}


func _count(m: Dictionary, st: String) -> int:
	var n := 0
	for p: Dictionary in m["pods"]:
		if p["state"] == st:
			n += 1
	return n


func test_empty_snapshot_is_a_valid_idle_picture_of_30_cells() -> void:
	var m := PodModel.view({}, {})
	assert_str(m["state"]).is_equal("idle")
	assert_bool(m["empty"]).is_true()
	assert_int((m["pods"] as Array).size()).is_equal(30)      # D-FUEL-001
	assert_bool(m["from_components"]).is_false()


func test_garbage_input_never_throws() -> void:
	assert_str(PodModel.view({"ship": {"fuel": 4}, "components": "x"}, {"ship": []})["state"]).is_equal("idle")


func test_without_pod_components_30_equal_cells_come_from_the_containment_value() -> void:
	var m := PodModel.view({"ship": {"fuel": {"containment": 0.6, "antimatter_m3": 3000.0}}})
	assert_bool(m["from_components"]).is_false()
	assert_int((m["pods"] as Array).size()).is_equal(30)
	assert_float(m["pods"][0]["field"]).is_equal_approx(0.6, 1e-6)
	assert_float(m["pods"][29]["field"]).is_equal_approx(0.6, 1e-6)


func test_normal_full_containment() -> void:
	var m := PodModel.view(_snap())
	assert_str(m["state"]).is_equal("normal")
	assert_bool(m["from_components"]).is_true()
	assert_int(_count(m, "contained")).is_equal(30)
	assert_float(m["fill"]).is_equal_approx(1.0, 1e-6)           # 3000 m3 of D-FUEL-003
	assert_bool(m["feed"]["on"]).is_true()


func test_idle_when_there_is_no_antimatter() -> void:
	var m := PodModel.view(_snap({"antimatter_m3": 0.0, "generator_on": false}))
	assert_str(m["state"]).is_equal("idle")


func test_stressed_when_containment_falls_cells_go_weak() -> void:
	var m := PodModel.view(_snap({"containment": 0.6}), _snap({"containment": 0.7}))
	assert_str(m["state"]).is_equal("stressed")
	assert_bool(m["falling"]).is_true()
	assert_int(_count(m, "weak")).is_equal(30)
	assert_bool(PodModel.view(_snap({"containment": 0.6}), {})["falling"]).is_false()
	assert_bool(PodModel.view(_snap({"containment": 0.9}), _snap({"containment": 0.9}))["falling"]).is_false()


func test_failed_when_containment_is_nearly_gone_or_a_pod_is_lost() -> void:
	assert_str(PodModel.view(_snap({"containment": 0.2}))["state"]).is_equal("failed")
	var m := PodModel.view(_snap({}, {"antimatter_pod_07": DEAD}))
	assert_str(m["state"]).is_equal("failed")
	assert_str(m["pods"][6]["state"]).is_equal("lost")
	assert_int(m["lost_pods"]).is_equal(1)


func test_a_dead_containment_feed_fails_and_is_shown_as_cut() -> void:
	var m := PodModel.view(_snap({}, {"antimatter_containment": DEAD}))
	assert_bool(m["feed"]["lost"]).is_true()
	assert_bool(m["feed"]["on"]).is_false()
	assert_str(m["state"]).is_equal("failed")
	var cold := PodModel.view(_snap({}, {"antimatter_containment": {"state": "unpowered", "power": 0.0}}))
	assert_bool(cold["feed"]["on"]).is_false()
	assert_bool(cold["feed"]["lost"]).is_false()


func test_lost_when_the_pods_are_ejected() -> void:
	var m := PodModel.view(_snap({"pods_ejected": true, "containment": 0.0, "antimatter_m3": 0.0}))
	assert_str(m["state"]).is_equal("lost")
	assert_int(_count(m, "ejected")).is_equal(30)
	assert_bool(m["ejected"]).is_true()


func test_pod_field_is_containment_times_pod_integrity() -> void:
	var m := PodModel.view(_snap({"containment": 0.8}, {"antimatter_pod_02": {"state": "ok", "integrity": 50.0}}))
	assert_float(m["pods"][0]["field"]).is_equal_approx(0.8, 1e-6)
	assert_float(m["pods"][1]["field"]).is_equal_approx(0.4, 1e-6)
	assert_str(m["pods"][1]["state"]).is_equal("weak")


func test_reduced_motion_is_still_with_the_same_information() -> void:
	var s := _snap({"containment": 0.5})
	var live := PodModel.view(s, _snap({"containment": 0.6}))
	var still := PodModel.view(s, _snap({"containment": 0.6}), {"reduced": true})
	assert_bool(live["flicker"]).is_true()
	assert_bool(still["flicker"]).is_false()
	assert_bool(still["motion"]).is_false()
	assert_str(still["state"]).is_equal(live["state"])
	assert_int(_count(still, "weak")).is_equal(_count(live, "weak"))
	assert_bool(still["falling"]).is_true()


func test_degraded_and_hidden_have_no_flicker_and_no_particles() -> void:
	var s := _snap({"containment": 0.5})
	assert_bool(PodModel.view(s, {}, {"degraded": true})["flicker"]).is_false()
	assert_bool(PodModel.view(s, {}, {"hidden": true})["flicker"]).is_false()
	assert_int(PodModel.view(s)["particles"]).is_equal(0)


func test_the_model_is_pure_and_never_sends() -> void:
	assert_bool(FileAccess.get_file_as_string("res://ui/anim/pod_model.gd").contains("send(")).is_false()

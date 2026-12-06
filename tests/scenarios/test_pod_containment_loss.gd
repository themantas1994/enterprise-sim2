extends GdUnitTestSuite
## pod_containment_loss: eject the pods or restore the containment power; with the ejection system unpowered nothing fires
## and the ship is lost (D1, D-FUEL-005, D-SAFE-005, D-SAFE-010). Commands only.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(71)
	assert_bool(_rt.start_scenario("pod_containment_loss")).is_true()


func after_test() -> void:
	_rt.dispose()


func test_starts_with_falling_containment_facts_and_objectives() -> void:
	H.run(_rt, 50)
	assert_str(H.scenario(_rt)["status"]).is_equal("running")
	assert_float(H.scenario(_rt)["facts"]["containment"]).is_less(0.5)
	assert_bool(H.scenario(_rt)["facts"]["eject_ready"]).is_true()
	assert_float(H.scenario(_rt)["facts"]["antimatter_m3"]).is_greater(2900.0)
	assert_bool(H.scenario(_rt)["facts"]["pods_ejected"]).is_false()
	assert_int((H.scenario(_rt)["objectives"] as Array).size()).is_greater(0)
	assert_int(H.scenario(_rt)["time_left"]).is_between(1400, 1500)


func test_win_by_ejecting_the_pods() -> void:
	H.run(_rt, 20)
	assert_bool(H.accepted(_rt, {"type": "pods_eject"})).is_true()
	H.run(_rt, 3)
	assert_str(H.scenario(_rt)["status"]).is_equal("won")
	assert_str(H.scenario(_rt)["reason"]).contains("ejected")
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_false()


func test_win_by_restoring_the_containment_power() -> void:
	H.run(_rt, 100)
	assert_bool(H.accepted(_rt, {"type": "restore_conduit", "target": "ld_antimatter_containment"})).is_true()
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 1200)
	assert_int(n).is_less(1200)
	assert_str(H.scenario(_rt)["status"]).is_equal("won")
	assert_str(H.scenario(_rt)["reason"]).contains("restored")
	assert_bool(_rt.snapshot()["ship"]["fuel"]["pods_ejected"]).is_false()


func test_doing_nothing_the_powered_ejection_system_fires_by_itself() -> void:
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 1500)
	assert_int(n).is_less(1500)
	assert_str(H.scenario(_rt)["status"]).is_equal("won")  # D1: automatic ejection
	assert_bool(_rt.snapshot()["ship"]["fuel"]["pods_ejected"]).is_true()


func test_lose_with_the_ejection_system_unpowered() -> void:
	assert_bool(H.accepted(_rt, {"type": "cut_conduit", "target": "ld_warp_core_aux"})).is_true()
	H.run(_rt, 20)
	assert_bool(H.accepted(_rt, {"type": "pods_eject"})).is_false()
	assert_bool(H.scenario(_rt)["facts"]["eject_ready"]).is_false()
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 1600)
	assert_int(n).is_less(1600)
	assert_str(H.scenario(_rt)["status"]).is_equal("lost")
	assert_str(H.scenario(_rt)["reason"]).contains("antimatter_breach")
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_true()
	H.run(_rt, 20)
	assert_str(H.scenario(_rt)["status"]).is_equal("lost")  # final


func test_same_seed_same_run() -> void:
	var b := H.make(71)
	b.start_scenario("pod_containment_loss")
	for rt: ShipRuntime in [_rt, b]:
		H.run(rt, 100)
		rt.send({"type": "restore_conduit", "target": "ld_antimatter_containment"})
		H.run(rt, 300)
	assert_str(H.fingerprint(_rt)).is_equal(H.fingerprint(b))
	b.dispose()

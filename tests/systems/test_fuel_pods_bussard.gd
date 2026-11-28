extends GdUnitTestSuite
## Antimatter pods, pod ejection (D1, D-SAFE-005, D-SAFE-010), onboard generator (D-FUEL-013..016), Bussard ramscoop
## (D-BUSS-001..007), fuel use (D-FUEL-021).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(6)
	H.run(_rt, 5)


func after_test() -> void:
	_rt.dispose()


func _fuel() -> Dictionary:
	return _rt.snapshot()["ship"]["fuel"]


func test_pods_eject_needs_the_ejection_system_and_empties_the_pods() -> void:
	assert_float(_fuel()["antimatter_m3"]).is_equal_approx(3000.0, 1.0)
	assert_bool(H.accepted(_rt, {"type": "pods_eject"})).is_true()
	H.run(_rt, 3)
	assert_bool(_fuel()["pods_ejected"]).is_true()
	assert_float(_fuel()["antimatter_m3"]).is_equal(0.0)
	assert_bool(H.accepted(_rt, {"type": "pods_eject"})).is_false()  # already ejected


func test_pods_eject_is_refused_without_ejection_power() -> void:
	_rt.send({"type": "cut_conduit", "target": "ld_warp_core_aux"})
	H.run(_rt, 20)
	var r := _rt.send({"type": "pods_eject"})
	assert_bool(r["accepted"]).is_false()
	assert_str(r["reason"]).contains("nothing fires")


func test_automatic_pod_ejection_at_collapse_with_ejection_power() -> void:
	_rt.send({"type": "cut_conduit", "target": "ld_antimatter_containment"})
	var n := H.run_until(_rt, func() -> bool: return _rt.fuel.pods_ejected, 2200)
	assert_int(n).is_less(2200)
	assert_bool(_rt.destroyed).is_false()


func test_unpowered_ejection_means_nothing_fires_and_the_ship_is_lost() -> void:
	_rt.send({"type": "cut_conduit", "target": "ld_antimatter_containment"})
	_rt.send({"type": "cut_conduit", "target": "ld_warp_core_aux"})
	var n := H.run_until(_rt, func() -> bool: return _rt.destroyed, 2600)
	assert_int(n).is_less(2600)
	assert_bool(_fuel()["pods_ejected"]).is_false()
	assert_str(_rt.destroyed_reason).is_equal("antimatter_breach")


func test_generator_makes_antimatter_at_the_manual_rate_from_deuterium() -> void:
	_rt.fuel.set_level("antimatter_pod_30", 50.0)
	var main0: float = _rt.fuel.levels["deuterium_tank_main"]
	assert_bool(H.accepted(_rt, {"type": "antimatter_generator_set", "value": true})).is_true()
	H.run(_rt, 20)
	assert_float(_fuel()["generator_rate_m3h"]).is_equal_approx(0.08, 0.0001)  # D-FUEL-013
	var used: float = main0 - _rt.fuel.levels["deuterium_tank_main"]
	assert_float(used).is_greater(9.0 * 0.08 / 36000.0 * 19.0)  # ten units of deuterium make one of antimatter (D-FUEL-014), plus the burn


func test_fuel_use_is_reported() -> void:
	assert_float(_fuel()["burn_m3h"]).is_greater(0.0)


func test_bussard_needs_the_deflector_and_power() -> void:
	assert_bool(H.accepted(_rt, {"type": "deflector_set", "gens": 0})).is_true()
	H.run(_rt, 5)
	var r := _rt.send({"type": "bussard_set", "value": true})
	assert_bool(r["accepted"]).is_false()
	assert_str(r["reason"]).contains("deflector")
	assert_bool(H.accepted(_rt, {"type": "deflector_set", "gens": 1})).is_true()
	H.run(_rt, 5)
	assert_bool(H.accepted(_rt, {"type": "bussard_set", "value": true})).is_true()
	H.run(_rt, 10)
	assert_float(H.comp(_rt, "bussard_collector_port")["power"]).is_greater(10.0)
	_rt.send_debug({"type": "damage", "target": "bussard_collector_stbd", "amount": 100})
	H.run(_rt, 3)
	assert_bool(H.accepted(_rt, {"type": "bussard_set", "value": false})).is_true()
	assert_bool(H.accepted(_rt, {"type": "bussard_set", "value": true})).is_false()  # a collector is lost


func test_bussard_collects_at_warp_and_fills_the_main_tank() -> void:
	_rt.fuel.set_level("deuterium_tank_main", 100.0)
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_warp", "value": 4.0})
	assert_bool(H.accepted(_rt, {"type": "bussard_set", "value": true})).is_true()
	H.run(_rt, 300)
	assert_float(_fuel()["bussard_rate_m3h"]).is_greater(0.0)
	assert_float(_rt.fuel.levels["deuterium_tank_main"]).is_greater(120.0)
	assert_bool(_fuel()["bussard_on"]).is_true()


func test_bussard_is_refused_when_the_holding_tank_is_full() -> void:
	_rt.fuel.bussard_tank = float(_rt.tune("bussard", "tank_m3"))
	assert_bool(H.accepted(_rt, {"type": "bussard_set", "value": true})).is_false()

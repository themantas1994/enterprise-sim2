extends GdUnitTestSuite
## Bug-fix round before Phase 10: shields up/down, impulse is sublight only, repair progress, fuel status.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func after_test() -> void:
	if _rt != null:
		_rt.dispose()
		_rt = null


func _ship(section: String) -> Dictionary:
	return _rt.snapshot()["ship"][section]


func _to_warp(w: float) -> void:
	_rt.send({"type": "core_set_mode", "value": "warp"})
	_rt.send({"type": "set_output", "target": "warp_core", "value": 5000})
	assert_bool(H.accepted(_rt, {"type": "set_warp", "value": w})).is_true()
	H.run(_rt, int(w / 0.05) + 60)


# --- shields: explicit up/down -----------------------------------------------------------------------------------

func test_shields_can_be_lowered_and_raised() -> void:
	_rt = H.make()
	H.run(_rt, 20)
	assert_bool(_ship("shields")["raised"]).is_true()
	assert_bool(H.accepted(_rt, {"type": "shield_set_raised", "value": false})).is_true()
	H.run(_rt, 200)
	var s := _ship("shields")
	assert_bool(s["raised"]).is_false()
	assert_float(s["strength"]).is_less(0.01)
	assert_int(s["active_generators"].size()).is_equal(0)
	assert_float(H.demand(_rt, "shield")).is_equal_approx(0.0, 0.01)
	assert_bool(H.accepted(_rt, {"type": "shield_set_raised", "value": true})).is_true()
	H.run(_rt, 200)
	s = _ship("shields")
	assert_bool(s["raised"]).is_true()
	assert_float(s["strength"]).is_greater(0.05)
	assert_int(s["active_generators"].size()).is_equal(3)


func test_shield_raise_command_validates_its_value() -> void:
	_rt = H.make()
	assert_bool(H.accepted(_rt, {"type": "shield_set_raised", "value": "yes"})).is_false()
	assert_bool(H.accepted(_rt, {"type": "shield_set_raised"})).is_false()


func test_an_alert_raises_lowered_shields() -> void:
	_rt = H.make()
	_rt.send({"type": "shield_set_raised", "value": false})
	H.run(_rt, 100)
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 400)
	assert_bool(_ship("shields")["raised"]).is_true()
	assert_float(_ship("shields")["strength"]).is_greater(0.95)


func test_shields_can_be_lowered_during_an_alert_and_stay_down() -> void:
	_rt = H.make()
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 400)
	_rt.send({"type": "shield_set_raised", "value": false})
	H.run(_rt, 400)
	assert_float(_ship("shields")["strength"]).is_less(0.01)
	assert_bool(_ship("shields")["raised"]).is_false()


func test_shield_section_gives_the_commanded_level_per_facing() -> void:
	_rt = H.make()
	H.run(_rt, 20)
	var t: Dictionary = _ship("shields")["targets"]
	for f: String in ["fore", "aft", "port", "stbd"]:
		assert_float(t[f]).is_equal_approx(0.0588, 0.001)  # the cruise level, which is not a collapse
	_rt.send({"type": "shield_set_raised", "value": false})
	H.run(_rt, 5)
	for f: String in ["fore", "aft", "port", "stbd"]:
		assert_float(_ship("shields")["targets"][f]).is_equal(0.0)


func test_shields_survive_a_warp_cycle_in_every_alert() -> void:
	for alert: String in ["green", "red"]:
		_rt = H.make()
		_rt.send({"type": "set_alert", "value": alert})
		H.run(_rt, 400)
		var before: float = _ship("shields")["strength"]
		_to_warp(6.0)
		_rt.send({"type": "set_warp", "value": 0.0})
		H.run(_rt, 300)
		assert_float(_ship("shields")["strength"]).is_equal_approx(before, 0.01)
		_rt.dispose()
		_rt = null


# --- impulse is sublight only -------------------------------------------------------------------------------------

func test_impulse_is_refused_while_at_warp() -> void:
	_rt = H.make()
	_to_warp(3.0)
	assert_bool(H.accepted(_rt, {"type": "set_impulse", "value": 0.3})).is_false()
	assert_bool(H.accepted(_rt, {"type": "set_impulse", "value": 0.0})).is_true()
	_rt.send({"type": "set_warp", "value": 0.0})
	H.run(_rt, 200)
	assert_bool(H.accepted(_rt, {"type": "set_impulse", "value": 0.3})).is_true()


func test_engaging_warp_drops_the_impulse_thrust() -> void:
	_rt = H.make()
	assert_bool(H.accepted(_rt, {"type": "set_impulse", "value": 0.4})).is_true()
	H.run(_rt, 100)
	assert_float(_ship("propulsion")["impulse"]).is_greater(0.3)
	_to_warp(3.0)
	var p := _ship("propulsion")
	assert_float(p["impulse"]).is_equal(0.0)
	assert_float(p["impulse_target"]).is_equal(0.0)
	assert_float(p["speed_c"]).is_equal(0.0)
	assert_float(H.comp(_rt, "impulse_drive")["demand"]).is_equal_approx(10.0, 0.01)  # idle load only


# --- repair progress ---------------------------------------------------------------------------------------------

func test_repair_teams_report_total_and_remaining_ticks() -> void:
	_rt = H.make()
	_rt.send_debug({"type": "damage", "target": "coolant_core", "amount": 40})
	H.run(_rt, 2)
	assert_bool(H.accepted(_rt, {"type": "assign_team", "team": "dc_team_1", "target": "coolant_core"})).is_true()
	H.run(_rt, 10)
	var t: Dictionary = _ship("damage_control")["teams"]["dc_team_1"]
	assert_int(t["total"]).is_greater(100)
	assert_int(t["left"]).is_equal(t["total"] - 10)
	var row: Dictionary = {}
	for e: Dictionary in _ship("damage_control")["queue"]:
		if e["id"] == "coolant_core":
			row = e
	assert_int(row["left"]).is_equal(t["left"])
	assert_int(row["total"]).is_equal(t["total"])


func test_idle_team_reports_zero_total() -> void:
	_rt = H.make()
	var t: Dictionary = _ship("damage_control")["teams"]["dc_team_2"]
	assert_int(t["total"]).is_equal(0)
	assert_int(t["left"]).is_equal(0)


# --- fuel: levels, generator and Bussard status ---------------------------------------------------------------------

func test_fuel_section_gives_capacities_for_the_gauges() -> void:
	_rt = H.make()
	var f := _ship("fuel")
	assert_float(f["antimatter_max_m3"]).is_equal_approx(3000.0, 0.01)
	assert_float(f["deuterium_main_max_m3"]).is_equal_approx(62500.0, 0.01)
	assert_float(f["deuterium_aux_max_m3"]).is_equal_approx(3616.0, 0.01)
	assert_float(f["bussard_tank_max_m3"]).is_equal_approx(600.0, 0.01)


func test_generator_state_explains_what_it_does() -> void:
	_rt = H.make()
	H.run(_rt, 10)
	assert_str(_ship("fuel")["generator_state"]).is_equal("off")
	_rt.send({"type": "antimatter_generator_set", "value": true})
	H.run(_rt, 20)
	# the core burns a little antimatter every tick, so the generator is always topping a pod up
	assert_str(_ship("fuel")["generator_state"]).is_equal("producing")
	assert_float(_ship("fuel")["generator_rate_m3h"]).is_greater(0.0)
	_rt.send({"type": "antimatter_generator_set", "value": false})
	H.run(_rt, 5)
	assert_str(_ship("fuel")["generator_state"]).is_equal("off")
	_rt.send_debug({"type": "damage", "target": "antimatter_generator", "amount": 100})
	_rt.send({"type": "antimatter_generator_set", "value": true})
	H.run(_rt, 20)
	assert_str(_ship("fuel")["generator_state"]).is_equal("no_power")


func test_bussard_state_explains_what_it_does() -> void:
	_rt = H.make()
	H.run(_rt, 10)
	assert_str(_ship("fuel")["bussard_state"]).is_equal("off")
	assert_bool(H.accepted(_rt, {"type": "bussard_set", "value": true})).is_true()
	H.run(_rt, 20)
	assert_str(_ship("fuel")["bussard_state"]).is_equal("no_speed")  # nothing to scoop at a standstill
	_rt.send({"type": "set_impulse", "value": 0.6})
	H.run(_rt, 100)
	var f := _ship("fuel")
	assert_str(f["bussard_state"]).is_equal("collecting")
	assert_float(f["bussard_rate_m3h"]).is_greater(0.0)
	assert_float(f["bussard_tank_m3"]).is_greater(0.0)


func test_bussard_tank_moves_to_the_main_tank_when_there_is_room() -> void:
	_rt = H.make()
	_rt.fuel.set_level("deuterium_tank_main", 60000.0)
	_rt.fuel.bussard_tank = 10.0
	H.run(_rt, 5)
	var f := _ship("fuel")
	assert_float(f["bussard_transfer_m3h"]).is_greater(0.0)
	assert_float(f["bussard_tank_m3"]).is_less(10.0)
	assert_float(f["deuterium_main_m3"]).is_greater(60000.0)

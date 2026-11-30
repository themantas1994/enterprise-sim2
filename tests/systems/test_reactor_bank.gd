extends GdUnitTestSuite
## Per-engine reactor state (Phase 9 K1, D-REACT-001..006, D-IMP-009, D-IMP-014): ship.reactors, group output by working
## engines, spare modules, auxiliary generators, save and load.

const H := preload("res://tests/systems/ship_helpers.gd")
const S := preload("res://tests/systems/save_helpers.gd")

const MAIN := ["impulse_main_eng_1", "impulse_main_eng_2", "impulse_main_eng_3", "impulse_main_eng_4"]

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(7)


func after_test() -> void:
	_rt.dispose()


func _re() -> Dictionary:
	return _rt.snapshot()["ship"]["reactors"]


func _cap(id: String) -> float:
	return PowerSolver.producer_capacity(_rt.sim._comps[id])


func _kill(id: String) -> void:
	assert_bool(_rt.send_debug({"type": "damage", "target": id, "amount": 100})["accepted"]).is_true()


func test_all_engines_working_gives_scale_one_and_unchanged_supply() -> void:
	H.run(_rt, 20)
	var r := _re()
	for g: String in ["impulse_main", "impulse_saucer_1", "impulse_saucer_2"]:
		assert_float(r[g]["scale"]).is_equal(1.0)
		assert_int(r[g]["working"]).is_equal(r[g]["total"])
		assert_float(_rt.scale_of(g)).is_equal(1.0)
	assert_int(r["impulse_main"]["total"]).is_equal(4)
	assert_int(r["impulse_saucer_1"]["total"]).is_equal(2)
	assert_int(r["impulse_saucer_2"]["total"]).is_equal(2)
	var sp: float = _rt.setpoints["impulse_main"]
	assert_float(_cap("impulse_main")).is_equal_approx(minf(sp, float(_rt.def("impulse_main")["max_output"])), 0.01)
	assert_float(r["impulse_main"]["rated_mw"]).is_equal(float(_rt.def("impulse_main")["rated"]))


func test_losing_one_main_engine_scales_to_75_percent() -> void:
	H.run(_rt, 20)
	var before := _cap("impulse_main")
	var p_before: float = H.comp(_rt, "impulse_main")["power"]
	_kill("impulse_main_eng_2")
	H.run(_rt, 20)
	var m: Dictionary = _re()["impulse_main"]
	assert_int(m["working"]).is_equal(3)
	assert_float(m["scale"]).is_equal(0.75)
	assert_float(_cap("impulse_main")).is_equal_approx(before * 0.75, 0.01)
	assert_float(H.comp(_rt, "impulse_main")["power"]).is_less(p_before + 0.001)
	assert_bool(m["engines"][1]["ok"]).is_false()
	assert_str(m["engines"][1]["state"]).is_equal("failed")
	assert_str(m["engines"][0]["state"]).is_equal("online")


func test_losing_all_four_main_engines_delivers_nothing() -> void:
	H.run(_rt, 10)
	for id: String in MAIN:
		_kill(id)
	H.run(_rt, 20)
	var m: Dictionary = _re()["impulse_main"]
	assert_int(m["working"]).is_equal(0)
	assert_float(m["scale"]).is_equal(0.0)
	assert_float(_cap("impulse_main")).is_equal(0.0)
	assert_float(m["output_mw"]).is_less(0.01)


func test_a_damage_control_team_repairs_an_engine() -> void:
	H.run(_rt, 10)
	_kill("impulse_main_eng_1")
	H.run(_rt, 5)
	assert_float(_re()["impulse_main"]["scale"]).is_equal(0.75)
	assert_bool(H.accepted(_rt, {"type": "assign_team", "team": "dc_team_1", "target": "impulse_main_eng_1"})).is_true()
	var n := H.run_until(_rt, func() -> bool: return H.comp(_rt, "impulse_main_eng_1")["integrity"] >= 100.0, 2500)
	assert_int(n).is_less(2500)
	H.run(_rt, 5)
	var m: Dictionary = _re()["impulse_main"]
	assert_float(m["scale"]).is_equal(1.0)
	assert_str(m["engines"][0]["state"]).is_equal("online")


func test_saucer_groups_have_two_engines_each() -> void:
	H.run(_rt, 5)
	_kill("impulse_saucer_1_eng_2")
	H.run(_rt, 5)
	var r := _re()
	assert_float(r["impulse_saucer_1"]["scale"]).is_equal(0.5)
	assert_int(r["impulse_saucer_1"]["working"]).is_equal(1)
	assert_float(r["impulse_saucer_2"]["scale"]).is_equal(1.0)
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 150)
	assert_float(_cap("impulse_saucer_1")).is_equal_approx(_cap("impulse_saucer_2") * 0.5, 0.01)


func test_cold_group_engine_states_follow_the_group() -> void:
	H.run(_rt, 3)
	var r := _re()
	assert_str(r["impulse_saucer_1"]["state"]).is_equal("cold")
	assert_str(r["impulse_saucer_1"]["engines"][0]["state"]).is_equal("cold")
	_rt.send({"type": "set_alert", "value": "yellow"})
	H.run(_rt, 3)
	assert_str(_re()["impulse_saucer_1"]["engines"][0]["state"]).is_equal("starting")
	H.run(_rt, 150)
	assert_str(_re()["impulse_saucer_1"]["engines"][0]["state"]).is_equal("standby")
	assert_str(_re()["impulse_saucer_2"]["engines"][0]["state"]).is_equal("cold")


func test_spare_modules_show_hot_standby_per_alert() -> void:
	H.run(_rt, 5)
	var states := func() -> Array: return _re()["spares"].map(func(s: Dictionary) -> String: return s["state"])
	assert_array(states.call()).is_equal(["standby", "standby", "standby", "standby"])
	_rt.send({"type": "set_alert", "value": "yellow"})
	H.run(_rt, 3)
	assert_array(states.call()).is_equal(["hot_standby", "hot_standby", "standby", "standby"])
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 3)
	assert_array(states.call()).is_equal(["hot_standby", "hot_standby", "hot_standby", "hot_standby"])
	_kill("spare_chamber_3")
	H.run(_rt, 3)
	assert_array(states.call()).is_equal(["hot_standby", "hot_standby", "failed", "hot_standby"])
	_rt.send({"type": "set_alert", "value": "green"})
	H.run(_rt, 3)
	assert_array(states.call()).is_equal(["standby", "standby", "failed", "standby"])


func test_spare_modules_supply_nothing() -> void:
	H.run(_rt, 5)
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 5)
	for i in range(1, 5):
		assert_bool(_rt.sim._comps["spare_chamber_%d" % i]["kind"] == "producer").is_false()


func test_aux_generator_states() -> void:
	H.run(_rt, 5)
	assert_str(_re()["aux"]["aux_fusion_1"]["state"]).is_equal("off")
	_rt.send_debug({"type": "damage", "target": "aux_fusion_2", "amount": 100})
	H.run(_rt, 3)
	assert_str(_re()["aux"]["aux_fusion_2"]["state"]).is_equal("failed")
	_rt.setpoints["aux_fusion_1"] = 100.0
	H.run(_rt, 10)
	var a: Dictionary = _re()["aux"]["aux_fusion_1"]
	assert_str(a["state"]).is_equal("online")
	assert_float(a["rated_mw"]).is_equal(150.0)
	_rt.setpoints["aux_fusion_1"] = 200.0
	H.run(_rt, 10)
	assert_str(_re()["aux"]["aux_fusion_1"]["state"]).is_equal("overload")


func test_snapshot_keys_and_types() -> void:
	H.run(_rt, 5)
	var r := _re()
	assert_array(r.keys()).contains_exactly(["impulse_main", "impulse_saucer_1", "impulse_saucer_2", "spares", "aux"])
	for g: String in ["impulse_main", "impulse_saucer_1", "impulse_saucer_2"]:
		var d: Dictionary = r[g]
		assert_array(d.keys()).contains_exactly(["engines", "working", "total", "scale", "state", "output_mw", "rated_mw"])
		assert_int(typeof(d["working"])).is_equal(TYPE_INT)
		assert_int(typeof(d["total"])).is_equal(TYPE_INT)
		assert_int(typeof(d["scale"])).is_equal(TYPE_FLOAT)
		assert_int(typeof(d["state"])).is_equal(TYPE_STRING)
		assert_int(typeof(d["output_mw"])).is_equal(TYPE_FLOAT)
		assert_int(typeof(d["rated_mw"])).is_equal(TYPE_FLOAT)
		assert_int(d["engines"].size()).is_equal(d["total"])
		for e: Dictionary in d["engines"]:
			assert_array(e.keys()).contains_exactly(["id", "state", "integrity", "ok"])
			assert_int(typeof(e["id"])).is_equal(TYPE_STRING)
			assert_bool(ReactorBankSystem.ENGINE_STATES.has(e["state"])).is_true()
			assert_int(typeof(e["integrity"])).is_equal(TYPE_FLOAT)
			assert_int(typeof(e["ok"])).is_equal(TYPE_BOOL)
	assert_int(r["spares"].size()).is_equal(4)
	for s: Dictionary in r["spares"]:
		assert_array(s.keys()).contains_exactly(["id", "state", "integrity"])
		assert_int(typeof(s["integrity"])).is_equal(TYPE_FLOAT)
	assert_array(r["aux"].keys()).contains_exactly(["aux_fusion_1", "aux_fusion_2"])
	for id: String in r["aux"]:
		assert_array(r["aux"][id].keys()).contains_exactly(["state", "output_mw", "rated_mw"])
		assert_int(typeof(r["aux"][id]["output_mw"])).is_equal(TYPE_FLOAT)
	assert_array(_rt.panel_components("impulse")).contains(["impulse_main_eng_4", "impulse_saucer_2_eng_2", "spare_chamber_1"])


func test_save_load_round_trip_keeps_the_section() -> void:
	H.run(_rt, 10)
	_kill("impulse_main_eng_3")
	_rt.send({"type": "set_alert", "value": "yellow"})
	H.run(_rt, 40)
	var d := _rt.save()
	var parsed: Variant = JSON.parse_string(JSON.stringify(d))
	var c := ShipRuntime.from_save(parsed)
	assert_object(c).is_not_null()
	assert_str(JSON.stringify(c.snapshot()["ship"]["reactors"])).is_equal(JSON.stringify(_re()))
	H.run(_rt, 30)
	H.run(c, 30)
	assert_str(JSON.stringify(c.snapshot()["ship"]["reactors"])).is_equal(JSON.stringify(_re()))
	c.dispose()
	assert_str(S.compare("", 8, 60, 200, true, func(raw: Dictionary) -> void: pass)).is_empty()


func test_same_seed_same_result() -> void:
	var a := H.make(11)
	var b := H.make(11)
	for rt: ShipRuntime in [a, b]:
		H.run(rt, 10)
		rt.send_debug({"type": "damage", "target": "impulse_saucer_2_eng_1", "amount": 60})
		rt.send({"type": "set_alert", "value": "red"})
		H.run(rt, 80)
	assert_str(JSON.stringify(a.snapshot()["ship"]["reactors"])).is_equal(JSON.stringify(b.snapshot()["ship"]["reactors"]))
	a.dispose()
	b.dispose()


func test_section_never_throws_on_a_fresh_ship() -> void:
	var r := H.make(3)
	var sec := r.reactor_bank.section()  # before any step
	assert_int(sec["spares"].size()).is_equal(4)
	assert_int(sec["impulse_main"]["engines"].size()).is_equal(4)
	var snap := r.snapshot()
	assert_bool(snap["ship"].has("reactors")).is_true()
	r.dispose()

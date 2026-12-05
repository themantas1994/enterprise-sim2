extends GdUnitTestSuite
## Phase 9 A3: ReactorModel (pure) from `ship.reactors`: a state table for the groups, engines, spares and auxiliary generators.

const F := preload("res://tests/ui/anim_fixtures.gd")


static func _eng(id: String, state: String, ok: bool = true) -> Dictionary:
	return {"id": id, "state": state, "integrity": 100.0 if ok else 0.0, "ok": ok}


static func _group(prefix: String, n: int, state: String, out_mw: float, rated: float, failed: Array = []) -> Dictionary:
	var engines: Array = []
	var work := 0
	for i in range(1, n + 1):
		var id := "%s_eng_%d" % [prefix, i]
		var bad := failed.has(i)
		engines.append(_eng(id, "failed" if bad else ("online" if state == "online" else state), not bad))
		if not bad:
			work += 1
	return {"engines": engines, "working": work, "total": n, "scale": float(work) / float(n), "state": state, "output_mw": out_mw, "rated_mw": rated}


static func _reactors(main: Dictionary, s1: Dictionary, s2: Dictionary, spares: String = "standby", aux1: String = "off", aux2: String = "off") -> Dictionary:
	var sp: Array = []
	for i in range(1, 5):
		sp.append({"id": "spare_chamber_%d" % i, "state": spares, "integrity": 100.0})
	return {"impulse_main": main, "impulse_saucer_1": s1, "impulse_saucer_2": s2, "spares": sp,
		"aux": {"aux_fusion_1": {"state": aux1, "output_mw": 100.0 if aux1 == "online" else 0.0, "rated_mw": 150.0},
			"aux_fusion_2": {"state": aux2, "output_mw": 0.0, "rated_mw": 150.0}}}


func _snap(r: Dictionary) -> Dictionary:
	return F.snap({"ship": {"reactors": r}})


func _default() -> Dictionary:
	return _reactors(_group("impulse_main", 4, "online", 600.0, 1200.0), _group("impulse_saucer_1", 2, "cold", 0.0, 800.0), _group("impulse_saucer_2", 2, "cold", 0.0, 800.0))


func test_idle_ship_shows_cold_saucer_groups_and_an_online_main() -> void:
	var m := ReactorModel.view(_snap(_default()))
	assert_str(m["groups"][0]["level"]).is_equal("normal")
	assert_float(m["groups"][0]["glow"]).is_equal_approx(0.5, 1e-6)
	assert_str(m["groups"][1]["level"]).is_equal("idle")
	assert_float(m["groups"][1]["glow"]).is_equal(0.0)
	assert_int(m["spares"].size()).is_equal(4)
	assert_int(m["aux"].size()).is_equal(2)
	assert_float(m["total_mw"]).is_equal_approx(600.0, 1e-6)


func test_every_engine_carries_three_chambers_that_share_its_state() -> void:
	var m := ReactorModel.view(_snap(_default()))
	var eng: Dictionary = m["groups"][0]["engines"][0]
	assert_int(eng["chambers"].size()).is_equal(3)
	for c in eng["chambers"]:
		assert_str(c).is_equal(eng["state"])
	assert_int(m["groups"][0]["engines"].size()).is_equal(4)
	assert_int(m["groups"][1]["engines"].size()).is_equal(2)


func test_group_states_map_to_levels() -> void:
	var table := [
		["cold", 0.0, "idle"], ["startup", 0.0, "idle"], ["standby", 0.0, "idle"], ["online", 800.0, "normal"],
		["online", 1300.0, "stressed"], ["overload", 1300.0, "stressed"], ["containment_failing", 500.0, "failed"], ["breach", 0.0, "lost"], ["ejected", 0.0, "lost"],
	]
	for row in table:
		var r := _default()
		r["impulse_main"] = _group("impulse_main", 4, str(row[0]), float(row[1]), 1200.0)
		var g: Dictionary = ReactorModel.view(_snap(r))["groups"][0]
		assert_str(g["level"]).override_failure_message("%s %s" % [row[0], row[1]]).is_equal(row[2])


func test_glow_follows_the_output_over_the_rating_and_caps() -> void:
	var r := _default()
	r["impulse_main"] = _group("impulse_main", 4, "online", 1500.0, 1200.0)
	var g: Dictionary = ReactorModel.view(_snap(r))["groups"][0]
	assert_float(g["glow"]).is_equal_approx(1.25, 1e-6)
	assert_bool(g["overload"]).is_true()
	r["impulse_main"] = _group("impulse_main", 4, "online", 5000.0, 1200.0)
	assert_float(ReactorModel.view(_snap(r))["groups"][0]["glow"]).is_equal(ReactorModel.GLOW_MAX)
	r["impulse_main"] = _group("impulse_main", 4, "startup", 0.0, 1200.0)
	assert_float(ReactorModel.view(_snap(r))["groups"][0]["glow"]).is_equal(ReactorModel.STARTING_GLOW)


func test_a_lost_engine_stresses_the_group_and_a_dead_group_fails() -> void:
	var r := _default()
	r["impulse_main"] = _group("impulse_main", 4, "online", 600.0, 900.0, [2])
	var g: Dictionary = ReactorModel.view(_snap(r))["groups"][0]
	assert_str(g["level"]).is_equal("stressed")
	assert_int(g["working"]).is_equal(3)
	assert_str(g["engines"][1]["state"]).is_equal("failed")
	assert_bool(g["engines"][1]["ok"]).is_false()
	r["impulse_main"] = _group("impulse_main", 4, "online", 0.0, 0.0, [1, 2, 3, 4])
	var dead: Dictionary = ReactorModel.view(_snap(r))["groups"][0]
	assert_str(dead["level"]).is_equal("failed")
	assert_float(dead["glow"]).is_equal(0.0)


func test_lost_and_failed_groups_show_no_glow() -> void:
	var r := _default()
	r["impulse_main"] = _group("impulse_main", 4, "breach", 800.0, 1200.0)
	assert_float(ReactorModel.view(_snap(r))["groups"][0]["glow"]).is_equal(0.0)


func test_engine_loss_and_repair_are_events_between_snapshots() -> void:
	var before := _default()
	var after := _default()
	after["impulse_main"] = _group("impulse_main", 4, "online", 600.0, 900.0, [3])
	var m := ReactorModel.view(_snap(after), _snap(before))
	assert_array(m["events"]["engine_lost"]).is_equal(["impulse_main_eng_3"])
	var healed := ReactorModel.view(_snap(before), _snap(after))
	assert_array(healed["events"]["engine_restored"]).is_equal(["impulse_main_eng_3"])
	assert_array(ReactorModel.view(_snap(after))["events"]["engine_lost"]).is_empty()   # no previous snapshot: no event


func test_spares_and_auxiliary_generators() -> void:
	var r := _reactors(_group("impulse_main", 4, "online", 600.0, 1200.0), _group("impulse_saucer_1", 2, "standby", 0.0, 800.0), _group("impulse_saucer_2", 2, "cold", 0.0, 800.0), "hot_standby", "online", "failed")
	var m := ReactorModel.view(_snap(r))
	assert_str(m["spares"][0]["state"]).is_equal("hot_standby")
	assert_str(m["aux"][0]["level"]).is_equal("normal")
	assert_float(m["aux"][0]["glow"]).is_greater(0.0)
	assert_str(m["aux"][1]["level"]).is_equal("failed")
	assert_str(m["groups"][1]["level"]).is_equal("idle")
	assert_float(m["groups"][1]["glow"]).is_equal(ReactorModel.STANDBY_GLOW)


func test_empty_snapshot_is_a_valid_still_picture() -> void:
	var m := ReactorModel.view({})
	assert_int(m["groups"].size()).is_equal(3)
	assert_int(m["spares"].size()).is_equal(0)
	assert_array(m["events"]["engine_lost"]).is_empty()
	assert_float(m["total_mw"]).is_equal(0.0)

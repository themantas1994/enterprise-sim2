extends GdUnitTestSuite
## ShipRuntime.save and from_save (ADR 0004 section 1): the save-load-step run equals the uninterrupted run.

const H := preload("res://tests/systems/ship_helpers.gd")
const S := preload("res://tests/systems/save_helpers.gd")


func test_plain_ship_save_load_equals_uninterrupted_run() -> void:
	assert_str(S.compare("", 3, 120, 330, false)).is_empty()


func test_plain_ship_through_json_text() -> void:
	assert_str(S.compare("", 4, 180, 330, true)).is_empty()


func test_save_is_json_safe_and_survives_a_second_round_trip() -> void:
	var rt := H.make(5)
	H.run(rt, 50)
	var d := rt.save()
	var text := JSON.stringify(d)
	var again := ShipRuntime.from_save(JSON.parse_string(text))
	assert_object(again).is_not_null()
	assert_str(JSON.stringify(again.save())).is_equal(text)
	rt.dispose()
	again.dispose()


func test_malformed_saves_return_null() -> void:
	var rt := H.make(6)
	H.run(rt, 10)
	var good := rt.save()
	var bad: Array = []
	bad.append({})
	var v := good.duplicate(true)
	v["version"] = 2
	bad.append(v)
	v = good.duplicate(true)
	v["ship_id"] = "NCC-1701-X"
	bad.append(v)
	v = good.duplicate(true)
	v["kind"] = "sim"
	bad.append(v)
	v = good.duplicate(true)
	v["seed"] = "abc"
	bad.append(v)
	v = good.duplicate(true)
	v["tick"] = -3
	bad.append(v)
	v = good.duplicate(true)
	v["tick"] = 11  # disagrees with the core
	bad.append(v)
	v = good.duplicate(true)
	v["state"] = 12
	bad.append(v)
	v = good.duplicate(true)
	v["state"] = "not base64 !!"
	bad.append(v)
	v = good.duplicate(true)
	v["sim"] = {"version": 1}
	bad.append(v)
	v = good.duplicate(true)
	v["state"] = Marshalls.raw_to_base64(var_to_bytes({"systems": 1}))
	bad.append(v)
	# a system block with a wrong type
	var st: Dictionary = bytes_to_var(Marshalls.base64_to_raw(good["state"]))
	st["systems"]["WarpCoreSystem"]["ratio"] = "x"
	v = good.duplicate(true)
	v["state"] = Marshalls.raw_to_base64(var_to_bytes(st))
	bad.append(v)
	st = bytes_to_var(Marshalls.base64_to_raw(good["state"]))
	st["scenario"] = {"id": "no_such_scenario", "vars": {}}
	v = good.duplicate(true)
	v["state"] = Marshalls.raw_to_base64(var_to_bytes(st))
	bad.append(v)
	for i in bad.size():
		assert_object(ShipRuntime.from_save(bad[i])).override_failure_message("bad save %d loaded" % i).is_null()
	assert_object(ShipRuntime.from_save(good)).is_not_null()
	rt.dispose()


func test_a_failed_load_touches_no_running_runtime() -> void:
	var rt := H.make(7)
	H.run(rt, 30)
	var before := rt.snapshot()
	var d := rt.save()
	d["version"] = 99
	assert_object(ShipRuntime.from_save(d)).is_null()
	assert_bool(rt.snapshot() == before).is_true()
	H.run(rt, 5)
	assert_int(rt.tick).is_equal(35)
	rt.dispose()


func test_save_while_destroyed() -> void:
	var rt := H.make(8)
	H.run(rt, 10)
	rt.destroy_ship("test")
	H.run(rt, 3)
	var loaded := ShipRuntime.from_save(JSON.parse_string(JSON.stringify(rt.save())))
	assert_object(loaded).is_not_null()
	assert_bool(loaded.snapshot()["ship"]["destroyed"]).is_true()
	assert_str(loaded.snapshot()["ship"]["destroyed_reason"]).is_equal("test")
	assert_bool(loaded.snapshot() == rt.snapshot()).is_true()
	rt.dispose()
	loaded.dispose()


func test_wrong_ship_data_is_refused() -> void:
	var rt := H.make(9)
	var d := rt.save()
	var other := ShipData.read_file(H.SHIP)
	other["registry"] = "NCC-0000"
	assert_object(ShipRuntime.from_save(d, other)).is_null()
	rt.dispose()


func test_free_play_save_load_equals_uninterrupted_run() -> void:
	var tweak := func(raw: Dictionary) -> void: raw["systems"]["free_play"]["grace_ticks"]["value"] = 60
	assert_str(S.compare("free_play", 11, 200, 360, true, tweak)).is_empty()
	assert_str(S.compare("free_play", 12, 90, 360, false, tweak)).is_empty()


# ---- hostile saves (review round C): each must return null, with a reason, and leave a running game alone ------------

func _mutated(good: Dictionary, edit: Callable) -> Dictionary:
	var st: Dictionary = bytes_to_var(Marshalls.base64_to_raw(good["state"]))
	edit.call(st)
	var v := good.duplicate(true)
	v["state"] = Marshalls.raw_to_base64(var_to_bytes(st))
	return v


func test_hostile_nested_shapes_nan_and_types_are_refused() -> void:
	var rt := H.make(41)
	rt.send({"type": "assign_team", "team": "dc_team_1", "target": "coolant_core"})
	rt.send_debug({"type": "damage", "target": "coolant_core", "amount": 30.0})
	rt.send({"type": "diag_run", "level": 1, "target": "sif_grid"})
	H.run(rt, 20)
	var before := rt.snapshot()
	var good := rt.save()
	assert_object(ShipRuntime.from_save(good)).is_not_null()
	var edits := {
		"launchers not a map of maps": func(st: Dictionary) -> void: st["systems"]["WeaponsSystem"]["launchers"] = {"fwd": 5, "aft": 5, "saucer": 5},
		"launchers keys": func(st: Dictionary) -> void: st["systems"]["WeaponsSystem"]["launchers"] = {"x": {}},
		"nan in a float var": func(st: Dictionary) -> void: st["systems"]["WarpCoreSystem"]["ratio"] = NAN,
		"inf in a nested dict": func(st: Dictionary) -> void: st["systems"]["CoolantSystem"]["level"]["coolant_core"] = INF,
		"task with a wrong team": func(st: Dictionary) -> void: st["systems"]["DamageControlSystem"]["tasks"] = {"bob": {"target": "x", "left": 1, "total": 2}},
		"task with a wrong shape": func(st: Dictionary) -> void: st["systems"]["DamageControlSystem"]["tasks"] = {"dc_team_1": 7},
		"task with an unknown target": func(st: Dictionary) -> void: st["systems"]["DamageControlSystem"]["tasks"] = {"dc_team_1": {"target": "nope", "left": 1, "total": 2}},
		"diagnostic with a wrong shape": func(st: Dictionary) -> void: st["systems"]["ComputerSystem"]["running"] = {"level": "x"},
		"latent fault with a wrong shape": func(st: Dictionary) -> void: st["systems"]["ComputerSystem"]["latent"] = [5],
		"free-play fault with a wrong family": func(st: Dictionary) -> void: st["systems"]["FreePlaySystem"]["faults"] = [{"id": "a", "family": "zz", "target": "port", "raised_tick": 1, "warned_tick": 1, "resolved": false, "applied": false, "escalated": false, "due": 1}],
		"free-play fault with a wrong shape": func(st: Dictionary) -> void: st["systems"]["FreePlaySystem"]["faults"] = ["x"],
		"seat flags": func(st: Dictionary) -> void: st["systems"]["SeparationSystem"]["seat_failed"] = [true],
		"officer list": func(st: Dictionary) -> void: st["systems"]["WeaponsSystem"]["unavailable"] = [5],
		"setpoint of an unknown id": func(st: Dictionary) -> void: st["setpoints"]["nope"] = 1.0,
		"setpoint that is not a number": func(st: Dictionary) -> void: st["setpoints"]["warp_core"] = "x",
		"setpoint that is NaN": func(st: Dictionary) -> void: st["setpoints"]["warp_core"] = NAN,
		"scales that is not a map": func(st: Dictionary) -> void: st["scales"] = {"warp_core": 3},
		"log entry that is not a map": func(st: Dictionary) -> void: st["log_entries"] = [4],
		"ship event without a type": func(st: Dictionary) -> void: st["ship_events"] = [{"tick": 1}],
		"missing tunes with a number": func(st: Dictionary) -> void: st["missing_tunes"] = [3],
		"a system block missing": func(st: Dictionary) -> void: st["systems"].erase("NacelleSystem"),
		"a variable missing": func(st: Dictionary) -> void: st["systems"]["NacelleSystem"].erase("shape"),
		"an extra variable": func(st: Dictionary) -> void: st["systems"]["NacelleSystem"]["extra"] = 1,
	}
	for name: String in edits:
		var bad := _mutated(good, edits[name])
		assert_object(ShipRuntime.from_save(bad)).override_failure_message("hostile save loaded: " + name).is_null()
		assert_str(ShipRuntime.load_error).override_failure_message("no reason for: " + name).is_not_empty()
	assert_bool(rt.snapshot() == before).is_true()
	H.run(rt, 3)
	assert_int(rt.tick).is_equal(23)
	rt.dispose()


func test_header_types_ship_data_and_the_reason_text() -> void:
	var rt := H.make(42)
	H.run(rt, 5)
	var good := rt.save()
	for bad_kind: Variant in [5, ["ship_runtime"], null, {}]:
		var v := good.duplicate(true)
		v["kind"] = bad_kind
		assert_object(ShipRuntime.from_save(v)).is_null()
	var v2 := good.duplicate(true)
	v2["version"] = 7
	assert_object(ShipRuntime.from_save(v2)).is_null()
	assert_str(ShipRuntime.load_error).contains("another version")
	v2 = good.duplicate(true)
	v2["state"] = "AAAA"
	assert_object(ShipRuntime.from_save(v2)).is_null()
	assert_str(ShipRuntime.load_error).contains("damaged")
	v2 = good.duplicate(true)
	v2["ship_id"] = "NCC-0"
	assert_object(ShipRuntime.from_save(v2)).is_null()
	assert_str(ShipRuntime.load_error).contains("another ship")
	# the same ship id with edited ship data (a tuning value) is a different game
	var other := ShipData.read_file(H.SHIP)
	other["systems"]["free_play"]["mean_gap"]["value"] = 1234
	assert_object(ShipRuntime.from_save(good, other)).is_null()
	assert_str(ShipRuntime.load_error).contains("ship data changed")
	assert_object(ShipRuntime.from_save(good)).is_not_null()
	assert_str(ShipRuntime.load_error).is_empty()
	rt.dispose()

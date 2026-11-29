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

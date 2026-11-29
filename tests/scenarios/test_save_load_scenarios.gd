extends GdUnitTestSuite
## Save at tick N, load, step M: the nine scenarios equal their uninterrupted runs (ADR 0004), also through JSON text.

const S := preload("res://tests/systems/save_helpers.gd")
const H := preload("res://tests/systems/ship_helpers.gd")


func test_every_scenario_survives_save_and_load() -> void:
	for id: String in ScenarioRegistry.ids():
		assert_str(S.compare(id, 21, 150, 330, id.length() % 2 == 0)).override_failure_message(id).is_empty()


func test_save_after_the_scenario_has_ended() -> void:
	var rt := H.make(22)
	assert_bool(rt.start_scenario("core_breach")).is_true()
	var guard := 0
	while rt.snapshot()["ship"]["scenario"]["status"] == "running" and guard < 9000:
		rt.step()
		guard += 1
	var sc: Dictionary = rt.snapshot()["ship"]["scenario"]
	assert_str(sc["status"]).is_not_equal("running")
	var loaded := ShipRuntime.from_save(JSON.parse_string(JSON.stringify(rt.save())))
	assert_object(loaded).is_not_null()
	assert_bool(loaded.snapshot() == rt.snapshot()).is_true()
	H.run(rt, 40)
	H.run(loaded, 40)
	assert_bool(loaded.snapshot() == rt.snapshot()).is_true()
	assert_str(loaded.snapshot()["ship"]["scenario"]["status"]).is_equal(sc["status"])
	rt.dispose()
	loaded.dispose()

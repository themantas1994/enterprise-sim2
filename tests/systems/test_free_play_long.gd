extends GdUnitTestSuite
## Survivability over one simulated hour per seed (ADR 0004 section 2 (c)): the scripted player never loses the ship.
## One test case per seed (each takes about 2.5 minutes). Seeds 104 and 105 are in test_free_play_long_b.gd so the two halves run in separate CI shards.

const P := preload("res://tests/systems/free_play_player.gd")


func _hour(seed_value: int) -> void:
	var r := P.play(seed_value, 36000)
	assert_bool(r["destroyed"]).override_failure_message("seed %d destroyed: %s" % [seed_value, r["reason"]]).is_false()
	assert_int(r["ticks"]).is_equal(36000)
	assert_int(r["faults"].size()).is_greater(1)
	for f: Dictionary in r["faults"]:
		if f["raised"] >= 0:
			assert_int(f["raised"] - f["warned"]).is_equal(f["lead"])


func test_seed_101(timeout := 600000) -> void:
	_hour(101)


func test_seed_102(timeout := 600000) -> void:
	_hour(102)


func test_seed_103(timeout := 600000) -> void:
	_hour(103)


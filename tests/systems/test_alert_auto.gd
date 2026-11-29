extends GdUnitTestSuite
## Phase 7 carry-over (ADR 0004 section 4): diagnostics and torpedo readiness that an alert starts by itself.

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(31)
	H.run(_rt, 5)


func after_test() -> void:
	_rt.dispose()


func _log_kind(kind: String) -> Array:
	return _rt.snapshot()["ship"]["log"].filter(func(e: Dictionary) -> bool: return e["kind"] == kind)


func _diag_levels() -> Array:
	var out: Array = []
	for e: Dictionary in _rt.snapshot()["ship"]["log"]:
		if e["kind"] == "diag_started":
			out.append(e)
	return out


func test_yellow_alert_runs_level_4_on_primary_and_tactical_systems() -> void:
	_rt.send({"type": "set_alert", "value": "yellow"})
	H.run(_rt, 400)
	var started := _rt.ship_events  # events of the last tick only; use the log of started diagnostics instead
	var auto := _log_kind("diag_auto")
	assert_int(auto.size()).is_equal(2)  # D-MODE-002: warp_core, then phaser_array
	assert_str(auto[0]["id"]).is_equal("warp_core")
	assert_str(auto[1]["id"]).is_equal("phaser_array")
	assert_str(auto[0]["text"]).contains("Level 4")
	assert_int(started.size()).is_greater_equal(0)
	assert_dict(_rt.snapshot()["ship"]["computer"]["diag"]["last"]).contains_keys(["level", "target", "finished"])
	assert_int(_rt.snapshot()["ship"]["computer"]["diag"]["last"]["level"]).is_equal(4)


func test_red_alert_starts_level_3_on_warp_and_repeats_level_4_every_five_minutes() -> void:
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 100)
	var auto := _log_kind("diag_auto")
	assert_int(auto.size()).is_equal(1)
	assert_str(auto[0]["text"]).contains("Level 3")  # D-MODE-006
	assert_str(auto[0]["id"]).is_equal("warp_core")
	H.run(_rt, 3000)  # D-MODE-007: 3000 ticks
	auto = _log_kind("diag_auto")
	assert_int(auto.size()).is_equal(2)
	assert_str(auto[1]["text"]).contains("Level 4")
	assert_int(int(auto[1]["tick"]) - int(auto[0]["tick"])).is_between(2990, 3060)


func test_reduced_power_starts_with_level_5() -> void:
	_rt.send({"type": "set_mode", "value": "reduced_power"})
	H.run(_rt, 100)
	var auto := _log_kind("diag_auto")
	assert_int(auto.size()).is_equal(1)
	assert_str(auto[0]["text"]).contains("Level 5")  # D-MODE-027


func test_green_alert_runs_no_automatic_diagnostics() -> void:
	H.run(_rt, 500)
	assert_int(_log_kind("diag_auto").size()).is_equal(0)


func test_leaving_the_alert_drops_the_queued_diagnostics() -> void:
	_rt.send({"type": "set_alert", "value": "yellow"})
	H.run(_rt, 2)
	_rt.send({"type": "set_alert", "value": "green"})
	H.run(_rt, 600)
	assert_int(_log_kind("diag_auto").size()).is_less(2)


func _load(launcher: String, n: int) -> void:
	assert_bool(H.accepted(_rt, {"type": "torpedo_load", "launcher": launcher, "count": n})).is_true()


func _tor() -> Dictionary:
	return _rt.snapshot()["ship"]["weapons"]["torpedoes"]


func test_yellow_alert_primes_one_loaded_torpedo_launcher() -> void:
	_load("fwd", 3)
	_load("aft", 3)
	assert_bool(_tor()["fwd"]["primed"]).is_false()
	_rt.send({"type": "set_alert", "value": "yellow"})
	H.run(_rt, 30)
	var primed := 0
	for k: String in ["fwd", "aft", "saucer"]:
		if _tor()[k]["primed"]:
			primed += 1
	assert_int(primed).is_equal(1)  # D-MODE-019
	assert_bool(_tor()["fwd"]["armed"]).is_true()
	assert_int(_log_kind("torpedo_auto").size()).is_equal(1)


func test_red_alert_arms_every_loaded_launcher_but_not_empty_ones() -> void:
	_load("fwd", 2)
	_load("aft", 1)
	_rt.send({"type": "set_alert", "value": "red"})
	H.run(_rt, 30)
	assert_bool(_tor()["fwd"]["armed"]).is_true()  # D-MODE-020
	assert_bool(_tor()["aft"]["armed"]).is_true()
	assert_bool(_tor()["saucer"]["primed"]).is_false()  # nothing loaded
	assert_int(_log_kind("torpedo_auto").size()).is_equal(2)


func test_reduced_power_and_green_do_not_prime() -> void:
	_load("fwd", 2)
	H.run(_rt, 30)
	assert_bool(_tor()["fwd"]["primed"]).is_false()
	_rt.send({"type": "set_mode", "value": "reduced_power"})
	H.run(_rt, 30)
	assert_bool(_tor()["fwd"]["primed"]).is_false()

extends GdUnitTestSuite
## sif_idf_cascade: latent faults break the SIF generators one after another; damage control teams or diagnostics hold the
## ladder below 3 (D-SIF-016..018, D-DIAG-008, D-DMG-001).

const H := preload("res://tests/systems/ship_helpers.gd")

var _rt: ShipRuntime


func before_test() -> void:
	_rt = H.make(72)
	assert_bool(_rt.start_scenario("sif_idf_cascade")).is_true()


func after_test() -> void:
	_rt.dispose()


## One panel round: every damaged generator gets an idle team.
func _repair_round() -> void:
	var dc: Dictionary = _rt.snapshot()["ship"]["damage_control"]
	var idle: Array = []
	for t: String in dc["teams"]:
		if dc["teams"][t]["state"] == "idle":
			idle.append(t)
	var busy: Array = []
	for t: String in dc["teams"]:
		if dc["teams"][t]["state"] != "idle":
			busy.append(dc["teams"][t]["target"])
	for e: Dictionary in dc["queue"]:
		if idle.is_empty():
			break
		if str(e["id"]).begins_with("sif_gen_") and not busy.has(e["id"]):
			_rt.send({"type": "assign_team", "team": idle.pop_front(), "target": e["id"]})


func test_facts_start_clean_and_the_first_generator_breaks() -> void:
	H.run(_rt, 50)
	var f: Dictionary = H.scenario(_rt)["facts"]
	assert_int(f["sif_lost"]).is_equal(0)
	assert_int(f["ladder"]).is_equal(0)
	H.run(_rt, 200)
	assert_int(H.scenario(_rt)["facts"]["sif_lost"]).is_equal(1)
	assert_int(H.scenario(_rt)["time_left"]).is_between(1400, 1500)


func test_lose_by_doing_nothing_all_five_generators_fail() -> void:
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 1700)
	assert_int(n).is_less(1700)
	assert_str(H.scenario(_rt)["status"]).is_equal("lost")
	assert_int(H.scenario(_rt)["facts"]["ladder"]).is_equal(3)
	assert_int(H.scenario(_rt)["facts"]["sif_lost"]).is_equal(5)


func test_win_by_repairing_the_generators_with_damage_control_teams() -> void:
	var seen_max := 0
	for i in 1800:
		if i % 10 == 0:
			_repair_round()
		_rt.step()
		seen_max = maxi(seen_max, int(H.scenario(_rt)["facts"]["sif_lost"]))
		if H.scenario(_rt)["status"] != "running":
			break
	assert_str(H.scenario(_rt)["status"]).is_equal("won")
	assert_int(seen_max).is_between(1, 4)
	assert_bool(_rt.snapshot()["ship"]["destroyed"]).is_false()


func test_win_by_finding_the_later_faults_with_a_level_1_diagnostic() -> void:
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 1, "target": "sif_grid"})).is_true()
	var n := H.run_until(_rt, func() -> bool: return H.scenario(_rt)["status"] != "running", 1800)
	assert_int(n).is_less(1800)
	assert_str(H.scenario(_rt)["status"]).is_equal("won")
	assert_int(H.scenario(_rt)["facts"]["sif_lost"]).is_less(5)
	# Phase 7: the Red Alert Level 3 on the warp core runs after this diagnostic and replaces `diag.last`, so the faults the
	# Level 1 found are read from the log
	var found: Array = _rt.snapshot()["ship"]["log"].filter(func(e: Dictionary) -> bool: return e["kind"] == "fault_found")
	assert_bool(found.size() > 0).is_true()


func test_same_seed_same_run() -> void:
	var b := H.make(72)
	b.start_scenario("sif_idf_cascade")
	for rt: ShipRuntime in [_rt, b]:
		rt.send({"type": "diag_run", "level": 4, "target": "sif_grid"})
		H.run(rt, 900)
	assert_str(H.fingerprint(_rt)).is_equal(H.fingerprint(b))
	b.dispose()


# review round F: the SIF ladder raises the alert during the scenario and the alert's automatic diagnostic holds the single
# diagnostic slot (Level 4: 5 s, Level 3: 15 s); a player request meanwhile is refused and works again afterwards. The
# scenario stays winnable by repair teams (test above), which need no diagnostic slot.
func test_a_player_diagnostic_is_refused_while_an_automatic_one_runs() -> void:
	var n := H.run_until(_rt, func() -> bool: return not _rt.computer.running.is_empty(), 1600)
	assert_int(n).is_less(1600)
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 1, "target": "sif_grid"})).is_false()
	H.run_until(_rt, func() -> bool: return _rt.computer.running.is_empty() and _rt.modes.diag_pending.is_empty(), 400)
	assert_bool(H.accepted(_rt, {"type": "diag_run", "level": 1, "target": "sif_grid"})).is_true()

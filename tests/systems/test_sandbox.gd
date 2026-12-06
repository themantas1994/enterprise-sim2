extends GdUnitTestSuite
## Phase 10 sandbox, sim side (ADR 0009): starting configurations, fault modes, manual faults, save compatibility and
## determinism. Everything goes through ShipRuntime.send, as a player would.

const H := preload("res://tests/systems/ship_helpers.gd")
const SH := preload("res://tests/systems/save_helpers.gd")


static func fast(raw: Dictionary) -> void:   # short pacing so a seeded fault arrives within a few thousand ticks
	var t: Dictionary = raw["systems"]["free_play"]
	t["grace_ticks"]["value"] = 100
	t["mean_gap"]["value"] = 400
	t["min_gap"]["value"] = 300


func _inject(rt: ShipRuntime, kind: String, target: String) -> Dictionary:
	return rt.send({"type": "sandbox_fault", "kind": kind, "target": target})


func test_default_start_is_unchanged_by_the_new_options() -> void:
	var a := H.make(5)
	var b := H.make(5)
	assert_bool(a.start_free_play(5)).is_true()
	assert_bool(b.start_free_play(5, "cruise", "seeded")).is_true()
	H.run(a, 400)
	H.run(b, 400)
	assert_dict(a.snapshot()).is_equal(b.snapshot())
	assert_str(a.snapshot()["ship"]["freeplay"]["mode"]).is_equal("seeded")
	assert_str(a.snapshot()["ship"]["freeplay"]["config"]).is_equal("cruise")


func test_unknown_options_start_nothing() -> void:
	var rt := H.make(1)
	rt.start_free_play(1)
	H.run(rt, 30)
	assert_bool(rt.start_free_play(1, "nope", "seeded")).is_false()
	assert_bool(rt.start_free_play(1, "cruise", "nope")).is_false()
	assert_int(rt.tick).is_equal(30)   # untouched


func test_cold_start_configuration_is_the_dark_ship_without_a_scenario() -> void:
	var rt := H.make(3)
	assert_bool(rt.start_free_play(3, "cold_aux", "quiet")).is_true()
	H.run(rt, 50)
	var s := rt.snapshot()
	assert_str(s["components"]["warp_core"]["state"]).is_equal("cold")
	assert_str(s["components"]["aux_fusion_1"]["state"]).is_equal("online")
	assert_dict(s["ship"]["scenario"]).is_empty()   # no objectives, no timer, no way to lose by the clock
	assert_float(rt.fuel.levels[FuelSystem.AUX_TANK]).is_greater(0.0)   # the auxiliary deuterium supply of the cold-start scenario
	# the ordinary start-up procedure works on it: the three steps bring the core online
	assert_bool(rt.send({"type": "reactor_start", "target": "warp_core"}).get("accepted", false)).is_true()


func test_warp_ready_configuration_reaches_stable_warp_with_station_commands() -> void:
	var rt := H.make(4)
	rt.start_free_play(4, "warp_ready", "quiet")
	assert_str(rt.warp.core_mode).is_equal("warp")
	assert_bool(rt.send({"type": "set_warp", "value": 5.0}).get("accepted", false)).is_true()
	H.run(rt, 800)
	var s := rt.snapshot()
	assert_float(s["ship"]["propulsion"]["warp"]).is_equal(5.0)
	assert_bool(rt.destroyed).is_false()
	assert_str(s["components"]["warp_core"]["state"]).is_equal("online")


func test_quiet_seeded_and_manual_behave_as_labelled() -> void:
	var counts := {}
	for mode: String in ["quiet", "seeded", "manual"]:
		var rt := H.make(11, fast)
		rt.start_free_play(11, "cruise", mode)
		H.run(rt, 4000)
		counts[mode] = int(rt.snapshot()["ship"]["freeplay"]["faults_raised"])
		rt.dispose()
	assert_int(counts["quiet"]).is_equal(0)
	assert_int(counts["manual"]).is_equal(0)
	assert_int(counts["seeded"]).is_greater(0)


func test_manual_faults_use_the_ordinary_mechanics() -> void:
	var rt := H.make(2)
	rt.start_free_play(2, "warp_ready", "manual")
	H.run(rt, 20)
	var before: Dictionary = rt.snapshot()["components"]
	# a cut conduit: destroyed and carrying nothing, like any other damage of 100
	assert_bool(_inject(rt, "eps_conduit_cut", "eps_trunk_a")["accepted"]).is_true()
	# a coolant leak: the free-play leak damage on the core loop
	assert_bool(_inject(rt, "coolant_leak", "coolant_core")["accepted"]).is_true()
	# an injector fault: coil heat at the free-play rate on that nacelle only
	assert_bool(_inject(rt, "nacelle_injector", "port")["accepted"]).is_true()
	H.run(rt, 10)
	var s := rt.snapshot()
	assert_str(s["components"]["eps_trunk_a"]["state"]).is_equal("cut")
	assert_float(s["components"]["eps_trunk_a"]["power"]).is_equal(0.0)
	assert_float(s["components"]["coolant_core"]["integrity"]).is_equal(float(before["coolant_core"]["integrity"]) - float(rt.tune("free_play", "leak_damage")))
	assert_float(rt.nacelles.fault_rate["port"]).is_equal(float(rt.tune("free_play", "inj_rate")))
	assert_float(rt.nacelles.fault_rate["stbd"]).is_equal(0.0)
	var fam := []
	for f: Dictionary in s["ship"]["freeplay"]["active_faults"]:
		fam.append(f["family"])
	assert_array(fam).contains_exactly(["eps_conduit_cut", "coolant_leak", "nacelle_injector"])
	# the grid reroutes: the cross link picks up the load of the cut trunk and no consumer goes dark
	assert_float(s["components"]["eps_cross_link"]["power"]).is_greater(0.0)


func test_a_cut_conduit_is_repaired_and_the_fault_resolves() -> void:
	var rt := H.make(2)
	rt.start_free_play(2, "warp_ready", "manual")
	H.run(rt, 20)
	_inject(rt, "eps_conduit_cut", "eps_trunk_a")
	H.run(rt, 5)
	assert_bool(rt.send({"type": "assign_team", "team": "dc_team_1", "target": "eps_trunk_a"}).get("accepted", false)).is_true()
	var left := H.run_until(rt, func() -> bool: return rt.snapshot()["ship"]["freeplay"]["active_faults"][0]["resolved"], 6000)
	assert_int(left).is_less(6000)
	assert_float(H.comp(rt, "eps_trunk_a")["integrity"]).is_equal(100.0)


func test_refusals_carry_a_reason() -> void:
	var rt := H.make(2)
	assert_str(_inject(rt, "coolant_leak", "coolant_core")["reason"]).contains("free play is not running")   # before free play
	rt.start_free_play(2, "cold_aux", "manual")
	H.run(rt, 5)
	assert_str(_inject(rt, "coolant_leak", "coolant_core")["reason"]).contains("warp core online")   # cold core: no leak to raise
	assert_str(_inject(rt, "eps_conduit_cut", "warp_core")["reason"]).contains("not an intact EPS conduit")
	assert_str(_inject(rt, "bogus", "port")["reason"]).contains("kind must be one of")
	assert_bool(rt.send({"type": "sandbox_fault", "kind": "nacelle_injector"})["accepted"]).is_false()   # no target
	rt.start_free_play(2, "cruise", "quiet")
	assert_str(_inject(rt, "nacelle_injector", "port")["reason"]).contains("quiet operation")
	assert_bool(rt.send({"type": "sandbox_fault_mode", "value": "manual"})["accepted"]).is_true()
	assert_bool(_inject(rt, "nacelle_injector", "port")["accepted"]).is_true()
	assert_str(_inject(rt, "nacelle_injector", "port")["reason"]).contains("already raised")   # the same fault twice in one tick
	H.run(rt, 3)
	assert_str(_inject(rt, "nacelle_injector", "port")["reason"]).contains("already raised")   # and while it is unresolved
	assert_bool(rt.send({"type": "sandbox_fault_mode", "value": "loud"})["accepted"]).is_false()


func test_the_seeded_sequence_is_not_shifted_by_manual_faults() -> void:
	var a := H.make(21, fast)
	var b := H.make(21, fast)
	a.start_free_play(21)
	b.start_free_play(21)
	H.run(b, 50)
	_inject(b, "eps_conduit_cut", "eps_trunk_a")   # a manual fault draws nothing from the free-play generator
	H.run(a, 50)
	assert_int(a.free_play.fp_state).is_equal(b.free_play.fp_state)


func test_a_save_from_before_phase_10_still_loads() -> void:
	var rt := H.make(8)
	rt.start_free_play(8)
	H.run(rt, 100)
	var d := rt.save()
	var state: Dictionary = bytes_to_var(Marshalls.base64_to_raw(d["state"]))
	for k: String in ["fault_mode", "start_config"]:
		assert_bool((state["systems"]["FreePlaySystem"] as Dictionary).erase(k)).is_true()   # the old format has neither
	d["state"] = Marshalls.raw_to_base64(var_to_bytes(state))
	var loaded := ShipRuntime.from_save(JSON.parse_string(JSON.stringify(d)) as Dictionary)
	assert_object(loaded).is_not_null()
	assert_str(loaded.snapshot()["ship"]["freeplay"]["mode"]).is_equal("seeded")
	assert_str(loaded.snapshot()["ship"]["freeplay"]["config"]).is_equal("cruise")
	H.run(loaded, 50)
	H.run(rt, 50)
	assert_dict(loaded.snapshot()).is_equal(rt.snapshot())


func test_save_and_load_in_the_middle_of_an_experiment_is_exact() -> void:
	var log := {
		30: [{"type": "set_warp", "value": 4.0}],
		120: [{"type": "sandbox_fault", "kind": "eps_conduit_cut", "target": "eps_trunk_b"}],
		170: [{"type": "sandbox_fault", "kind": "nacelle_injector", "target": "stbd"}],
		260: [{"type": "assign_team", "team": "dc_team_1", "target": "eps_trunk_b"}],
	}
	for cfg: String in ["warp_ready", "cruise"]:
		var a := H.make(31)
		var b := H.make(31)
		a.start_free_play(31, cfg, "manual")
		b.start_free_play(31, cfg, "manual")
		var oa: Array = []
		var ob: Array = []
		SH.advance(a, 0, 400, log, oa)
		SH.advance(b, 0, 200, log, ob)
		var d: Dictionary = JSON.parse_string(JSON.stringify(b.save()))   # through JSON text, like a save slot
		var c := ShipRuntime.from_save(d)
		assert_object(c).is_not_null()
		SH.advance(c, 200, 400, log, ob)
		assert_dict(ob[ob.size() - 1]).is_equal(oa[oa.size() - 1])
		assert_dict(c.snapshot()["ship"]["freeplay"]).is_equal(a.snapshot()["ship"]["freeplay"])


func test_the_same_commands_at_the_same_ticks_give_the_same_ship() -> void:
	var log := {40: [{"type": "set_warp", "value": 3.0}], 100: [{"type": "sandbox_fault", "kind": "coolant_leak", "target": "coolant_core"}]}
	var a := H.make(9)
	var b := H.make(9)
	a.start_free_play(9, "warp_ready", "manual")
	b.start_free_play(9, "warp_ready", "manual")
	var oa: Array = []
	var ob: Array = []
	SH.advance(a, 0, 300, log, oa)
	SH.advance(b, 0, 300, log, ob)
	assert_dict(oa[oa.size() - 1]).is_equal(ob[ob.size() - 1])

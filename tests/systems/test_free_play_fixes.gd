extends GdUnitTestSuite
## Free-play fixes of the Phase 7 review round (A and B): coolant answer, reserve, cancelled faults, lost nacelle.

const H := preload("res://tests/systems/ship_helpers.gd")
const P := preload("res://tests/systems/free_play_player.gd")


func _flying(seed_value: int = 1, tweak: Callable = Callable()) -> Array:
	var rt := H.make(seed_value, tweak)
	rt.start_free_play(seed_value)
	rt.free_play.next_fault_ticks = 1000000
	var pl := P.new()
	for i in 100:
		if i % 5 == 0:
			pl.act(rt)
		rt.step()
	return [rt, pl]


func _fault(rt: ShipRuntime, id: String) -> Dictionary:
	for f: Dictionary in rt.snapshot()["ship"]["freeplay"]["active_faults"]:
		if f["id"] == id:
			return f
	return {}


func test_isolating_the_core_loop_overheats_the_core_so_the_answer_is_team_and_refill() -> void:
	var fp := _flying()
	var rt: ShipRuntime = fp[0]
	var pl: P = fp[1]
	pl.isolate_first = true
	pl.delay = 0
	rt.free_play.raise_fault("coolant_leak", "coolant_core")
	var peak := 0.0
	var ticks_over := -1
	for i in 900:
		if i % 5 == 0:
			pl.act(rt)
		rt.step()
		var t := float(rt.comp("warp_core")["temp"])
		if t > peak:
			peak = t
		if ticks_over < 0 and t > 150.0:
			ticks_over = i
	# measured: the isolated loop gives no cooling flow, the core passes its 150 overload temperature within a minute
	assert_float(peak).is_greater(150.0)
	assert_int(ticks_over).is_between(300, 600)  # the effect comes 300 ticks after the warning
	assert_bool(rt.snapshot()["ship"]["freeplay"]["active_faults"][0]["resolved"]).is_false()
	rt.dispose()


func test_documented_answer_resolves_and_needs_the_loop_not_isolated() -> void:
	var fp := _flying()
	var rt: ShipRuntime = fp[0]
	var pl: P = fp[1]
	rt.free_play.raise_fault("coolant_leak", "coolant_core")
	for i in 1500:
		if i % 5 == 0:
			pl.act(rt)
		rt.step()
	assert_bool(_fault(rt, "fp_001")["resolved"]).is_true()
	assert_bool(rt.snapshot()["ship"]["coolant"]["coolant_core"]["isolated"]).is_false()
	assert_float(float(rt.comp("warp_core")["temp"])).is_less(150.0)
	rt.dispose()


func test_an_isolated_loop_never_counts_as_resolved() -> void:
	var fp := _flying()
	var rt: ShipRuntime = fp[0]
	rt.free_play.raise_fault("coolant_leak", "coolant_core")
	H.run(rt, 305)
	rt.send({"type": "assign_team", "team": "dc_team_1", "target": "coolant_core"})
	rt.send({"type": "coolant_isolate", "target": "coolant_core", "value": true})
	H.run(rt, 40)
	rt.send({"type": "set_alert", "value": "green"})
	H.run(rt, 800)
	assert_float(float(rt.comp("coolant_core")["integrity"])).is_equal(100.0)
	assert_bool(_fault(rt, "fp_001")["resolved"]).is_false()  # repaired, but still isolated
	rt.send({"type": "coolant_isolate", "target": "coolant_core", "value": false})
	rt.send({"type": "coolant_refill", "target": "coolant_core", "value": true})
	H.run(rt, 400)
	assert_bool(_fault(rt, "fp_001")["resolved"]).is_true()
	rt.dispose()


func test_a_late_leak_can_be_refilled_after_the_reserve_was_spent() -> void:
	var fp := _flying()
	var rt: ShipRuntime = fp[0]
	var pl: P = fp[1]
	rt.coolant.reserve = 0.0
	rt.free_play.raise_fault("coolant_leak", "coolant_core")
	H.run(rt, 305)
	assert_float(rt.coolant.reserve).is_greater_equal(60.0 - 1.0)
	for i in 1500:
		if i % 5 == 0:
			pl.act(rt)
		rt.step()
	assert_bool(_fault(rt, "fp_001")["resolved"]).is_true()
	rt.dispose()


func test_a_zone_vented_during_the_lead_cancels_the_fire() -> void:
	var fp := _flying()
	var rt: ShipRuntime = fp[0]
	rt.free_play.raise_fault("fire", "saucer")
	rt.send({"type": "shelter_order", "value": true})
	rt.send({"type": "fire_vent", "zone": "saucer", "co_order": true})
	H.run(rt, 150)
	var f := _fault(rt, "fp_001")
	if rt.environment.fire["saucer"]["vented"]:
		assert_bool(f["resolved"]).is_true()
		assert_float(float(rt.environment.fire["saucer"]["level"])).is_equal(0.0)
		assert_int(f["raised_tick"]).is_equal(-1)
	rt.dispose()


func test_a_lost_nacelle_stops_heating_and_the_fault_resolves() -> void:
	var fp := _flying()
	var rt: ShipRuntime = fp[0]
	rt.free_play.raise_fault("nacelle_injector", "port")
	H.run(rt, 620)
	assert_float(rt.nacelles.fault_rate["port"]).is_greater(0.0)
	rt.send({"type": "set_warp", "value": 0.0})
	H.run(rt, 150)
	rt.nacelles._lose("port", "test")
	assert_float(rt.nacelles.fault_rate["port"]).is_equal(0.0)
	H.run(rt, 10)
	assert_bool(_fault(rt, "fp_001")["resolved"]).is_true()
	rt.dispose()


func test_free_play_stops_raising_faults_once_the_ship_is_destroyed() -> void:
	var rt := H.make(2, func(raw: Dictionary) -> void:
		raw["systems"]["free_play"]["grace_ticks"]["value"] = 50)
	rt.start_free_play(2)
	rt.destroy_ship("test")
	H.run(rt, 400)
	assert_int(rt.snapshot()["ship"]["freeplay"]["faults_raised"]).is_equal(0)
	rt.dispose()


func test_computer_core_loss_needs_every_core_online_and_spares_e1_when_separated() -> void:
	var rt := H.make(3)
	rt.start_free_play(3)
	H.run(rt, 5)
	assert_array(rt.free_play._candidates("computer_core_loss")).has_size(3)
	rt.send({"type": "computer_core_set", "target": "p2", "value": false})
	H.run(rt, 3)
	assert_array(rt.free_play._candidates("computer_core_loss")).is_empty()
	rt.send({"type": "computer_core_set", "target": "p2", "value": true})
	H.run(rt, 3)
	rt.separation.state = "separated"
	var c: Array = rt.free_play._candidates("computer_core_loss")
	assert_bool(c.has("computer_core_e1")).is_false()
	assert_int(c.size()).is_equal(2)
	rt.dispose()


func _sequence(extra: Array, seed_value: int) -> Array:
	var raw := ShipData.read_file(H.SHIP)
	var t: Dictionary = raw["systems"]["free_play"]
	t["grace_ticks"]["value"] = 100
	t["mean_gap"]["value"] = 300
	t["min_gap"]["value"] = 200
	var rt := ShipRuntime.create_from_data(raw, seed_value)
	rt.start_free_play(seed_value)
	var pl := P.new()
	for i in 5000:
		if i % 5 == 0:
			pl.act(rt)
		for c: Dictionary in extra:
			if c["at"] == i:
				rt.send_debug(c["cmd"])
		rt.step()
	var out: Array = []
	for f: Dictionary in rt.snapshot()["ship"]["freeplay"]["active_faults"]:
		out.append([f["family"], f["target"]])
	rt.dispose()
	return out


func test_other_draws_on_the_ship_generator_do_not_shift_the_faults() -> void:
	var a := _sequence([], 9)
	var b := _sequence([
		{"at": 100, "cmd": {"type": "latent_fault", "target": "sif_gen_p3", "amount": 1.0, "at": 900000}},
		{"at": 250, "cmd": {"type": "diag_run", "level": 3, "target": "sif_grid"}},
		{"at": 900, "cmd": {"type": "diag_run", "level": 4, "target": "warp_core"}},
		{"at": 1700, "cmd": {"type": "diag_run", "level": 5, "target": "sif_grid"}},
	], 9)
	assert_int(a.size()).is_greater(2)
	assert_array(a).is_equal(b)


## Unanswered injector fault at `warp` after `warm_ticks` of flight: returns {escalation, destroyed} in ticks after the effect.
func _injector_probe(warp: float, warm_ticks: int) -> Dictionary:
	var rt := H.make(1)
	rt.start_free_play(1)
	rt.free_play.next_fault_ticks = 1000000
	var pl := P.new()
	pl.warp_factor = warp
	rt.send({"type": "set_output", "target": "warp_core", "value": 5000.0})  # Warp 9.6 needs the full core output
	for i in warm_ticks:
		if i % 5 == 0:
			pl.act(rt)
		rt.step()
	var heat0: float = rt.nacelles.heat["port"]
	rt.free_play.raise_fault("nacelle_injector", "port")
	var t0 := rt.tick
	var out := {"escalation": -1, "destroyed": -1, "heat0": heat0, "warp": rt.propulsion.warp}
	var eff := -1
	for i in 4500:
		rt.step()
		for e: Dictionary in rt.ship_events:
			if e["type"] == "free_play_fault":
				eff = rt.tick
			elif e["type"] == "free_play_escalation":
				out["escalation"] = rt.tick - eff
		if rt.destroyed:
			out["destroyed"] = rt.tick - eff
			break
	rt.dispose()
	return out


func test_unanswered_injector_fault_keeps_600_ticks_between_second_warning_and_loss() -> void:
	for case: Array in [[5.0, 100], [5.0, 6000], [9.6, 6000]]:  # Warp 5 as flown by the tests, Warp 9.6 with a nacelle at cruise temperature
		var r := _injector_probe(case[0], case[1])
		print("injector probe warp %s warm %s: heat before %s, second warning +%s, loss +%s" % [case[0], case[1], snappedf(r["heat0"], 0.01), r["escalation"], r["destroyed"]])
		assert_float(r["warp"]).override_failure_message("ship not at warp %s" % case[0]).is_greater(case[0] - 0.5)
		assert_int(r["escalation"]).is_greater(0)
		assert_int(r["destroyed"]).is_greater(0)
		assert_int(r["destroyed"] - r["escalation"]).override_failure_message("warp %s: gap %d" % [case[0], r["destroyed"] - r["escalation"]]).is_greater_equal(600)


func test_generator_and_computer_faults_raise_a_second_warning_when_left_alone() -> void:
	for fam: String in ["sif_idf_loss", "computer_core_loss"]:
		var fp := _flying()
		var rt: ShipRuntime = fp[0]
		rt.free_play.raise_fault(fam, "sif_gen_p1" if fam == "sif_idf_loss" else "computer_core_p1")
		var esc := -1
		var eff := -1
		for i in 2200:
			rt.step()
			for e: Dictionary in rt.ship_events:
				if e["type"] == "free_play_fault":
					eff = rt.tick
				elif e["type"] == "free_play_escalation":
					esc = rt.tick - eff
		assert_int(esc).override_failure_message(fam).is_equal(1200)
		assert_bool(rt.destroyed).is_false()
		rt.dispose()

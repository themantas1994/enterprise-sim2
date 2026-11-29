extends GdUnitTestSuite
## Phase 8 Task 4: FlowModel, the pure functions that turn a snapshot into per-line and per-core view models.

const F := preload("res://tests/ui/anim_fixtures.gd")
const SHIP := "res://ships/1701d.json"


func _c(over: Dictionary) -> Dictionary:
	return F.snap({"components": {"eps_trunk_a": over}})


func test_conduit_states() -> void:
	var m := FlowModel.conduit(_c({"power": 2000.0, "load": 0.53, "state": "ok"}), "eps_trunk_a")
	assert_int(m["dir"]).is_equal(1)
	assert_float(m["rate"]).is_equal(0.53)
	assert_str(m["state"]).is_equal("ok")
	assert_int(FlowModel.conduit(_c({"power": -2000.0, "load": 0.53}), "eps_trunk_a")["dir"]).is_equal(-1)
	var o := FlowModel.conduit(_c({"load": 1.12}), "eps_trunk_a")
	assert_str(o["state"]).is_equal("overload")
	assert_float(o["rate"]).is_equal(1.12)
	for st in ["cut", "destroyed"]:
		var d := FlowModel.conduit(_c({"state": st}), "eps_trunk_a")
		assert_str(d["state"]).is_equal("dead")
		assert_int(d["dir"]).is_equal(0)
		assert_float(d["rate"]).is_equal(0.0)
	var miss := FlowModel.conduit(F.snap(), "no_such_conduit")
	assert_int(miss["dir"]).is_equal(0)
	assert_float(miss["rate"]).is_equal(0.0)
	assert_str(miss["state"]).is_equal("dead")


func test_conduit_without_power_has_no_direction() -> void:
	var m := FlowModel.conduit(_c({"power": 0.0, "load": 0.0}), "eps_trunk_a")
	assert_int(m["dir"]).is_equal(0)
	assert_str(m["state"]).is_equal("ok")


func test_coolant_states() -> void:
	var ok := FlowModel.coolant(F.snap({"ship": {"coolant": {"coolant_core": {"flow": 0.8, "level": 80.0}}}}), "coolant_core")
	assert_str(ok["state"]).is_equal("ok")
	assert_float(ok["rate"]).is_equal(0.8)
	assert_float(ok["level"]).is_equal_approx(0.8, 1e-6)
	var leak := FlowModel.coolant(F.snap({"ship": {"coolant": {"coolant_core": {"leak_rate": 0.5}}}}), "coolant_core")
	assert_str(leak["state"]).is_equal("leak")
	var iso := FlowModel.coolant(F.snap({"ship": {"coolant": {"coolant_core": {"leak_rate": 0.5, "isolated": true, "flow": 0.7}}}}), "coolant_core")
	assert_str(iso["state"]).is_equal("isolated")
	assert_float(iso["rate"]).is_equal(0.0)
	var miss := FlowModel.coolant(F.snap(), "coolant_nope")
	assert_str(miss["state"]).is_equal("dead")
	assert_float(miss["rate"]).is_equal(0.0)
	assert_float(miss["level"]).is_equal(0.0)


func test_core_views() -> void:
	# [warp overrides, view, lit, intensity, field]
	var cold := FlowModel.core(F.snap({"ship": {"warp": {"stage": "cold", "step": 0, "cap": 0.0, "forcefield": 0.0, "forcefield_on": false}}}))
	assert_str(cold["view"]).is_equal("cold")
	assert_int(cold["lit"]).is_equal(0)
	assert_float(cold["intensity"]).is_equal(0.0)
	assert_float(cold["field"]).is_equal(0.0)

	for step in [1, 2, 3]:
		var s := FlowModel.core(F.snap({"ship": {"warp": {"stage": "startup", "step": step, "forcefield": 0.4, "cap": 0.0}}}))
		assert_str(s["view"]).is_equal("startup")
		assert_int(s["lit"]).is_equal(clampi(step, 0, 6))
	# Sub-stages of a cold start are start-up as well; step 7 would still be clamped.
	var heating := FlowModel.core(F.snap({"ship": {"warp": {"stage": "heating", "step": 1}}}))
	assert_str(heating["view"]).is_equal("startup")
	assert_int(FlowModel.core(F.snap({"ship": {"warp": {"stage": "standby", "step": 3}}}))["lit"]).is_equal(3)
	assert_int(FlowModel.core(F.snap({"ship": {"warp": {"stage": "startup", "step": 9}}}))["lit"]).is_equal(6)

	var run := FlowModel.core(F.snap({"ship": {"warp": {"cap": 0.9}}}))
	assert_str(run["view"]).is_equal("running")
	assert_int(run["lit"]).is_equal(6)
	assert_float(run["intensity"]).is_equal(0.9)
	assert_int(run["pulse_k"]).is_equal(2)
	assert_float(run["output"]).is_equal(0.9)
	assert_bool(run["fault"]).is_false()
	assert_str(FlowModel.core(F.snap({"ship": {"warp": {"stage": "overload"}}}))["view"]).is_equal("running")

	var fault := FlowModel.core(F.snap({"ship": {"warp": {"fault_active": true}}}))
	assert_str(fault["view"]).is_equal("fault")
	assert_bool(fault["fault"]).is_true()
	assert_float(fault["misalign"]).is_greater(0.0)
	assert_int(fault["pulse_k"]).is_equal(3)
	assert_str(FlowModel.core(F.snap({"ship": {"warp": {"stage": "containment_failing"}}}))["view"]).is_equal("fault")

	var cont := FlowModel.core(F.snap({"ship": {"warp": {"stage": "breach", "breach": "contained"}}}))
	assert_str(cont["view"]).is_equal("contained")
	assert_int(cont["lit"]).is_equal(6)
	assert_float(cont["output"]).is_equal(0.0)      # the chamber glows, nothing leaves through the exit

	var lost := FlowModel.core(F.snap({"ship": {"warp": {"stage": "breach", "breach": "uncontained"}}}))
	assert_str(lost["view"]).is_equal("lost")
	assert_float(lost["intensity"]).is_equal(1.0)
	assert_float(lost["matter"]).is_equal(0.0)
	assert_float(lost["anti"]).is_equal(0.0)

	var ej := FlowModel.core(F.snap({"ship": {"warp": {"stage": "ejected", "breach": ""}}}))
	assert_str(ej["view"]).is_equal("ejected")
	assert_int(ej["lit"]).is_equal(0)
	assert_float(ej["intensity"]).is_equal(0.0)


func test_core_view_priority() -> void:
	# ejected beats a stale breach flag; lost beats contained.
	assert_str(FlowModel.core(F.snap({"ship": {"warp": {"stage": "ejected", "breach": "contained", "fault_active": true}}}))["view"]).is_equal("ejected")
	assert_str(FlowModel.core(F.snap({"ship": {"warp": {"breach": "uncontained", "fault_active": true}}}))["view"]).is_equal("lost")
	# A breach the sim has not classified yet is a fault, not a calm picture.
	assert_str(FlowModel.core(F.snap({"ship": {"warp": {"stage": "breach", "breach": ""}}}))["view"]).is_equal("fault")


func test_core_injector_fractions() -> void:
	var w := FlowModel.core(F.snap({"ship": {"warp": {"matter_usable": 3, "antimatter_usable": 2}}}))
	assert_float(w["matter"]).is_equal_approx(0.5, 1e-6)
	assert_float(w["anti"]).is_equal_approx(2.0 / 3.0, 1e-6)
	var over := FlowModel.core(F.snap({"ship": {"warp": {"matter_usable": 9, "antimatter_usable": 7}}}))
	assert_float(over["matter"]).is_equal(1.0)
	assert_float(over["anti"]).is_equal(1.0)
	# Start-up: matter from step 1, antimatter only once pressurizing (step 3), as in the approved start-up mockup.
	var s2 := FlowModel.core(F.snap({"ship": {"warp": {"stage": "injecting", "step": 2}}}))
	assert_float(s2["matter"]).is_greater(0.0)
	assert_float(s2["anti"]).is_equal(0.0)
	var s3 := FlowModel.core(F.snap({"ship": {"warp": {"stage": "pressurizing", "step": 3}}}))
	assert_float(s3["anti"]).is_greater(0.0)


func test_injector_totals_match_ship_file() -> void:
	var ship := ShipData.read_file(SHIP)
	var m := 0
	var a := 0
	for j: Dictionary in ship["junctions"]:
		if str(j["id"]).begins_with("warp_injector_matter_"):
			m += 1
		elif str(j["id"]).begins_with("warp_injector_antimatter_"):
			a += 1
	assert_int(m).is_equal(int(FlowModel.MATTER_INJECTORS))
	assert_int(a).is_equal(int(FlowModel.ANTI_INJECTORS))


func test_plasma_follows_nacelles() -> void:
	var s := F.snap({"ship": {"nacelles": {"port": {"plasma_flow": 0.7}, "stbd": {"plasma_flow": 0.0}}}})
	var p := FlowModel.plasma(s)
	assert_float(p["port"]).is_equal(0.7)
	assert_float(p["stbd"]).is_equal(0.0)
	assert_float(p["rate"]).is_equal(0.7)
	var none := F.snap()
	none["ship"].erase("nacelles")
	var z := FlowModel.plasma(none)
	assert_float(z["port"]).is_equal(0.0)
	assert_float(z["stbd"]).is_equal(0.0)
	assert_float(z["rate"]).is_equal(0.0)


func test_empty_snapshot() -> void:
	var c := FlowModel.conduit({}, "x")
	assert_str(c["state"]).is_equal("dead")
	assert_int(c["dir"]).is_equal(0)
	var l := FlowModel.coolant({}, "x")
	assert_str(l["state"]).is_equal("dead")
	var k := FlowModel.core({})
	assert_str(k["view"]).is_equal("cold")
	assert_int(k["lit"]).is_equal(0)
	assert_float(k["intensity"]).is_equal(0.0)
	assert_float(k["field"]).is_equal(0.0)
	assert_bool(k["fault"]).is_false()
	var p := FlowModel.plasma({})
	assert_float(p["rate"]).is_equal(0.0)
	assert_int(FlowModel.topology({}).size()).is_equal(0)


func test_topology_matches_ship_file() -> void:
	var ship := ShipData.read_file(SHIP)
	var topo := FlowModel.topology(ship)
	var want: Array[String] = []
	for c: Dictionary in ship["conduits"]:
		want.append(str(c["id"]))
	var got: Array[String] = []
	for t in topo:
		got.append(t["id"])
		assert_bool(t.has("from") and t.has("to")).is_true()
	assert_array(got).contains_exactly(want)
	assert_int(got.size()).is_greater(0)


func test_node_flow_sums_outgoing_conduits() -> void:
	var topo: Array[Dictionary] = [
		{"id": "a", "from": "hub", "to": "x"}, {"id": "b", "from": "hub", "to": "y"},
		{"id": "c", "from": "z", "to": "hub"}, {"id": "d", "from": "z", "to": "hub"},
	]
	var snap := F.snap({"components": {
		"a": F.comp("conduit", "ok", {"power": 300.0}), "b": F.comp("conduit", "ok", {"power": 200.0}),
		"c": F.comp("conduit", "ok", {"power": 900.0}), "d": F.comp("conduit", "ok", {"power": -50.0}),
		"x": F.comp("consumer"), "y": F.comp("consumer"), "z": F.comp("producer", "online", {"power": 950.0}),
	}})
	# a and b run into consumers and leave the hub (500); d is given backwards, so it leaves the hub too (50); c arrives from the producer.
	assert_float(FlowModel.node_flow(snap, topo, "hub")).is_equal(550.0)
	assert_float(FlowModel.node_flow(snap, topo, "x")).is_equal(0.0)
	assert_float(FlowModel.node_flow(snap, topo, "unknown")).is_equal(0.0)
	assert_float(FlowModel.node_flow({}, topo, "hub")).is_equal(0.0)
	var cut := F.snap({"components": {"a": F.comp("conduit", "cut", {"power": 300.0})}})
	assert_float(FlowModel.node_flow(cut, topo, "hub")).is_equal(0.0)


func _real_topo() -> Array[Dictionary]:
	return FlowModel.topology(ShipData.read_file(SHIP))


func _cold_core_snapshot() -> Dictionary:
	# The core is cold; impulse_main feeds hub B; the power runs hub B -> cross link -> hub A -> saucer node -> life support.
	# The sim only reports how much power enters a conduit, never which way, so the model has to work it out.
	return {"components": {
		"warp_core": F.comp("producer", "cold"),
		"impulse_main": F.comp("producer", "online", {"power": 300.0}),
		"life_support": F.comp("consumer"),
		"eps_hub_a": F.comp("junction"), "eps_hub_b": F.comp("junction"), "eps_node_saucer": F.comp("junction"),
		"feed_impulse_main": F.comp("conduit", "ok", {"power": 300.0, "load": 0.3}),
		"eps_cross_link": F.comp("conduit", "ok", {"power": 300.0, "load": 0.3}),
		"eps_sub_saucer": F.comp("conduit", "ok", {"power": 300.0, "load": 0.3}),
		"ld_life_support": F.comp("conduit", "ok", {"power": 300.0, "load": 0.3}),
	}}


func test_directions_follow_the_power_not_the_file_order() -> void:
	var snap := _cold_core_snapshot()
	var topo := _real_topo()
	var dirs := FlowModel.directions(snap, topo)
	assert_int(dirs["feed_impulse_main"]).is_equal(1)       # impulse_main -> hub B (a producer pushes out)
	assert_int(dirs["eps_cross_link"]).is_equal(-1)         # the file says hub A -> hub B; the power runs hub B -> hub A
	assert_int(dirs["eps_sub_saucer"]).is_equal(1)          # hub A -> saucer node
	assert_int(dirs["ld_life_support"]).is_equal(1)         # into the consumer
	assert_int(dirs["eps_trunk_a"]).is_equal(0)             # nothing flows in the trunks of a cold core
	assert_int(FlowModel.conduit(snap, "eps_cross_link", dirs)["dir"]).is_equal(-1)
	# hub A passes it on (300 into the saucer node), hub B passes it into the cross link, the saucer node into the consumer
	assert_float(FlowModel.node_flow(snap, topo, "eps_hub_a", dirs)).is_equal(300.0)
	assert_float(FlowModel.node_flow(snap, topo, "eps_hub_b", dirs)).is_equal(300.0)


func test_directions_with_an_online_core_run_away_from_it() -> void:
	var snap := {"components": {
		"warp_core": F.comp("producer", "online", {"power": 600.0}),
		"life_support": F.comp("consumer"), "phaser_array": F.comp("consumer"),
		"eps_hub_a": F.comp("junction"), "eps_node_saucer": F.comp("junction"), "eps_node_weapons": F.comp("junction"),
		"eps_trunk_a": F.comp("conduit", "ok", {"power": 600.0}),
		"eps_sub_saucer": F.comp("conduit", "ok", {"power": 300.0}), "eps_sub_weapons": F.comp("conduit", "ok", {"power": 300.0}),
		"ld_life_support": F.comp("conduit", "ok", {"power": 300.0}), "ld_phaser_array": F.comp("conduit", "ok", {"power": 300.0}),
	}}
	var dirs := FlowModel.directions(snap, _real_topo())
	for id in ["eps_trunk_a", "eps_sub_saucer", "eps_sub_weapons", "ld_life_support", "ld_phaser_array"]:
		assert_int(dirs[id]).override_failure_message(id).is_equal(1)


func test_directions_of_an_empty_snapshot_are_all_zero() -> void:
	var dirs := FlowModel.directions({}, _real_topo())
	for id: String in dirs:
		assert_int(dirs[id]).is_equal(0)
	assert_int(FlowModel.directions({}, []).size()).is_equal(0)


func test_plasma_present_flag() -> void:
	assert_bool(FlowModel.plasma(F.snap())["present"]).is_true()
	var idle := F.snap({"ship": {"nacelles": {"port": {"plasma_flow": 0.0}, "stbd": {"plasma_flow": 0.0}}}})
	assert_bool(FlowModel.plasma(idle)["present"]).is_true()
	assert_float(FlowModel.plasma(idle)["rate"]).is_equal(0.0)
	assert_bool(FlowModel.plasma({})["present"]).is_false()

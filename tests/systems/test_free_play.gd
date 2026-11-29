extends GdUnitTestSuite
## Free play (ADR 0004 section 2 and 3).

const H := preload("res://tests/systems/ship_helpers.gd")
const P := preload("res://tests/systems/free_play_player.gd")

# Response windows after the effect, measured with the probes below (ADR 0004 section 2, D-FREE-003..007)
const WINDOW := {"coolant_leak": 600, "sif_idf_loss": 1500, "computer_core_loss": 1500, "fire": 400, "nacelle_injector": 600}
const TARGET := {"coolant_leak": "coolant_core", "sif_idf_loss": "sif_gen_p1", "computer_core_loss": "computer_core_p1", "fire": "engineering", "nacelle_injector": "port"}


static func fast(raw: Dictionary) -> void:
	var t: Dictionary = raw["systems"]["free_play"]
	t["grace_ticks"]["value"] = 100
	t["mean_gap"]["value"] = 400
	t["min_gap"]["value"] = 300


## Forces one fault of `family` into a ship that flies at warp, with the scripted player answering `delay` ticks after the
## effect (-1: no player). Returns {destroyed, reason, events {kind: ticks after the warning}, core_state}.
func _probe(family: String, delay: int, ticks: int) -> Dictionary:
	var rt := H.make(1)
	rt.start_free_play(1)
	rt.free_play.next_fault_ticks = 1000000
	var pl := P.new()
	for i in 100:
		if i % 5 == 0:
			pl.act(rt)
		rt.step()
	var t0 := rt.tick
	pl.delay = maxi(delay, 0)
	rt.free_play.raise_fault(family, TARGET[family])
	var ev := {}
	for e: Dictionary in rt.ship_events:  # the warning comes out of raise_fault itself
		ev[e["type"]] = int(e["tick"]) - t0
	for i in ticks:
		if delay >= 0 and i % 5 == 0:
			pl.act(rt)
		rt.step()
		for e: Dictionary in rt.ship_events:
			if str(e["type"]).begins_with("free_play_") or ["ship_destroyed", "nacelle_lost"].has(e["type"]):
				ev[e["type"]] = int(e["tick"]) - t0
		if rt.destroyed:
			break
	var out := {"destroyed": rt.destroyed, "reason": rt.destroyed_reason, "events": ev, "core": rt.comp("warp_core")["state"]}
	rt.dispose()
	return out



func test_freeplay_key_is_inactive_outside_free_play() -> void:
	var rt := H.make(1)
	H.run(rt, 3)
	var fp: Dictionary = rt.snapshot()["ship"]["freeplay"]
	assert_bool(fp["active"]).is_false()
	assert_int(fp["faults_raised"]).is_equal(0)
	assert_array(fp["active_faults"]).is_empty()
	assert_int(fp["next_fault_ticks"]).is_equal(-1)
	assert_dict(rt.snapshot()["ship"]["scenario"]).is_empty()
	rt.dispose()


func test_start_free_play_resets_and_activates() -> void:
	var rt := H.make(1)
	H.run(rt, 30)
	assert_bool(rt.start_free_play(42)).is_true()
	assert_int(rt.tick).is_equal(0)
	var fp: Dictionary = rt.snapshot()["ship"]["freeplay"]
	assert_bool(fp["active"]).is_true()
	assert_int(fp["seed"]).is_equal(42)
	assert_int(fp["next_fault_ticks"]).is_greater(0)
	assert_dict(rt.snapshot()["ship"]["scenario"]).is_empty()
	assert_bool(rt.start_scenario("coolant_leak")).is_true()
	assert_bool(rt.snapshot()["ship"]["freeplay"]["active"]).is_false()
	rt.dispose()


func test_every_fault_is_warned_first_and_answerable_within_its_window() -> void:
	for fam: String in WINDOW:
		var r := _probe(fam, WINDOW[fam], WINDOW[fam] + 2500)
		var lead: int = int(ShipData.flatten(ShipData.read_file(H.SHIP))["systems"]["free_play"][{"coolant_leak": "leak_lead", "sif_idf_loss": "gen_lead", "computer_core_loss": "comp_lead", "fire": "fire_lead", "nacelle_injector": "inj_lead"}[fam]])
		assert_bool(r["destroyed"]).override_failure_message("%s destroyed: %s" % [fam, r["reason"]]).is_false()
		assert_bool(r["events"].has("free_play_resolved")).override_failure_message(fam + " not resolved").is_true()
		assert_int(r["events"]["free_play_fault"] - r["events"]["free_play_warning"]).is_equal(lead)  # the effect comes exactly one lead after the warning
		assert_str(r["core"]).is_equal("online")


func test_without_a_response_destruction_comes_after_the_second_warning() -> void:
	for fam: String in WINDOW:
		var r := _probe(fam, -1, 4000)
		var ev: Dictionary = r["events"]
		if r["destroyed"]:
			assert_bool(ev.has("free_play_escalation")).override_failure_message(fam + ": destroyed without a second warning").is_true()
			assert_int(ev["ship_destroyed"] - ev["free_play_escalation"]).override_failure_message(fam).is_greater_equal(600)
			assert_int(ev["ship_destroyed"] - ev["free_play_fault"]).is_greater_equal(600)  # also measured from the effect
		if fam == "nacelle_injector":
			assert_bool(r["destroyed"]).is_true()  # the probe really reaches the worst case
			assert_str(r["reason"]).is_equal("nacelle_loss_at_warp")
		if fam == "coolant_leak":
			assert_bool(ev.has("free_play_escalation")).is_true()
			assert_str(r["core"]).is_not_equal("breach")


func test_same_seed_same_faults_and_other_seeds_differ() -> void:
	var a := P.play(5, 7000, fast)
	var b := P.play(5, 7000, fast)
	var c := P.play(6, 7000, fast)
	assert_int(a["faults"].size()).is_greater(2)
	assert_str(JSON.stringify(a["faults"])).is_equal(JSON.stringify(b["faults"]))
	assert_str(a["json"]).is_equal(b["json"])  # the generator state is part of the save
	assert_str(JSON.stringify(a["faults"])).is_not_equal(JSON.stringify(c["faults"]))


func test_scripted_player_survives_dense_faults_of_all_families() -> void:
	var seen := {}
	for sd in [3, 4]:  # seed 3 alone raises all five families in 9000 ticks
		var r := P.play(sd, 9000, fast)
		assert_bool(r["destroyed"]).override_failure_message("seed %d destroyed: %s" % [sd, r["reason"]]).is_false()
		assert_bool(r["warp_seen"]).is_true()
		for f: Dictionary in r["faults"]:
			seen[f["family"]] = true
			if f["raised"] >= 0:
				assert_int(f["raised"] - f["warned"]).is_equal(f["lead"])
			if f["raised"] >= 0 and f["resolved"] < 0:
				assert_int(r["ticks"] - f["raised"]).is_less(WINDOW[f["family"]] + 800)  # only a fault just raised may be open
	assert_array(seen.keys()).contains_exactly_in_any_order(WINDOW.keys())

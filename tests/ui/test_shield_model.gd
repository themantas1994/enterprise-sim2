extends GdUnitTestSuite
## Phase 9 A1: ShieldModel, the pure model of the shield display (states, event rules, cues).

const F := preload("res://tests/ui/anim_fixtures.gd")


func _sh(over: Dictionary = {}, ship_over: Dictionary = {}) -> Dictionary:
	var s := {
		"frequency": 500, "modulation": 500, "weights": {"fore": 0.25, "aft": 0.25, "port": 0.25, "stbd": 0.25},
		"levels": {"fore": 0.8, "aft": 0.8, "port": 0.8, "stbd": 0.8}, "strength": 0.8, "capacity": 1.0, "alert_level": 0.85,
		"active_generators": ["shield_gen_p1"], "compensation": true, "compensation_ok": true, "backup_units_used": 0,
		"borg": {"active": false, "freq": 0, "mod": 0, "match": 0.0, "shots": 0, "shot_in": 0},
	}
	s.merge(over, true)
	var ship := {"shields": s, "computer": {"failover_s": 0.0}, "propulsion": {"coupling_loss_pct": 0.0}}
	ship.merge(ship_over, true)
	return F.snap({"ship": ship})


func test_empty_snapshot_is_idle() -> void:
	var m := ShieldModel.view({}, {})
	assert_str(m["state"]).is_equal("idle")
	assert_int((m["facings"] as Dictionary).size()).is_equal(4)
	assert_array(m["cues"]).is_empty()
	assert_bool(m["flicker"]).is_false()


func test_idle_normal_stressed_failed_lost() -> void:
	var down := {"levels": {"fore": 0.0, "aft": 0.0, "port": 0.0, "stbd": 0.0}, "strength": 0.0}
	assert_str(ShieldModel.view(_sh(down), {})["state"]).is_equal("idle")
	assert_str(ShieldModel.view(_sh(), {})["state"]).is_equal("normal")
	assert_str(ShieldModel.view(_sh({"backup_units_used": 1}), {})["state"]).is_equal("stressed")
	var weak := _sh({"levels": {"fore": 0.05, "aft": 0.8, "port": 0.8, "stbd": 0.8}})
	var mw := ShieldModel.view(weak, {})
	assert_str(mw["state"]).is_equal("failed")
	assert_bool(mw["facings"]["fore"]["collapse"]).is_true()
	assert_str(mw["facings"]["fore"]["style"]).is_equal("dashed")
	var gone := _sh(down.merged({"capacity": 0.0}))
	var ml := ShieldModel.view(gone, {})
	assert_str(ml["state"]).is_equal("lost")
	assert_str(ml["facings"]["aft"]["style"]).is_equal("hollow")
	assert_bool(ml["flicker"]).is_false()   # a lost shield is frozen, it does not flicker


func test_ripple_only_when_the_level_dropped() -> void:
	var prev := _sh({"levels": {"fore": 0.9, "aft": 0.8, "port": 0.8, "stbd": 0.8}})
	var now := _sh({"levels": {"fore": 0.6, "aft": 0.8, "port": 0.8, "stbd": 0.8}})
	var m := ShieldModel.view(now, prev)
	assert_float(m["facings"]["fore"]["ripple"]).is_greater(0.0)
	assert_float(m["facings"]["fore"]["ripple"]).is_less_equal(1.0)
	assert_float(m["facings"]["aft"]["ripple"]).is_equal(0.0)
	assert_bool(m["ripple"]).is_true()
	assert_str(m["state"]).is_equal("stressed")
	var rising := ShieldModel.view(prev, now)
	assert_float(rising["facings"]["fore"]["ripple"]).is_equal(0.0)
	var small := ShieldModel.view(_sh({"levels": {"fore": 0.89, "aft": 0.8, "port": 0.8, "stbd": 0.8}}), prev)
	assert_float(small["facings"]["fore"]["ripple"]).is_equal(0.0)


func test_no_ripple_on_the_first_snapshot() -> void:
	var m := ShieldModel.view(_sh(), {})
	assert_bool(m["ripple"]).is_false()
	assert_float(m["facings"]["fore"]["drop"]).is_equal(0.0)


func test_shimmer_follows_level_and_frequency() -> void:
	var hi := ShieldModel.view(_sh({"levels": {"fore": 1.0, "aft": 0.3, "port": 0.8, "stbd": 0.8}, "frequency": 990}), {})
	assert_int(hi["facings"]["fore"]["density"]).is_greater(hi["facings"]["aft"]["density"])
	assert_int(hi["speed"]).is_equal(ShieldModel.SPEED_MAX)
	var lo := ShieldModel.view(_sh({"frequency": 0}), {})
	assert_int(lo["speed"]).is_equal(1)


func test_cues() -> void:
	var m := ShieldModel.view(_sh({"backup_units_used": 2}, {"computer": {"failover_s": 6.0}, "propulsion": {"coupling_loss_pct": 32.0}}), {})
	assert_bool(m["backup"]).is_true()
	assert_int(m["backup_pct"]).is_equal(65)
	assert_bool(m["failover"]).is_true()
	assert_bool(m["coupling"]).is_true()
	var ids: Array = []
	for c: Dictionary in m["cues"]:
		ids.append(c["id"])
	assert_array(ids).contains(["backup", "failover", "coupling"])
	assert_bool(ShieldModel.view(_sh({"compensation": false}), {})["coupling"]).is_true()
	assert_bool(ShieldModel.view(_sh({"compensation_ok": false}), {})["coupling"]).is_true()
	assert_bool(ShieldModel.view(_sh(), {})["coupling"]).is_false()


func test_low_capacity_flickers_unless_reduced_or_degraded() -> void:
	var low := _sh({"capacity": 0.3})
	assert_bool(ShieldModel.view(low, {})["flicker"]).is_true()
	assert_bool(ShieldModel.view(low, {}, {"reduced": true})["flicker"]).is_false()
	assert_bool(ShieldModel.view(low, {}, {"degraded": true})["flicker"]).is_false()
	# the same facts are still there: the cue, the state
	var r := ShieldModel.view(low, {}, {"reduced": true})
	assert_bool(r["collapse"]).is_true()
	assert_str(r["state"]).is_equal("stressed")
	assert_bool(r["motion"]).is_false()


func test_reduced_motion_keeps_the_ripple_information() -> void:
	var prev := _sh({"levels": {"fore": 0.9, "aft": 0.8, "port": 0.8, "stbd": 0.8}})
	var now := _sh({"levels": {"fore": 0.6, "aft": 0.8, "port": 0.8, "stbd": 0.8}})
	var a := ShieldModel.view(now, prev)
	var b := ShieldModel.view(now, prev, {"reduced": true})
	assert_float(b["facings"]["fore"]["ripple"]).is_equal(a["facings"]["fore"]["ripple"])


func test_borg_match_readout() -> void:
	var m := ShieldModel.view(_sh({"borg": {"active": true, "match": 0.87}}), {})
	assert_bool(m["borg"]).is_true()
	assert_float(m["borg_match"]).is_equal_approx(0.87, 1e-6)
	var texts: Array = []
	for c: Dictionary in m["cues"]:
		texts.append(c["text"])
	assert_array(texts).contains(["BORG MATCH 87%"])


func test_garbage_input_does_not_throw() -> void:
	var m := ShieldModel.view({"ship": {"shields": "x", "computer": 5}}, {"ship": 3})
	assert_str(m["state"]).is_equal("idle")


## Bug-fix round: the 5 percent cruise level is what the grid is commanded to hold, not a collapse.
func test_cruise_level_that_matches_its_target_is_not_a_collapse() -> void:
	var lv := {"fore": 0.0588, "aft": 0.0588, "port": 0.0588, "stbd": 0.0588}
	var tg := {"fore": 0.0588, "aft": 0.0588, "port": 0.0588, "stbd": 0.0588}
	var m := ShieldModel.view(_sh({"levels": lv, "targets": tg, "strength": 0.0588}), {})
	assert_str(m["state"]).is_equal("normal")
	assert_bool(m["collapse"]).is_false()
	assert_array(m["cues"]).is_empty()


func test_a_facing_far_below_its_target_still_collapses() -> void:
	var tg := {"fore": 1.0, "aft": 1.0, "port": 1.0, "stbd": 1.0}
	var m := ShieldModel.view(_sh({"levels": {"fore": 0.05, "aft": 0.8, "port": 0.8, "stbd": 0.8}, "targets": tg}), {})
	assert_str(m["state"]).is_equal("failed")
	assert_bool(m["facings"]["fore"]["collapse"]).is_true()


func test_a_zero_weight_facing_at_zero_is_not_a_collapse() -> void:
	var lv := {"fore": 0.9, "aft": 0.0, "port": 0.0, "stbd": 0.0}
	var tg := {"fore": 1.0, "aft": 0.0, "port": 0.0, "stbd": 0.0}
	var m := ShieldModel.view(_sh({"levels": lv, "targets": tg}), {})
	assert_bool(m["collapse"]).is_false()


func test_lowered_shields_read_as_down_not_lost() -> void:
	var lv := {"fore": 0.3, "aft": 0.3, "port": 0.3, "stbd": 0.3}
	var m := ShieldModel.view(_sh({"raised": false, "capacity": 1.0, "levels": lv, "targets": {"fore": 0.0, "aft": 0.0, "port": 0.0, "stbd": 0.0}}), {})
	assert_str(m["state"]).is_equal("idle")
	assert_str(m["cues"][0]["text"]).is_equal("SHIELDS DOWN")
	assert_bool(m["flicker"]).is_false()

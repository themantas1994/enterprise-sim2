extends GdUnitTestSuite
## Phase 9 A5: FieldModel, the pure model of the SIF and IDF field display.

const F := preload("res://tests/ui/anim_fixtures.gd")


func _f(over: Dictionary = {}) -> Dictionary:
	var s := {
		"ladder": 0, "sif_lost": 0, "idf_lost": 0, "sif_strength": 1.0, "idf_strength": 1.0, "accel_ratio": 1.0, "speed_limit": 1.0,
		"sif_standby_mw": 0.0, "idf_standby_mw": 0.0, "degraded_hulls": {"sif": [], "idf": []},
		"sif_backup_units_left": {"primary": 2, "secondary": 2}, "idf_backup_units_left": {"primary": 3, "secondary": 3},
	}
	s.merge(over, true)
	return F.snap({"ship": {"sif_idf": s}})


func test_empty_snapshot_is_idle() -> void:
	var m := FieldModel.view({}, {})
	assert_str(m["state"]).is_equal("idle")
	assert_bool(m["pulse"]).is_false()
	assert_int((m["sif_marks"] as Array).size()).is_equal(5)
	assert_int((m["idf_marks"] as Array).size()).is_equal(6)


func test_the_five_states() -> void:
	assert_str(FieldModel.view(_f(), {})["state"]).is_equal("normal")
	assert_str(FieldModel.view(_f({"sif_strength": 0.0, "idf_strength": 0.0}), {})["state"]).is_equal("idle")
	assert_str(FieldModel.view(_f({"sif_lost": 1, "sif_strength": 0.9}), {})["state"]).is_equal("stressed")
	assert_str(FieldModel.view(_f({"ladder": 1, "sif_lost": 2}), {})["state"]).is_equal("stressed")
	assert_str(FieldModel.view(_f({"ladder": 2, "sif_lost": 3, "sif_strength": 0.5}), {})["state"]).is_equal("failed")
	assert_str(FieldModel.view(_f({"idf_strength": 0.1}), {})["state"]).is_equal("failed")
	assert_str(FieldModel.view(_f({"ladder": 3, "sif_lost": 5, "sif_strength": 0.0, "idf_strength": 0.4}), {})["state"]).is_equal("lost")


func test_strength_shows_as_weight_and_style() -> void:
	var hi: Dictionary = FieldModel.view(_f(), {})["hulls"]["primary"]
	var mid: Dictionary = FieldModel.view(_f({"sif_strength": 0.5}), {})["hulls"]["primary"]
	var lo: Dictionary = FieldModel.view(_f({"sif_strength": 0.1}), {})["hulls"]["primary"]
	assert_str(hi["sif_style"]).is_equal("solid")
	assert_str(mid["sif_style"]).is_equal("dashed")
	assert_str(lo["sif_style"]).is_equal("dotted")
	assert_float(hi["sif_weight"]).is_greater(mid["sif_weight"])
	assert_float(mid["sif_weight"]).is_greater(lo["sif_weight"])


func test_lost_generators_are_hollow_marks_and_backup_is_flagged() -> void:
	var m := FieldModel.view(_f({"sif_lost": 2, "idf_lost": 1}), {})
	assert_array(m["sif_marks"]).is_equal([true, true, true, false, false])
	assert_array(m["idf_marks"]).is_equal([true, true, true, true, true, false])
	assert_bool(m["sif_backup"]).is_true()
	assert_int(m["sif_backup_left"]).is_equal(4)
	var none := FieldModel.view(_f({"sif_lost": 2, "sif_backup_units_left": {"primary": 0, "secondary": 0}}), {})
	assert_bool(none["sif_backup"]).is_false()
	assert_bool(FieldModel.view(_f(), {})["sif_backup"]).is_false()


func test_degraded_hull_is_thinner_and_dashed() -> void:
	var m := FieldModel.view(_f({"degraded_hulls": {"sif": ["secondary"], "idf": []}}), {})
	assert_bool(m["hulls"]["secondary"]["sif_degraded"]).is_true()
	assert_str(m["hulls"]["secondary"]["sif_style"]).is_equal("dashed")
	assert_str(m["hulls"]["primary"]["sif_style"]).is_equal("solid")
	assert_float(m["hulls"]["secondary"]["sif_weight"]).is_less(m["hulls"]["primary"]["sif_weight"])
	assert_array(m["degraded"]).is_equal(["SIF SECONDARY"])
	assert_str(m["state"]).is_equal("stressed")


func test_ladder_is_stepped_zero_to_three_and_clamped() -> void:
	for n in range(4):
		assert_int(FieldModel.view(_f({"ladder": n}), {})["ladder"]).is_equal(n)
	assert_int(FieldModel.view(_f({"ladder": 9}), {})["ladder"]).is_equal(3)
	assert_int(FieldModel.view(_f({"ladder": -2}), {})["ladder"]).is_equal(0)


func test_pulse_count_follows_the_state_and_stops_when_reduced_or_degraded() -> void:
	var stressed := _f({"sif_lost": 1})
	assert_int(FieldModel.view(stressed, {})["pulses"]).is_equal(2)
	assert_bool(FieldModel.view(stressed, {})["pulse"]).is_true()
	var r := FieldModel.view(stressed, {}, {"reduced": true})
	assert_bool(r["pulse"]).is_false()
	assert_int(r["pulses"]).is_equal(2)                 # the same information, held still
	assert_bool(FieldModel.view(stressed, {}, {"degraded": true})["pulse"]).is_false()
	assert_float(r["hulls"]["primary"]["sif_weight"]).is_equal(FieldModel.view(stressed, {})["hulls"]["primary"]["sif_weight"])


func test_a_new_loss_is_an_event_only_against_a_previous_snapshot() -> void:
	var before := _f()
	var after := _f({"sif_lost": 1})
	assert_bool(FieldModel.view(after, before)["new_lost"]).is_true()
	assert_bool(FieldModel.view(after, {})["new_lost"]).is_false()
	assert_bool(FieldModel.view(before, after)["new_lost"]).is_false()


func test_garbage_input_does_not_throw() -> void:
	var m := FieldModel.view({"ship": {"sif_idf": {"degraded_hulls": 3, "ladder": "x", "sif_backup_units_left": []}}}, {"ship": 1})
	assert_str(m["state"]).is_equal("idle")

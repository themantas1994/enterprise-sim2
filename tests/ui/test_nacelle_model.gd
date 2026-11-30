extends GdUnitTestSuite
## Phase 9 A6: NacelleModel, the pure model of the nacelle, injector and warp field display.

const F := preload("res://tests/ui/anim_fixtures.gd")


func _side(over: Dictionary = {}) -> Dictionary:
	var s := {"attached": true, "coils_ok": 18, "inj_hz": 50.0, "inj_open_ns": 40.0, "inj_alarm": false, "injectors_closed": false, "plasma_flow": 0.8, "coil_heat": 0.2, "wear": 0.0}
	s.merge(over, true)
	return s


func _n(port: Dictionary = {}, stbd: Dictionary = {}, top: Dictionary = {}, warp: float = 8.0) -> Dictionary:
	var nac := {"shape": "intact", "retune": "none", "port": _side(port), "stbd": _side(stbd)}
	nac.merge(top, true)
	return F.snap({"ship": {"nacelles": nac, "propulsion": {"warp": warp}}})


func test_empty_snapshot_is_a_still_idle_picture() -> void:
	var m := NacelleModel.view({}, {})
	assert_str(m["state"]).is_equal("idle")
	assert_int((m["sides"]["port"]["coils"] as Array).size()).is_equal(18)
	assert_float(m["bubble"]).is_equal(0.0)
	assert_str(m["bubble_style"]).is_equal("none")
	assert_bool(m["sweep"]).is_false()


func test_states() -> void:
	var still := _side({"inj_hz": 0.0, "plasma_flow": 0.0})
	assert_str(NacelleModel.view(_n(still, still, {}, 0.0), {})["state"]).is_equal("idle")
	assert_str(NacelleModel.view(_n(), {})["state"]).is_equal("normal")
	assert_str(NacelleModel.view(_n({"coils_ok": 15}), {})["state"]).is_equal("stressed")
	assert_str(NacelleModel.view(_n({"coil_heat": 0.7}), {})["state"]).is_equal("stressed")
	assert_str(NacelleModel.view(_n({"inj_alarm": true}), {})["state"]).is_equal("stressed")
	assert_str(NacelleModel.view(_n({}, {}, {"retune": "retuning", "shape": "altered"}), {})["state"]).is_equal("stressed")
	assert_str(NacelleModel.view(_n({"coils_ok": 6}), {})["state"]).is_equal("failed")
	assert_str(NacelleModel.view(_n({"coil_heat": 0.95}), {})["state"]).is_equal("failed")
	assert_str(NacelleModel.view(_n({"attached": false}, {}, {"shape": "altered"}, 0.0), {})["state"]).is_equal("lost")
	assert_str(NacelleModel.view(_n({}, {}, {"shape": "torn"}), {})["state"]).is_equal("lost")


func test_coils_lit_and_lost_hollow() -> void:
	var c: Array = NacelleModel.view(_n({"coils_ok": 14}), {})["sides"]["port"]["coils"]
	assert_int(c.filter(func(v: Variant) -> bool: return bool(v)).size()).is_equal(14)
	assert_bool(c[13]).is_true()
	assert_bool(c[14]).is_false()


func test_injector_ticks_show_the_real_rate_and_open_time() -> void:
	var m := NacelleModel.view(_n({"inj_hz": 50.0, "inj_open_ns": 53.0}, {"inj_hz": 30.0, "inj_open_ns": 25.0}), {})
	assert_int(m["sides"]["port"]["ticks"]).is_equal(5)
	assert_int(m["sides"]["stbd"]["ticks"]).is_equal(3)
	assert_float(m["sides"]["port"]["tick_spacing"]).is_less(m["sides"]["stbd"]["tick_spacing"])   # a higher rate packs ticks closer
	assert_float(m["sides"]["port"]["tick_width"]).is_equal(1.0)
	assert_float(m["sides"]["stbd"]["tick_width"]).is_less(m["sides"]["port"]["tick_width"])
	var closed := NacelleModel.view(_n({"inj_hz": 0.0, "inj_open_ns": 0.0, "injectors_closed": true}), {})
	assert_int(closed["sides"]["port"]["ticks"]).is_equal(0)
	assert_bool(closed["sides"]["port"]["closed"]).is_true()


func test_plasma_flow_is_chevrons() -> void:
	assert_int(NacelleModel.view(_n({"plasma_flow": 1.0}), {})["sides"]["port"]["chevrons"]).is_equal(5)
	assert_int(NacelleModel.view(_n({"plasma_flow": 0.0}), {})["sides"]["port"]["chevrons"]).is_equal(0)


func test_heat_by_outline_style() -> void:
	assert_str(NacelleModel.view(_n({"coil_heat": 0.2}), {})["sides"]["port"]["heat_style"]).is_equal("solid")
	assert_str(NacelleModel.view(_n({"coil_heat": 0.7}), {})["sides"]["port"]["heat_style"]).is_equal("double")
	assert_str(NacelleModel.view(_n({"coil_heat": 0.9}), {})["sides"]["port"]["heat_style"]).is_equal("dashed")


func test_warp_bubble_grows_with_the_warp_factor() -> void:
	var a := float(NacelleModel.view(_n({}, {}, {}, 1.0), {})["bubble"])
	var b := float(NacelleModel.view(_n({}, {}, {}, 5.0), {})["bubble"])
	var c := float(NacelleModel.view(_n({}, {}, {}, 9.9), {})["bubble"])
	assert_float(a).is_less(b)
	assert_float(b).is_less(c)
	assert_float(c).is_less_equal(1.0)


func test_a_released_nacelle_is_dashed_with_no_coils_and_a_broken_bubble() -> void:
	var m := NacelleModel.view(_n({"attached": false, "coils_ok": 0, "plasma_flow": 0.0}, {}, {"shape": "altered"}, 2.0), {})
	assert_str(m["sides"]["port"]["outline"]).is_equal("dashed")
	assert_int(m["sides"]["port"]["coils_ok"]).is_equal(0)
	assert_str(m["sides"]["stbd"]["outline"]).is_equal("solid")
	assert_str(m["bubble_style"]).is_equal("dashed")
	assert_bool(m["sweep"]).is_false()


func test_reduced_and_degraded_stop_the_sweep_but_keep_the_facts() -> void:
	var s := _n({"coils_ok": 15})
	assert_bool(NacelleModel.view(s, {})["sweep"]).is_true()
	var r := NacelleModel.view(s, {}, {"reduced": true})
	assert_bool(r["sweep"]).is_false()
	assert_bool(NacelleModel.view(s, {}, {"degraded": true})["sweep"]).is_false()
	assert_int(r["sides"]["port"]["ticks"]).is_equal(NacelleModel.view(s, {})["sides"]["port"]["ticks"])
	assert_str(r["state"]).is_equal("stressed")


func test_garbage_input_does_not_throw() -> void:
	var m := NacelleModel.view({"ship": {"nacelles": {"port": 5, "stbd": "x"}, "propulsion": 3}}, {"ship": 1})
	assert_str(m["state"]).is_equal("idle")

extends GdUnitTestSuite
## Phase 8 Task 6: CoreView, the animated warp core cutaway. Driven by snapshots only; the phase comes from AnimClock.

const F := preload("res://tests/ui/anim_fixtures.gd")
const SET_PATH := "user://test_core_view_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _view(compact: bool = false) -> CoreView:
	var v: CoreView = auto_free(CoreView.new())
	v.compact = compact
	v.size = Vector2(800, 600)
	add_child(v)
	return v


func _warp(over: Dictionary) -> Dictionary:
	return F.snap({"ship": {"warp": over}})


func test_seven_views() -> void:
	# [warp overrides, view, lit, matter stream, anti stream, particles, field alpha: -1 = exactly 0, 1 = exactly 1, 0.5 = between]
	var table := [
		[{"stage": "cold", "step": 0, "cap": 0.0, "forcefield": 0.0, "forcefield_on": false}, "cold", 0, false, false, false, "zero"],
		[{"stage": "startup", "step": 2, "cap": 0.0, "forcefield": 0.4}, "startup", 2, true, false, true, "between"],
		[{}, "running", 6, true, true, true, "one"],
		[{"fault_active": true}, "fault", 6, true, true, true, "one"],
		[{"stage": "breach", "breach": "contained"}, "contained", 6, true, true, true, "one"],
		[{"stage": "breach", "breach": "uncontained"}, "lost", 6, false, false, false, "zero"],
		[{"stage": "ejected", "breach": ""}, "ejected", 0, false, false, false, "zero"],
	]
	for row in table:
		var v := _view()
		v.apply(_warp(row[0]))
		var label := str(row[1])
		assert_str(v.view_state()).override_failure_message(label).is_equal(row[1])
		assert_int(v.lit_count()).override_failure_message(label).is_equal(row[2])
		assert_bool(v.stream_active("matter")).override_failure_message(label).is_equal(row[3])
		assert_bool(v.stream_active("anti")).override_failure_message(label).is_equal(row[4])
		assert_bool(v.particles_emitting()).override_failure_message(label).is_equal(row[5])
		match row[6]:
			"zero":
				assert_float(v.field_alpha()).override_failure_message(label).is_equal(0.0)
			"one":
				assert_float(v.field_alpha()).override_failure_message(label).is_equal(1.0)
			"between":
				assert_float(v.field_alpha()).override_failure_message(label).is_between(0.01, 0.99)


func test_lost_freezes() -> void:
	var v := _view()
	v.apply(_warp({"stage": "breach", "breach": "uncontained"}))
	var before := v.shader_phase()
	v.clock.advance(1.0)
	v.apply(_warp({"stage": "breach", "breach": "uncontained"}))
	assert_float(v.shader_phase()).is_equal(before)
	assert_bool(v.clock.hold).is_true()
	# A new game releases the freeze the view itself set.
	v.apply(F.snap())
	assert_bool(v.clock.hold).is_false()


func test_external_hold_is_not_released() -> void:
	var v := _view()
	v.clock.hold = true
	v.apply(_warp({"stage": "breach", "breach": "uncontained"}))
	v.apply(F.snap())
	assert_bool(v.clock.hold).is_true()


func test_compact_has_smaller_budget() -> void:
	var full := _view(false)
	var small := _view(true)
	full.apply(F.snap())
	small.apply(F.snap())
	assert_int(small.particle_count()).is_greater(0)
	assert_int(small.particle_count()).is_less(full.particle_count())
	assert_int(full.particle_count()).is_less_equal(24)
	assert_int(small.particle_count()).is_less_equal(10)


func test_no_particles_when_not_emitting() -> void:
	var v := _view()
	v.apply(_warp({"stage": "cold", "step": 0}))
	assert_int(v.particle_count()).is_equal(0)


func test_hidden_does_not_advance() -> void:
	var v := _view()
	v.apply(F.snap())
	v.visible = false
	v._process(1.0)
	assert_float(v.clock.phase).is_equal(0.0)
	v.visible = true
	v._process(1.2)
	assert_float(v.clock.phase).is_equal(0.5)


func test_empty_snapshot_draws_cold() -> void:
	var v := _view()
	v.apply({})
	assert_str(v.view_state()).is_equal("cold")
	assert_int(v.lit_count()).is_equal(0)
	assert_bool(v.particles_emitting()).is_false()


func test_reduced_motion_stops_particles_and_freezes() -> void:
	var v := _view()
	v.apply(F.snap())
	assert_bool(v.particles_emitting()).is_true()
	UiSettings.set_reduced_motion(true)
	v.apply(F.snap())
	assert_bool(v.particles_emitting()).is_false()
	assert_int(v.lit_count()).is_equal(6)       # the picture itself stays (lit frame, streams as chevrons)
	v._process(1.0)
	assert_float(v.clock.phase).is_equal(0.0)


func test_degraded_drops_particles_only() -> void:
	var v := _view()
	v.apply(F.snap())
	assert_bool(v.particles_emitting()).is_true()
	v.perf.degraded = true
	v.apply(F.snap())
	assert_bool(v.degraded()).is_true()
	assert_bool(v.particles_emitting()).is_false()
	assert_str(v.view_state()).is_equal("running")
	assert_int(v.lit_count()).is_equal(6)
	assert_bool(v.stream_active("matter")).is_true()
	assert_bool(v.stream_active("anti")).is_true()


func test_guard_counts_only_moving_frames() -> void:
	var v := _view()
	v.apply(F.snap())
	v.clock.hold = true
	for i in 40:
		v._process(0.1)
	assert_bool(v.degraded()).is_false()
	v.clock.hold = false
	UiSettings.set_reduced_motion(true)
	for i in 40:
		v._process(0.1)
	assert_bool(v.degraded()).is_false()
	UiSettings.set_reduced_motion(false)
	v.visible = false
	for i in 40:
		v._process(0.1)
	assert_bool(v.degraded()).is_false()
	v.visible = true
	for i in 40:
		v._process(0.1)
	assert_bool(v.degraded()).is_true()


func test_slow_frames_trip_the_guard_in_the_view() -> void:
	var v := _view()
	v.apply(F.snap())
	for i in 40:
		v._process(0.1)
	assert_bool(v.degraded()).is_true()
	assert_bool(v.particles_emitting()).is_false()


func test_host_snapshot_signal_drives_the_view() -> void:
	var host: Node = auto_free(Node.new())
	host.set_script(load("res://tests/ui/anim_fake_host.gd"))
	var v: CoreView = auto_free(CoreView.new())
	v.host = host
	add_child(v)
	host.publish(_warp({"stage": "cold", "step": 0}))
	assert_str(v.view_state()).is_equal("cold")
	host.publish(F.snap())
	assert_str(v.view_state()).is_equal("running")
	v.host = null
	host.publish(_warp({"stage": "ejected"}))
	assert_str(v.view_state()).is_equal("running")      # disconnected


func test_hubs_show_power_through_them_in_the_ship_unit() -> void:
	var v := _view()
	v.unit = "MW"
	v.apply(F.snap({"components": {"eps_trunk_a": {"power": 2000.0}, "eps_sub_saucer": {"power": 700.0}}}))
	var text := v.hub_text("eps_hub_a")
	assert_str(text).contains("MW")
	assert_str(text).not_contains("%")
	assert_str(text).contains("700")


func test_shader_never_reads_the_engine_clock() -> void:
	var code := FileAccess.get_file_as_string("res://ui/anim/core_reaction.gdshader")
	assert_str(code).is_not_empty()
	assert_object(RegEx.create_from_string("\\bTIME\\b").search(code)).is_null()


func test_stopped_particles_are_hidden() -> void:
	# A held clock never lets live particles fade, so a stopped emitter must be invisible (cold, reduced motion, degraded, lost).
	var v := _view()
	v.clock.hold = true
	v.apply(F.snap())
	assert_bool(v._particles.visible).is_true()
	v.apply(_warp({"stage": "cold", "step": 0}))
	assert_bool(v._particles.visible).is_false()
	v.apply(F.snap())
	v.perf.degraded = true
	v.apply(F.snap())
	assert_bool(v._particles.visible).is_false()
	v.perf.reset()
	UiSettings.set_reduced_motion(true)
	assert_bool(v._particles.visible).is_false()


func test_plasma_exit_follows_output_not_glow() -> void:
	var v := _view()
	v.apply(F.snap())
	assert_int(v.beam_state()).is_equal(0)
	v.apply(_warp({"stage": "breach", "breach": "contained"}))
	assert_int(v.beam_state()).is_equal(2)          # red chamber, but no power to the trunks
	v.apply(_warp({"stage": "startup", "step": 3, "cap": 0.0}))
	assert_int(v.beam_state()).is_equal(2)
	v.apply(F.snap())
	assert_int(v.beam_state()).is_equal(0)


func test_lost_injectors_hollow_their_tabs_and_thin_the_stream() -> void:
	var v := _view()
	v.apply(F.snap())
	assert_int(v.matter_tabs_lit()).is_equal(3)
	assert_int(v.anti_tabs_lit()).is_equal(3)
	var full_width := v._anti_line.width
	v.apply(_warp({"antimatter_usable": 2, "matter_usable": 4}))
	assert_int(v.anti_tabs_lit()).is_equal(2)
	assert_int(v.matter_tabs_lit()).is_equal(2)
	assert_float(v._anti_line.width).is_less(full_width)
	assert_str(v.view_state()).is_equal("running")         # a lost injector is not a containment fault
	v.apply(_warp({"antimatter_usable": 0}))
	assert_int(v.anti_tabs_lit()).is_equal(0)
	assert_bool(v.stream_active("anti")).is_false()


func test_a_containment_fault_flickers_the_chamber_not_the_tabs() -> void:
	var v := _view()
	v.apply(_warp({"fault_active": true}))
	assert_str(v.view_state()).is_equal("fault")
	assert_int(v.anti_tabs_lit()).is_equal(3)
	assert_int(v.matter_tabs_lit()).is_equal(3)
	assert_float(float(v._mat.get_shader_parameter("flicker"))).is_greater(0.0)


func test_coolant_leak_and_isolation_show_on_the_jackets() -> void:
	var v := _view()
	v.apply(F.snap())
	assert_str(v.leak_icon_kind()).is_equal("")
	v.apply(F.snap({"ship": {"coolant": {"coolant_core": {"leak_rate": 0.4}}}}))
	assert_str(v.leak_icon_kind()).is_equal("drip")
	v.apply(F.snap({"ship": {"coolant": {"coolant_core": {"isolated": true}}}}))
	assert_str(v.leak_icon_kind()).is_equal("valve")


func test_the_view_does_not_listen_to_settings_while_out_of_the_tree() -> void:
	var v: CoreView = auto_free(CoreView.new())
	assert_bool(UiSettings.bus.changed.is_connected(v._on_setting)).is_false()
	add_child(v)
	assert_bool(UiSettings.bus.changed.is_connected(v._on_setting)).is_true()
	remove_child(v)
	assert_bool(UiSettings.bus.changed.is_connected(v._on_setting)).is_false()


# ---------------------------------------------------------------- Phase 9 A2: core heating

func _heat_snap(temp: float, load_value: float, state: String, warp_over: Dictionary = {}, extra: Dictionary = {}) -> Dictionary:
	var core := F.comp("producer", state, {"temp": temp, "load": load_value})
	core.merge(extra, true)
	return F.snap({"components": {"warp_core": core}, "ship": {"warp": warp_over}})


func test_heat_arc_lights_segments_with_the_temperature() -> void:
	var v := _view()
	v.apply(_heat_snap(20.0, 0.4, "online"))
	assert_int(v.heat_overlay().lit_segments()).is_equal(0)
	v.apply(_heat_snap(120.0, 0.4, "online"))
	assert_int(v.heat_overlay().lit_segments()).is_equal(10)
	v.apply(_heat_snap(220.0, 0.4, "online"))
	assert_int(v.heat_overlay().lit_segments()).is_equal(CoreHeatOverlay.SEGMENTS)


func test_overload_ring_only_past_the_rating() -> void:
	var v := _view()
	v.apply(_heat_snap(60.0, 1.0, "online"))
	assert_bool(v.heat_overlay().overload_ring_visible()).is_false()
	v.apply(_heat_snap(60.0, 1.2, "overload"))
	assert_bool(v.heat_overlay().overload_ring_visible()).is_true()
	assert_str(v.heat_overlay().caption()).is_equal("OVERLOAD")


func test_breach_countdown_ring_and_caption() -> void:
	var v := _view()
	v.apply(_heat_snap(210.0, 0.9, "containment_failing", {"stage": "containment_failing"}, {"countdown": 300.0}))
	assert_bool(v.heat_overlay().countdown_visible()).is_true()
	assert_float(v.heat_overlay().countdown_fraction()).is_equal_approx(0.75, 1e-6)
	assert_str(v.heat_overlay().caption()).is_equal("BREACH 30 S")
	v.apply(_heat_snap(20.0, 0.4, "online"))
	assert_bool(v.heat_overlay().countdown_visible()).is_false()


func test_coolant_level_bar_and_leak_cue_follow_the_loop() -> void:
	var v := _view()
	var snap := F.snap({"ship": {"coolant": {"coolant_core": {"level": 40.0, "flow": 0.7, "leak_rate": 0.3}}}})
	v.apply(snap)
	assert_float(v.heat_overlay().level_fill("coolant_core")).is_equal_approx(0.4, 1e-6)
	assert_bool(v.heat_model()["loops"]["coolant_core"]["leak"]).is_true()
	assert_str(v.leak_icon_kind()).is_equal("drip")


func test_hot_coolant_tints_the_jackets_and_adds_heat_ticks() -> void:
	var v := _view()
	v.apply(F.snap({"components": {"coolant_core": F.comp("store", "ok", {"temp": 200.0})}}))
	assert_int(v.heat_overlay().heat_ticks("coolant_core")).is_equal(3)
	assert_float((v._jackets[0] as FlowLine).heat()).is_greater(0.8)
	v.apply(F.snap({"components": {"coolant_core": F.comp("store", "ok", {"temp": 25.0})}}))
	assert_int(v.heat_overlay().heat_ticks("coolant_core")).is_equal(0)
	assert_float((v._jackets[0] as FlowLine).heat()).is_less(0.1)


func test_heat_overlay_is_a_still_picture_under_reduced_motion() -> void:
	var v := _view()
	v.apply(_heat_snap(60.0, 1.3, "overload"))
	UiSettings.set_reduced_motion(true)
	v.clock.hold = true
	v.clock.set_phase(0.5)
	v._push_phase()
	assert_bool(v.heat_overlay().moving).is_false()
	assert_bool(v.heat_overlay().overload_ring_visible()).is_true()   # the ring is still drawn, just not turning


func test_compact_strip_keeps_the_heat_overlay_without_text() -> void:
	var v := _view(true)
	v.apply(_heat_snap(170.0, 1.1, "overload"))
	assert_bool(v.heat_overlay().compact).is_true()
	assert_int(v.heat_overlay().lit_segments()).is_greater(0)


func test_containment_fault_draws_a_ring_in_the_full_and_the_compact_view() -> void:
	for compact in [false, true]:
		var v := _view(compact)
		v.apply(_heat_snap(70.0, 0.9, "online", {"fault_active": true}))
		assert_bool(v.heat_overlay().fault_ring_visible()).is_true()
		assert_str(v.heat_overlay().caption()).is_equal("CORE FAULT")
		v.apply(_heat_snap(70.0, 0.9, "online"))
		assert_bool(v.heat_overlay().fault_ring_visible()).is_false()

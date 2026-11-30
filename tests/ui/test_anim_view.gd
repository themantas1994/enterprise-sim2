extends GdUnitTestSuite
## Phase 9 L0: AnimView, the base of the new animated strips. A demo subclass stands in for a real view.

const SET_PATH := "user://test_anim_view_settings.cfg"


class DemoView extends AnimView:
	var paints := 0
	var want := false
	var last_phase := -1.0

	func compute(snap: Dictionary, prev: Dictionary) -> Dictionary:
		return {"n": int(snap.get("n", 0)), "prev_n": int(prev.get("n", -1)), "want": bool(snap.get("want", false))}

	func paint(_model: Dictionary, phase: float) -> void:
		paints += 1
		last_phase = phase

	func wants_particles(m: Dictionary) -> bool:
		return bool(m.get("want", false))


class FakeHost extends Node:
	signal snapshot_ready(snap: Dictionary, prev: Dictionary)
	var snapshot: Dictionary = {}


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _view() -> DemoView:
	var v: DemoView = auto_free(DemoView.new())
	v.size = Vector2(400, 200)
	add_child(v)
	return v


func test_empty_snapshot_is_a_valid_still_model() -> void:
	var v := _view()
	assert_dict(v.model()).is_not_null()
	v.apply({})
	assert_int(int(v.model()["n"])).is_equal(0)


func test_previous_snapshot_defaults_to_the_last_applied_one() -> void:
	var v := _view()
	v.apply({"n": 1})
	v.apply({"n": 2})
	assert_int(int(v.model()["prev_n"])).is_equal(1)
	v.apply({"n": 3}, {"n": 9})
	assert_int(int(v.model()["prev_n"])).is_equal(9)


func test_host_signal_feeds_the_view_and_disconnects() -> void:
	var h: FakeHost = auto_free(FakeHost.new())
	add_child(h)
	var v := _view()
	v.host = h
	h.snapshot_ready.emit({"n": 5}, {"n": 4})
	assert_int(int(v.model()["n"])).is_equal(5)
	assert_int(int(v.model()["prev_n"])).is_equal(4)
	v.host = null
	h.snapshot_ready.emit({"n": 6}, {"n": 5})
	assert_int(int(v.model()["n"])).is_equal(5)


func test_clock_advances_only_while_visible_and_moving() -> void:
	var v := _view()
	v._process(0.6)
	assert_float(v.clock.phase).is_greater(0.2)
	var p := v.clock.phase
	v.visible = false
	v._process(0.6)
	assert_float(v.clock.phase).is_equal(p)
	v.visible = true
	v.clock.hold = true
	v._process(0.6)
	assert_float(v.clock.phase).is_equal(p)
	v.clock.hold = false
	UiSettings.set_reduced_motion(true)
	v._process(0.6)
	assert_float(v.clock.phase).is_equal(p)


func test_paint_gets_the_clock_phase() -> void:
	var v := _view()
	v.clock.set_phase(0.22)
	v.paint(v.model(), v.clock.phase)
	assert_float(v.last_phase).is_equal_approx(0.22, 1e-6)


func test_particle_recipe_is_seeded_and_inside_the_budget() -> void:
	var v := _view()
	var p := v.make_particles(99, 1.0, Color.WHITE)
	v.add_child(p)
	assert_bool(p.use_fixed_seed).is_true()
	assert_int(p.seed).is_equal(AnimView.PARTICLE_SEED)
	assert_int(p.fixed_fps).is_equal(AnimView.PARTICLE_FPS)
	assert_int(p.amount).is_equal(AnimView.PARTICLES_FULL)
	assert_bool(p.emitting).is_false()
	v.compact = true
	assert_int(p.amount).is_equal(AnimView.PARTICLES_COMPACT)
	assert_int(v.particle_budget()).is_equal(AnimView.PARTICLES_COMPACT)


func test_particles_follow_the_model_and_stop_for_every_freeze_rule() -> void:
	var v := _view()
	var p := v.make_particles(10, 1.0, Color.WHITE)
	v.add_child(p)
	v.apply({"want": false})
	assert_bool(p.emitting).is_false()
	v.apply({"want": true})
	assert_bool(p.emitting).is_true()
	assert_int(v.particle_count()).is_equal(10)
	v.perf.degraded = true
	v.refresh_particles()
	assert_bool(p.emitting).is_false()
	assert_bool(p.visible).is_false()
	v.perf.reset()
	v.refresh_particles()
	assert_bool(p.emitting).is_true()
	UiSettings.set_reduced_motion(true)
	assert_bool(p.emitting).is_false()
	UiSettings.set_reduced_motion(false)
	assert_bool(p.emitting).is_true()
	v.visible = false
	assert_bool(p.emitting).is_false()
	v.visible = true
	v.clock.hold = true
	v.refresh_particles()
	assert_float(p.speed_scale).is_equal(0.0)
	assert_bool(p.emitting).is_true()   # a held clock keeps the seeded still instead of stopping


func test_perf_guard_trips_in_process_and_stops_particles() -> void:
	var v := _view()
	var p := v.make_particles(10, 1.0, Color.WHITE)
	v.add_child(p)
	v.apply({"want": true})
	for i in 40:
		v._process(0.1)   # 4 s of 100 ms frames: above 33 ms for longer than 3 s
	assert_bool(v.degraded()).is_true()
	assert_bool(p.emitting).is_false()


func test_reduced_motion_switch_redraws_at_once() -> void:
	var v := _view()
	v.apply({"want": true})
	var n0 := v.paints
	UiSettings.set_reduced_motion(true)
	await await_idle_frame()
	assert_int(v.paints).is_greater(n0)

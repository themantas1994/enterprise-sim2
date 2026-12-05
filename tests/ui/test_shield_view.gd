extends GdUnitTestSuite
## Phase 9 A1: ShieldView builds, applies every state, keeps its particles inside the budget and never sends a command.

const F := preload("res://tests/ui/anim_fixtures.gd")
const SET_PATH := "user://test_shield_view_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _view(compact: bool = false) -> ShieldView:
	var v: ShieldView = auto_free(ShieldView.new())
	v.compact = compact
	v.size = Vector2(640, 160)
	add_child(v)
	return v


func _snap(levels: Dictionary, over: Dictionary = {}) -> Dictionary:
	var s := {"frequency": 500, "modulation": 500, "levels": levels, "weights": {"fore": 0.25, "aft": 0.25, "port": 0.25, "stbd": 0.25},
		"strength": 0.8, "capacity": 1.0, "compensation": true, "compensation_ok": true, "backup_units_used": 0, "borg": {"active": false}}
	s.merge(over, true)
	return F.snap({"ship": {"shields": s}})


const UP := {"fore": 0.8, "aft": 0.8, "port": 0.8, "stbd": 0.8}
const DOWN := {"fore": 0.0, "aft": 0.0, "port": 0.0, "stbd": 0.0}


func test_builds_and_paints_every_state() -> void:
	var v := _view()
	for s: Dictionary in [{}, _snap(DOWN), _snap(UP), _snap(UP, {"backup_units_used": 1}), _snap({"fore": 0.05, "aft": 0.8, "port": 0.8, "stbd": 0.8}), _snap(DOWN, {"capacity": 0.0})]:
		v.apply(s)
		await await_idle_frame()
	assert_str(str(v.model()["state"])).is_equal("lost")


func test_ripple_is_kept_for_the_facing_that_dropped() -> void:
	var v := _view()
	v.apply(_snap(UP))
	assert_array(v.ripple_facings()).is_empty()
	v.apply(_snap({"fore": 0.5, "aft": 0.8, "port": 0.8, "stbd": 0.8}))
	assert_array(v.ripple_facings()).is_equal(["fore"])
	v._process(2.0)   # the ripple lives RIPPLE_SECONDS
	assert_array(v.ripple_facings()).is_empty()


func test_held_clock_keeps_the_ripple() -> void:
	var v := _view()
	v.apply(_snap(UP))
	v.apply(_snap({"fore": 0.5, "aft": 0.8, "port": 0.8, "stbd": 0.8}))
	v.clock.hold = true
	v._process(5.0)
	assert_array(v.ripple_facings()).is_equal(["fore"])


func test_particles_inside_the_budget_and_stopped_by_every_rule() -> void:
	var collapsing := _snap({"fore": 0.03, "aft": 0.8, "port": 0.8, "stbd": 0.8})
	var full := _view(false)
	full.apply(collapsing)
	assert_int(full.particle_count()).is_between(1, AnimView.PARTICLES_FULL)
	var v := _view(true)
	v.apply(_snap(UP))
	assert_int(v.particle_count()).is_equal(0)
	v.apply(collapsing)
	assert_int(v.particle_count()).is_between(1, AnimView.PARTICLES_COMPACT)
	UiSettings.set_reduced_motion(true)
	assert_int(v.particle_count()).is_equal(0)
	assert_bool(v.model()["flicker"]).is_false()   # recomputed at once under reduced motion
	UiSettings.set_reduced_motion(false)
	assert_int(v.particle_count()).is_between(1, AnimView.PARTICLES_COMPACT)
	v.perf.degraded = true
	v.refresh_particles()
	assert_int(v.particle_count()).is_equal(0)
	v.perf.reset()
	v.refresh_particles()
	v.visible = false
	assert_int(v.particle_count()).is_equal(0)


func test_hidden_view_does_not_advance_its_clock() -> void:
	var v := _view()
	v.visible = false
	v._process(1.0)
	assert_float(v.clock.phase).is_equal(0.0)


func test_a_lost_shield_does_not_emit() -> void:
	var v := _view()
	v.apply(_snap(DOWN, {"capacity": 0.0}))
	assert_int(v.particle_count()).is_equal(0)


func test_view_and_model_never_send_a_command() -> void:
	for path: String in ["res://ui/anim/shield_view.gd", "res://ui/anim/shield_model.gd"]:
		var src := FileAccess.get_file_as_string(path)
		assert_bool(src.contains("send(")).override_failure_message(path).is_false()
		assert_bool(src.contains("send_ctl")).override_failure_message(path).is_false()

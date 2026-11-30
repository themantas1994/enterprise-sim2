extends GdUnitTestSuite
## Phase 8 Task 3: AnimClock, the one animation phase accumulator. Wraps at LOOP_SECONDS, frozen under reduced motion or hold.

const SET_PATH := "user://test_anim_clock_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func test_advance_and_wrap() -> void:
	var c := AnimClock.new()
	assert_float(c.phase).is_equal(0.0)
	c.advance(1.2)
	assert_float(c.phase).is_equal(0.5)
	c.advance(1.3)
	assert_float(c.phase).is_equal_approx(0.5 + 1.3 / 2.4 - 1.0, 1e-6)
	assert_bool(c.phase >= 0.0 and c.phase < 1.0).is_true()


func test_reduced_motion_freezes() -> void:
	var c := AnimClock.new()
	UiSettings.set_reduced_motion(true)
	c.advance(1.0)
	assert_float(c.phase).is_equal(0.0)
	assert_bool(c.is_moving()).is_false()
	UiSettings.set_reduced_motion(false)
	assert_bool(c.is_moving()).is_true()
	c.advance(1.2)
	assert_float(c.phase).is_equal(0.5)


func test_hold_and_set_phase() -> void:
	var c := AnimClock.new()
	c.hold = true
	assert_bool(c.is_moving()).is_false()
	c.advance(1.0)
	assert_float(c.phase).is_equal(0.0)
	c.set_phase(0.22)
	assert_float(c.phase).is_equal(0.22)
	c.set_phase(1.25)
	assert_float(c.phase).is_equal(0.25)
	c.set_phase(-0.75)
	assert_float(c.phase).is_equal(0.25)

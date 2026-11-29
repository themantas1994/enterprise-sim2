extends GdUnitTestSuite
## Phase 8 Task 6 (part): PerfGuard, Paulo's automatic downgrade (Q8 B): average frame time above 33 ms for 3 s trips it, once.


func _feed(g: PerfGuard, seconds: float, frame: float) -> void:
	var t := 0.0
	while t < seconds:
		g.feed(frame)
		t += frame


func test_fast_frames_never_degrade() -> void:
	var g := PerfGuard.new()
	_feed(g, 10.0, 1.0 / 60.0)
	assert_bool(g.degraded).is_false()


func test_slow_window_degrades_and_latches() -> void:
	var g := PerfGuard.new()
	_feed(g, 2.5, 0.040)
	assert_bool(g.degraded).is_false()          # the window is not full yet
	_feed(g, 0.7, 0.040)
	assert_bool(g.degraded).is_true()
	_feed(g, 10.0, 0.016)
	assert_bool(g.degraded).is_true()           # stays until reset


func test_exactly_at_the_limit_does_not_trip() -> void:
	var g := PerfGuard.new()
	_feed(g, 6.0, PerfGuard.FRAME_LIMIT_MS / 1000.0)
	assert_bool(g.degraded).is_false()


func test_short_hitch_does_not_trip() -> void:
	var g := PerfGuard.new()
	_feed(g, 1.0, 1.0 / 60.0)
	g.feed(0.5)
	_feed(g, 5.0, 1.0 / 60.0)
	assert_bool(g.degraded).is_false()


func test_one_long_stall_does_not_trip() -> void:
	# A window drag or a panel switch can stall one frame for seconds: it counts as one slow frame, not as 3 s of load.
	var g := PerfGuard.new()
	_feed(g, 1.0, 1.0 / 60.0)
	g.feed(2.5)
	_feed(g, 2.0, 1.0 / 60.0)
	assert_bool(g.degraded).is_false()


func test_sustained_stalls_trip() -> void:
	var g := PerfGuard.new()
	for i in 20:
		g.feed(0.3)
	assert_bool(g.degraded).is_true()


func test_recovering_before_the_window_fills_does_not_trip() -> void:
	var g := PerfGuard.new()
	_feed(g, 1.5, 0.050)
	_feed(g, 8.0, 0.016)
	assert_bool(g.degraded).is_false()


func test_reset_clears() -> void:
	var g := PerfGuard.new()
	_feed(g, 4.0, 0.05)
	assert_bool(g.degraded).is_true()
	g.reset()
	assert_bool(g.degraded).is_false()
	_feed(g, 4.0, 0.016)
	assert_bool(g.degraded).is_false()


func test_ignores_non_positive_deltas() -> void:
	var g := PerfGuard.new()
	g.feed(0.0)
	g.feed(-1.0)
	_feed(g, 5.0, 0.016)
	assert_bool(g.degraded).is_false()

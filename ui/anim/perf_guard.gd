class_name PerfGuard
extends RefCounted
## Automatic downgrade of the core view (Paulo, Q8 B, 2026-11-29; amends design decision C5; ADR 0005 decision 4).
## `feed(delta)` takes the frame time of every frame in which the view is animating. It keeps the last WINDOW_SECONDS of frames;
## once the window is full and the mean frame time is above FRAME_LIMIT_MS, `degraded` latches true (no flapping) until `reset()`.
## One frame counts at most MAX_FRAME_SECONDS, so a single stall (window drag, panel switch) is one slow frame, not 3 s of load.
## FRAME_LIMIT_MS and WINDOW_SECONDS are Paulo's values, not measurements; all three are ledger rows D-ANIM-### (Task 9).

const FRAME_LIMIT_MS := 33.0
const WINDOW_SECONDS := 3.0
const MAX_FRAME_SECONDS := 0.25

var degraded := false
var _frames: Array[float] = []
var _sum := 0.0


func feed(delta: float) -> void:
	if degraded or delta <= 0.0:
		return
	var d := minf(delta, MAX_FRAME_SECONDS)
	_frames.append(d)
	_sum += d
	# Drop the oldest frames while the rest still cover the whole window.
	while _frames.size() > 1 and _sum - _frames[0] >= WINDOW_SECONDS:
		_sum -= _frames.pop_front()
	if _sum >= WINDOW_SECONDS and _sum / float(_frames.size()) * 1000.0 > FRAME_LIMIT_MS:
		degraded = true


func reset() -> void:
	degraded = false
	_frames.clear()
	_sum = 0.0

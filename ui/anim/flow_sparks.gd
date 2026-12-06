class_name FlowSparks
extends Node2D
## Phase 9 A4: short zigzag spark marks along a flow line, drawn at fixed spacing in the line's own coordinates. The still picture (reduced motion or a
## held clock) shows every mark; while moving, each mark flickers on and off with the animation phase. Deterministic: positions depend only on the
## line, the count and the phase. Shape cue of an overloaded or hot conduit, next to the hatching of the line shader.

const FLICKER_STEPS := 3.0
const ON_SHARE := 0.6
const ARM := 12.0                # half length of a mark across the line, in design units

var points := PackedVector2Array()
var count := 0
var phase := 0.0
var flicker := false
var _marks: Array = []           # [position, tangent] of each mark, rebuilt when the points or the count change


func configure(pts: PackedVector2Array) -> void:
	points = pts
	_rebuild()
	queue_redraw()


func set_count(n: int) -> void:
	if n != count:
		count = n
		_rebuild()
		queue_redraw()


func set_phase(p: float, flickering: bool) -> void:
	phase = p
	var changed := flickering != flicker
	flicker = flickering
	if count > 0 and (flicker or changed):
		queue_redraw()


func _rebuild() -> void:
	_marks.clear()
	for i in count:
		_marks.append(point_at(points, (float(i) + 0.5) / float(count)))


## Position and unit tangent at the fraction t (0..1) of the polyline's length.
static func point_at(pts: PackedVector2Array, t: float) -> Array:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	if pts.size() < 2 or total < 0.001:
		return [pts[0] if pts.size() > 0 else Vector2.ZERO, Vector2.RIGHT]
	var want := clampf(t, 0.0, 1.0) * total
	var run := 0.0
	for i in range(1, pts.size()):
		var seg := pts[i].distance_to(pts[i - 1])
		if run + seg >= want and seg > 0.0:
			var dir := (pts[i] - pts[i - 1]) / seg
			return [pts[i - 1] + dir * (want - run), dir]
		run += seg
	var last := pts.size() - 1
	return [pts[last], (pts[last] - pts[last - 1]).normalized()]


## Marks visible right now (all of them in the still picture).
func visible_marks() -> int:
	var n := 0
	for i in count:
		if _on(i):
			n += 1
	return n


func _on(i: int) -> bool:
	if not flicker:
		return true
	return fmod(phase * FLICKER_STEPS + float(i) * 0.37, 1.0) < ON_SHARE


func _draw() -> void:
	for i in count:
		if not _on(i):
			continue
		var pos: Vector2 = _marks[i][0]
		var d: Vector2 = _marks[i][1]
		var n := Vector2(-d.y, d.x)
		draw_polyline(PackedVector2Array([pos - n * ARM, pos - n * ARM * 0.2 + d * 3.0, pos + n * ARM * 0.2 - d * 3.0, pos + n * ARM]), TngTokens.AMBER, 3.5)

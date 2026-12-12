class_name TrendGraph
extends Control
## Phase 10: a rolling line graph with event markers, drawn from a TrendStore series. Static by nature, so reduced motion needs
## nothing more. Lines differ by dash pattern as well as colour; markers differ by shape (command: triangle at the bottom,
## fault: cross at the top, warning: bar at the top, resolved: ring at the top).

const LINE_W := 2.0
const MARK_R := 5.0

var title := ""
var unit_text := ""
## [{name, color, dash (0 = solid, otherwise the dash length in px), values: Array}] drawn on one shared vertical scale.
var lines: Array = []
var ticks: Array = []
var marks: Array = []
var minimum_h := 84.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	custom_minimum_size = Vector2(0, UiScale.dp(minimum_h))


## Replaces the data and redraws. `all_ticks` are the sample ticks shared by every line, `all_marks` the TrendStore markers.
func set_data(all_ticks: Array, series_lines: Array, all_marks: Array) -> void:
	ticks = all_ticks
	lines = series_lines
	marks = all_marks
	queue_redraw()


## {lo, hi}: the vertical range, a little padded and never zero wide.
func value_range() -> Vector2:
	var lo := INF
	var hi := -INF
	for l: Dictionary in lines:
		for v: Variant in l["values"]:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
	if lo == INF:
		return Vector2(0.0, 1.0)
	if hi - lo < 0.001:
		hi = lo + maxf(1.0, absf(lo) * 0.05)
	return Vector2(lo, hi)


func _draw() -> void:
	var font := TngTokens.font()
	var fsz := int(UiScale.fs(12.0))
	var box := Rect2(Vector2(0, fsz + 4.0), size - Vector2(0, fsz + 4.0))
	draw_rect(box, Color(1, 1, 1, 0.06), true)
	draw_rect(box, TngTokens.DIM, false, 1.0)
	draw_string(font, Vector2(2, fsz), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, TngTokens.PEACH)
	var r := value_range()
	draw_string(font, Vector2(size.x - 2, fsz), ("%d–%d %s" % [roundi(r.x), roundi(r.y), unit_text]).strip_edges(), HORIZONTAL_ALIGNMENT_RIGHT, size.x * 0.6, fsz, TngTokens.DIM)
	if ticks.size() < 2:
		draw_string(font, box.position + Vector2(6, box.size.y * 0.5), "COLLECTING DATA", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, TngTokens.DIM)
		return
	var t0 := float(ticks[0])
	var span := maxf(1.0, float(ticks[ticks.size() - 1]) - t0)
	for l: Dictionary in lines:
		var pts := PackedVector2Array()
		var vals: Array = l["values"]
		var n := mini(vals.size(), ticks.size())
		for i in n:
			var x := box.position.x + (float(ticks[ticks.size() - n + i]) - t0) / span * box.size.x
			var y := box.end.y - 3.0 - (float(vals[i]) - r.x) / (r.y - r.x) * (box.size.y - 6.0)
			pts.append(Vector2(x, y))
		if pts.size() < 2:
			continue
		var dash := float(l.get("dash", 0.0))
		if dash <= 0.0:
			draw_polyline(pts, l["color"], LINE_W, true)
		else:
			for i in range(1, pts.size()):
				draw_dashed_line(pts[i - 1], pts[i], l["color"], LINE_W, dash)
	for m: Dictionary in marks:
		var mt := float(m["tick"])
		if mt < t0 or mt > t0 + span:
			continue
		var mx := box.position.x + (mt - t0) / span * box.size.x
		var kind := str(m["kind"])
		var col := TngTokens.LAVENDER if kind == "command" else (TngTokens.RED if kind == "fault" else (TngTokens.PEACH if kind == "warning" else TngTokens.PALE_BLUE))
		draw_line(Vector2(mx, box.position.y), Vector2(mx, box.end.y), Color(col, 0.35), 1.0)
		var y_top := box.position.y + MARK_R + 1.0
		var y_bot := box.end.y - MARK_R - 1.0
		match kind:
			"command":
				draw_colored_polygon(PackedVector2Array([Vector2(mx - MARK_R, y_bot + MARK_R), Vector2(mx + MARK_R, y_bot + MARK_R), Vector2(mx, y_bot - MARK_R)]), col)
			"fault":
				draw_line(Vector2(mx - MARK_R, y_top - MARK_R), Vector2(mx + MARK_R, y_top + MARK_R), col, 2.0)
				draw_line(Vector2(mx - MARK_R, y_top + MARK_R), Vector2(mx + MARK_R, y_top - MARK_R), col, 2.0)
			"warning":
				draw_rect(Rect2(mx - 2.0, y_top - MARK_R, 4.0, MARK_R * 2.0), col, true)
			_:
				draw_arc(Vector2(mx, y_top), MARK_R, 0.0, TAU, 12, col, 2.0)

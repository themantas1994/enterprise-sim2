class_name FieldView
extends AnimView
## Phase 9 A5: the SIF and IDF field display. FieldModel gives the facts; this node paints them with `_draw` primitives and the AnimClock
## phase. Left: an original top-view silhouette of the two hulls (primary saucer, secondary hull), each with an outer SIF outline and an
## inner IDF outline: strength is the outline weight, its style (solid, dashed, dotted) and a pulse (whole cycles per loop, more when the
## state is worse; held still under reduced motion), a degraded hull draws dashed and thinner. Right: generator marks (filled working,
## hollow lost), the backup state, a stepped failure ladder 0..3 and the acceleration and speed limits. No particles (budget 0), never
## sends a command. Tuning constants: ledger rows D-ANIM-037 to D-ANIM-041.

const PULSE_DEPTH := 0.18            # outline weight swing of the pulse (share of the weight), D-ANIM-038
const LOST_RING_CYCLES := 2.0        # ring cycles per loop on a newly lost generator mark, D-ANIM-038
const MARK_DP := 8.0                 # generator mark radius, D-ANIM-039
const STEP_DP := Vector2(16.0, 6.0)  # ladder step width and height increment, D-ANIM-040
const HULL_GAP_DP := 5.0             # distance between the SIF and IDF outlines, D-ANIM-041

var _prev_kept := {}


func compute(snap_data: Dictionary, prev: Dictionary) -> Dictionary:
	_prev_kept = prev
	return FieldModel.view(snap_data, prev, {"reduced": UiSettings.reduced_motion, "degraded": perf.degraded})


func _on_setting(key: String) -> void:
	if key == "reduced_motion":
		_m = compute(_snap, _prev_kept)
	super._on_setting(key)


func _tone(state: String) -> Color:
	match state:
		"normal":
			return TngTokens.PALE_BLUE
		"stressed":
			return TngTokens.AMBER
		"failed", "lost":
			return TngTokens.RED
	return TngTokens.DIM


func _outline(pts: PackedVector2Array, color: Color, w: float, style: String) -> void:
	match style:
		"solid":
			draw_polyline(pts, color, w)
		"dashed":
			AnimDraw.dashed_line(self, pts, color, w, UiScale.dp(10.0), UiScale.dp(6.0))
		_:
			AnimDraw.dashed_line(self, pts, color, maxf(1.5, w), UiScale.dp(2.0), UiScale.dp(6.0))


static func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(41):
		var a := TAU * float(i) / 40.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func paint(m: Dictionary, phase: float) -> void:
	if m.is_empty():
		return
	var state := str(m["state"])
	var tone := _tone(state)
	var zone := minf(size.x * 0.5, size.y * 1.3)
	var r := maxf(8.0, minf(zone * 0.5, size.y * 0.5) - UiScale.dp(8.0))
	var c := Vector2(zone * 0.5, size.y * 0.5)
	var gap := UiScale.dp(HULL_GAP_DP)
	var live := not perf.degraded and not UiSettings.reduced_motion and bool(m["pulse"])
	var k := float(m["pulses"])
	var swing := 1.0 + (PULSE_DEPTH * sin(phase * TAU * k) if live else 0.0)
	var hulls: Dictionary = m["hulls"]
	# primary hull: saucer; secondary hull: a rounded body below it
	var shapes := {
		"primary": [c + Vector2(0.0, -0.40 * r), 0.72 * r, 0.40 * r],
		"secondary": [c + Vector2(0.0, 0.52 * r), 0.22 * r, 0.40 * r],
	}
	for h: String in ["primary", "secondary"]:
		var hm: Dictionary = hulls[h]
		var sp: Array = shapes[h]
		for pass_i in range(2):                         # 0: SIF outer outline, 1: IDF inner outline
			var grow := gap if pass_i == 0 else -gap * 0.2
			var w := float(hm["sif_weight" if pass_i == 0 else "idf_weight"]) * swing
			var style := str(hm["sif_style" if pass_i == 0 else "idf_style"])
			var col := tone if pass_i == 0 else Color(tone, 0.75)
			var pts: PackedVector2Array
			if h == "primary":
				pts = _ellipse(sp[0], float(sp[1]) + grow, float(sp[2]) + grow)
			else:
				var cc: Vector2 = sp[0]
				pts = AnimDraw.round_rect(Rect2(cc - Vector2(float(sp[1]) + grow, float(sp[2]) + grow), Vector2(float(sp[1]) + grow, float(sp[2]) + grow) * 2.0), 0.18 * r)
			_outline(pts, col, UiScale.dp(w) * 0.6 if pass_i == 0 else UiScale.dp(w) * 0.45, style)
	# labels on the figure: which outline is which
	AnimDraw.text(self, c + Vector2(-AnimDraw.text_w("SIF") * 0.5, -0.40 * r - AnimDraw.text_h() * 1.0), "SIF", TngTokens.TEXT)
	AnimDraw.text(self, c + Vector2(-AnimDraw.text_w("IDF") * 0.5, -0.40 * r), "IDF", Color(TngTokens.TEXT, 0.8))
	_draw_column(m, zone, phase, tone)


func _marks(origin: Vector2, marks: Array, newly: bool, phase: float) -> void:
	var rad := UiScale.dp(MARK_DP)
	for i in range(marks.size()):
		var p := origin + Vector2(rad + float(i) * rad * 2.6, 0.0)
		if bool(marks[i]):
			draw_circle(p, rad * 0.8, TngTokens.PALE_BLUE)
		else:                                        # lost: hollow, with a cross
			draw_arc(p, rad * 0.8, 0.0, TAU, 20, TngTokens.RED, maxf(1.5, UiScale.dp(1.6)))
			draw_line(p + Vector2(-rad * 0.45, -rad * 0.45), p + Vector2(rad * 0.45, rad * 0.45), TngTokens.RED, 1.5)
			draw_line(p + Vector2(rad * 0.45, -rad * 0.45), p + Vector2(-rad * 0.45, rad * 0.45), TngTokens.RED, 1.5)
			if newly and not UiSettings.reduced_motion:
				var q := fposmod(phase * LOST_RING_CYCLES, 1.0)
				draw_arc(p, rad * (0.9 + q), 0.0, TAU, 20, Color(TngTokens.RED, 1.0 - q), 1.5)


func _draw_column(m: Dictionary, zone: float, phase: float, tone: Color) -> void:
	var x := zone + UiScale.dp(14.0)
	var th := AnimDraw.text_h()
	var row := th + UiScale.dp(3.0)
	var y := UiScale.dp(4.0)
	var avail := maxf(10.0, size.x - x - UiScale.dp(8.0))
	var state := str(m["state"])
	var head := {"idle": "FIELDS OFF", "normal": "FIELDS NOMINAL", "stressed": "FIELDS STRAINED", "failed": "FIELDS FAILING", "lost": "FIELDS LOST"}.get(state, "FIELDS") as String
	var level := {"normal": "ok", "stressed": "caution", "failed": "alarm", "lost": "alarm"}.get(state, "off") as String
	TngTokens.draw_marker(self, level, Vector2(x + UiScale.dp(7.0), y + th * 0.5), UiScale.dp(7.0), tone)
	AnimDraw.text(self, Vector2(x + UiScale.dp(20.0), y), head, tone, HORIZONTAL_ALIGNMENT_LEFT, avail - UiScale.dp(20.0))
	y += row
	for sys: String in ["sif", "idf"]:
		var lost: int = m[sys + "_lost"]
		var total: int = (m[sys + "_marks"] as Array).size()
		var t := "%s %d%%  LOST %d/%d" % [sys.to_upper(), roundi(float(m[sys]) * 100.0), lost, total]
		AnimDraw.text(self, Vector2(x, y), t, TngTokens.TEXT, HORIZONTAL_ALIGNMENT_LEFT, avail)
		var tw := AnimDraw.text_w(t)
		var mw := float(total) * UiScale.dp(MARK_DP) * 2.6
		if avail >= tw + mw + UiScale.dp(12.0):         # marks beside the text when there is room, else on their own row
			_marks(Vector2(x + tw + UiScale.dp(12.0), y + th * 0.5), m[sys + "_marks"], bool(m["new_lost"]), phase)
			y += row
		else:
			y += row
			_marks(Vector2(x, y + UiScale.dp(MARK_DP) * 0.6), m[sys + "_marks"], bool(m["new_lost"]), phase)
			y += UiScale.dp(MARK_DP) * 1.6
	if y + row <= size.y:
		var bt := ""
		if bool(m["sif_backup"]) or bool(m["idf_backup"]):
			bt = "BACKUP IN USE"
		elif int(m["sif_lost"]) > 0 or int(m["idf_lost"]) > 0:
			bt = "NO BACKUP LEFT"
		else:
			bt = "BACKUP SIF %d IDF %d" % [int(m["sif_backup_left"]), int(m["idf_backup_left"])]
		AnimDraw.text(self, Vector2(x, y), bt, TngTokens.AMBER if bt != "BACKUP SIF %d IDF %d" % [int(m["sif_backup_left"]), int(m["idf_backup_left"])] else TngTokens.TEXT, HORIZONTAL_ALIGNMENT_LEFT, avail)
		y += row
	_draw_ladder(m, Vector2(x, y), avail)


## The failure ladder as four rising steps; steps up to the current level are filled. Beside it: acceleration and speed limit.
func _draw_ladder(m: Dictionary, at: Vector2, avail: float) -> void:
	var ladder: int = m["ladder"]
	var stw := UiScale.dp(STEP_DP.x)
	var inc := UiScale.dp(STEP_DP.y)
	var base := minf(size.y - UiScale.dp(3.0), at.y + inc * 4.0)
	for i in range(4):
		var rect := Rect2(Vector2(at.x + float(i) * (stw + 2.0), base - inc * float(i + 1)), Vector2(stw, inc * float(i + 1)))
		if i <= ladder and ladder > 0:
			draw_rect(rect, TngTokens.RED if i >= 2 else TngTokens.AMBER)
		else:
			draw_rect(rect, TngTokens.DIM, false, maxf(1.5, UiScale.dp(1.5)))
	var tx := at.x + 4.0 * (stw + 2.0) + UiScale.dp(8.0)
	var w := maxf(10.0, at.x + avail - tx)
	var ty := base - inc * 4.0
	AnimDraw.text(self, Vector2(tx, ty), "LADDER %d" % ladder, TngTokens.TEXT, HORIZONTAL_ALIGNMENT_LEFT, w)
	if ty + AnimDraw.text_h() * 2.0 <= size.y:
		AnimDraw.text(self, Vector2(tx, ty + AnimDraw.text_h()), "ACCEL %d%%  LIMIT %d%%" % [roundi(float(m["accel_ratio"]) * 100.0), roundi(float(m["speed_limit"]) * 100.0)], TngTokens.TEXT, HORIZONTAL_ALIGNMENT_LEFT, w)

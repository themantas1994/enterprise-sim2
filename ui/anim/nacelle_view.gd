class_name NacelleView
extends AnimView
## Phase 9 A6: the nacelle, injector and warp field display (top view, fore to the right). NacelleModel gives the facts; this node paints
## them with `_draw` primitives and the AnimClock phase. Per nacelle: 18 coil cells (lit = working, hollow = lost), plasma flow as chevrons
## that drift along the nacelle, a tick strip with the injector pulses (tick count and spacing from the real rate, tick width from the real
## open time: still marks, one tick brightens in turn while moving), coil heat as outline style (solid, double, dashed heavy) and an
## injector alarm as a triangle icon; a released or torn nacelle is a dashed outline with hollow coils. Behind them the warp field bubble
## grows with the warp factor (dashed when the ship is torn or a nacelle is gone). No particles (budget 0), never sends a command.
## Tuning constants: ledger rows D-ANIM-042 to D-ANIM-046.

const BAR_DP := 20.0                 # nacelle body height, D-ANIM-043
const TICK_DP := 8.0                 # widest injector tick (the longest safe open time), D-ANIM-044
const CHEVRON_DP := 11.0             # chevron height, D-ANIM-045
const RIPPLE_CYCLES := 1.0           # field bubble breathing cycles per loop, D-ANIM-046

var _prev_kept := {}


func compute(snap_data: Dictionary, prev: Dictionary) -> Dictionary:
	_prev_kept = prev
	return NacelleModel.view(snap_data, prev, {"reduced": UiSettings.reduced_motion, "degraded": perf.degraded})


func _on_setting(key: String) -> void:
	if key == "reduced_motion":
		_m = compute(_snap, _prev_kept)
	super._on_setting(key)


func _heat_color(heat: float) -> Color:
	if heat >= NacelleModel.HEAT_ALARM:
		return TngTokens.RED
	return TngTokens.AMBER if heat >= NacelleModel.HEAT_CAUTION else TngTokens.PALE_BLUE


func paint(m: Dictionary, phase: float) -> void:
	if m.is_empty():
		return
	var th := AnimDraw.text_h()
	var label_w := maxf(AnimDraw.text_w("STBD 18/18"), AnimDraw.text_w("100 HZ 53 NS")) + UiScale.dp(10.0)
	var x0 := minf(label_w, size.x * 0.4)
	var x1 := size.x - UiScale.dp(8.0)
	var live := bool(m["sweep"]) and not perf.degraded and not UiSettings.reduced_motion
	_draw_bubble(m, x0, x1, phase, live)
	var ys := {"port": size.y * 0.27, "stbd": size.y * 0.73}
	for side: String in NacelleModel.SIDES:
		_draw_side(side, m["sides"][side], ys[side], x0, x1, phase, live, th)
	_draw_center(m, th)


func _draw_bubble(m: Dictionary, x0: float, x1: float, phase: float, live: bool) -> void:
	var b := float(m["bubble"])
	var style := str(m["bubble_style"])
	if style == "none":
		return
	var c := Vector2((x0 + x1) * 0.5, size.y * 0.5)
	var col := Color(TngTokens.LAVENDER, 0.9)
	var w := maxf(1.5, UiScale.dp(2.0))
	var breathe := 1.0 - (0.05 * (0.5 + 0.5 * sin(phase * TAU * RIPPLE_CYCLES)) if live else 0.0)
	for i in range(2):
		var k := 1.0 if i == 0 else 0.9
		if i == 1 and not live:
			continue
		var pts := PackedVector2Array()
		var rx := (x1 - x0) * 0.5 * b * k * breathe
		var ry := size.y * 0.47 * b * k * breathe
		for j in range(49):
			var a := TAU * float(j) / 48.0
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		if style == "dashed":
			AnimDraw.dashed_line(self, pts, col, w, UiScale.dp(8.0), UiScale.dp(7.0))
		else:
			draw_polyline(pts, Color(col, 1.0 if i == 0 else 0.45), w)


func _draw_side(side: String, sm: Dictionary, cy: float, x0: float, x1: float, phase: float, live: bool, th: float) -> void:
	var bh := UiScale.dp(BAR_DP)
	var bar := Rect2(Vector2(x0, cy - bh * 0.5), Vector2(x1 - x0, bh))
	var attached: bool = sm["attached"]
	var tone := _heat_color(float(sm["heat"])) if attached else Color(TngTokens.DIM, 1.0)
	var heat_style := str(sm["heat_style"])
	# coil cells
	var cw := bar.size.x / float(NacelleModel.COILS)
	var coils: Array = sm["coils"]
	for i in range(NacelleModel.COILS):
		var cell := Rect2(bar.position + Vector2(float(i) * cw + 1.0, 2.0), Vector2(maxf(1.0, cw - 2.0), bar.size.y - 4.0))
		if bool(coils[i]):
			draw_rect(cell, Color(TngTokens.PEACH, 0.9))
		else:
			draw_rect(cell, Color(TngTokens.DIM, 1.0), false, 1.5)
	# outline: heat by style, a released nacelle dashed
	var pts := AnimDraw.round_rect(bar.grow(UiScale.dp(2.0)), bh * 0.35)
	if not attached:
		AnimDraw.dashed_line(self, pts, tone, UiScale.dp(2.0), UiScale.dp(9.0), UiScale.dp(6.0))
	elif heat_style == "dashed":
		AnimDraw.dashed_line(self, pts, tone, UiScale.dp(3.0), UiScale.dp(10.0), UiScale.dp(4.0))
	else:
		draw_polyline(pts, tone, UiScale.dp(2.0))
		if heat_style == "double":
			draw_polyline(AnimDraw.round_rect(bar.grow(UiScale.dp(5.0)), bh * 0.5), tone, 1.5)
	# plasma flow chevrons above the bar, drifting aft to fore
	var n: int = sm["chevrons"]
	if n > 0:
		var gap := (x1 - x0) / float(NacelleModel.CHEVRONS_MAX + 1)
		var off := phase * gap if live else 0.0
		var ch := UiScale.dp(CHEVRON_DP)
		for i in range(n):
			var px := x0 + gap * 0.5 + float(i) * gap + off
			if px > x1 - ch:
				px -= gap * float(n)
			AnimDraw.chevron(self, Vector2(px, bar.position.y - UiScale.dp(11.0)), ch, Color(TngTokens.PALE_BLUE, 0.95), maxf(1.5, UiScale.dp(1.8)))
	# injector tick strip below the bar
	var ty := bar.end.y + UiScale.dp(10.0)
	draw_line(Vector2(x0, ty + UiScale.dp(5.0)), Vector2(x1, ty + UiScale.dp(5.0)), Color(TngTokens.DIM, 1.0), 1.0)
	var ticks: int = sm["ticks"]
	if ticks > 0:
		var strip := x1 - x0
		var sp := float(sm["tick_spacing"]) * strip
		var tw := maxf(1.5, float(sm["tick_width"]) * UiScale.dp(TICK_DP))
		var hot := int(floor(phase * float(ticks))) if live else -1
		for i in range(ticks):
			var tx := x0 + sp * (float(i) + 0.5)
			var h := UiScale.dp(10.0) if i == hot else UiScale.dp(7.0)
			var col := TngTokens.RED if bool(sm["alarm"]) else (TngTokens.TEXT if i == hot else Color(TngTokens.PEACH, 0.95))
			draw_rect(Rect2(tx - tw * 0.5, ty + UiScale.dp(5.0) - h, tw, h), col)
	if bool(sm["alarm"]):                         # an injector open too long: a triangle with a bar, beside the ticks
		var c := Vector2(x1 - UiScale.dp(8.0), ty + UiScale.dp(2.0))
		var r := UiScale.dp(7.0)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -r), c + Vector2(r, r), c + Vector2(-r, r)]), TngTokens.RED)
		draw_rect(Rect2(c + Vector2(-1.0, -r * 0.2), Vector2(2.0, r * 0.7)), TngTokens.BLACK)
	# labels, left column
	var name_text := "%s %d/%d" % [side.to_upper(), int(sm["coils_ok"]), NacelleModel.COILS] if attached else "%s RELEASED" % side.to_upper()
	AnimDraw.text(self, Vector2(UiScale.dp(4.0), cy - th), name_text, TngTokens.TEXT if attached else TngTokens.RED, HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, x0 - UiScale.dp(8.0)))
	var inj := "INJ CLOSED" if bool(sm["closed"]) else "%d HZ %d NS" % [roundi(float(sm["inj_hz"])), roundi(float(sm["inj_open_ns"]))]
	if attached:
		AnimDraw.text(self, Vector2(UiScale.dp(4.0), cy), inj, Color(TngTokens.TEXT, 0.85), HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, x0 - UiScale.dp(8.0)))


func _draw_center(m: Dictionary, th: float) -> void:
	var label_w := maxf(AnimDraw.text_w("STBD 18/18"), AnimDraw.text_w("100 HZ 53 NS")) + UiScale.dp(10.0)
	var x0 := minf(label_w, size.x * 0.4)
	var t := "WARP %.1f" % float(m["warp"])
	var shape := str(m["shape"])
	if shape != "intact":
		t += " " + shape.to_upper()
	if str(m["retune"]) == "retuning":
		t += " RETUNE"
	var state := str(m["state"])
	var tone := {"normal": TngTokens.PALE_BLUE, "stressed": TngTokens.AMBER, "failed": TngTokens.RED, "lost": TngTokens.RED}.get(state, TngTokens.DIM) as Color
	# the words may run past the label column (the shape and retune words are the cue): never clipped to "WARP 6.0 TO"
	var w := minf(maxf(x0 - UiScale.dp(8.0), AnimDraw.text_w(t) + UiScale.dp(6.0)), size.x * 0.6)
	AnimDraw.text(self, Vector2(UiScale.dp(4.0), size.y * 0.5 - th * 0.5), t, tone, HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, w))
	var lim: Dictionary = m.get("limit", {})
	var words := NacelleModel.limit_text(lim)   # Phase 10: throttleback, purge and recovery as words, with a bracket shape for a held limit
	if words != "":
		var lt := TngTokens.RED if str(lim["kind"]) == "purge" else (TngTokens.AMBER if str(lim["kind"]) == "throttled" else TngTokens.PALE_BLUE)
		AnimDraw.text(self, Vector2(UiScale.dp(4.0), size.y * 0.5 + th * 0.6), "[ " + words + " ]", lt, HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, AnimDraw.text_w(words) + UiScale.dp(28.0)))

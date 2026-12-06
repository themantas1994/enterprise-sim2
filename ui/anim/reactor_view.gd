class_name ReactorView
extends AnimView
## Phase 9 A3: the fusion reactor strip of the Impulse panel. Draws the impulse engines (4 main, 2 x 2 saucer, 3 reaction chambers each), the 4 spare chamber
## modules and the 2 auxiliary fusion generators from a ReactorModel result: start-up (a ring that pulses), output glow (lamp fill and halo), overload past the
## rating (a dashed ring that turns, "!" marks), failure (a crossed hollow engine) and loss (hatching over the group). Every state also shows by shape and words, never
## by colour alone. No particles (budget 0). Tuning: ledger rows D-ANIM-110 to D-ANIM-114.

const DESIGN := Vector2(760.0, 216.0)
const ENGINE := Vector2(80.0, 96.0)
const ENGINE_GAP := 10.0
const GROUP_GAP := 20.0
const TOP := 24.0
const LAMP_R := 10.0
const FONT := 17
const DASH := 12.0
const PULSE_STEPS := 2.0


func _init() -> void:
	strip_height_dp = 240.0      # eight engines, spares and generators in one strip: taller than the default so the words stay readable


func compute(snap: Dictionary, prev: Dictionary) -> Dictionary:
	return ReactorModel.view(snap, prev)


# ---------------------------------------------------------------- queries (tests)

func group_level(i: int) -> String:
	return str(((_m.get("groups", []) as Array)[i] as Dictionary).get("level", "idle")) if i < (_m.get("groups", []) as Array).size() else ""


## Lit chamber lamps of a group: every chamber of every working engine while the group glows, else 0.
func lit_lamps(i: int) -> int:
	var groups: Array = _m.get("groups", [])
	if i >= groups.size():
		return 0
	var g: Dictionary = groups[i]
	if float(g["glow"]) <= 0.0:
		return 0
	var n := 0
	for e: Dictionary in g["engines"]:
		if bool(e["ok"]):
			n += (e["chambers"] as Array).size()
	return n


func failed_engines(i: int) -> int:
	var groups: Array = _m.get("groups", [])
	var n := 0
	if i < groups.size():
		for e: Dictionary in (groups[i] as Dictionary)["engines"]:
			if not bool(e["ok"]):
				n += 1
	return n


func overload_ring(i: int) -> bool:
	var groups: Array = _m.get("groups", [])
	return i < groups.size() and bool((groups[i] as Dictionary)["overload"])


func spare_states() -> Array:
	var out: Array = []
	for s: Dictionary in _m.get("spares", []):
		out.append(s["state"])
	return out


# ---------------------------------------------------------------- drawing

static func _level_color(level: String) -> Color:
	match level:
		"stressed":
			return TngTokens.AMBER
		"failed", "lost":
			return TngTokens.RED
		"idle":
			return TngTokens.LAVENDER
	return TngTokens.PEACH


func paint(m: Dictionary, phase: float) -> void:
	var groups: Array = m.get("groups", [])
	if groups.is_empty() or size.x < 2.0 or size.y < 2.0:
		return
	var s := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	var origin := (size - DESIGN * s) * 0.5
	draw_set_transform(origin, 0.0, Vector2(s, s))
	var moving := clock.is_moving() and not perf.degraded
	var x := 0.0
	for g: Dictionary in groups:
		x = _paint_group(g, x, phase, moving)
		x += GROUP_GAP
	_paint_bottom(m, phase, moving)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _paint_group(g: Dictionary, x0: float, phase: float, moving: bool) -> float:
	var level := str(g["level"])
	var col := _level_color(level)
	var glow := float(g["glow"])
	var engines: Array = g["engines"]
	var width := float(engines.size()) * (ENGINE.x + ENGINE_GAP) - ENGINE_GAP
	draw_string(TngTokens.font(), Vector2(x0, 14.0), str(g["label"]), HORIZONTAL_ALIGNMENT_LEFT, maxf(width, 120.0), FONT, TngTokens.TEXT)
	for i in engines.size():
		var e: Dictionary = engines[i]
		var ex := x0 + float(i) * (ENGINE.x + ENGINE_GAP)
		var rect := Rect2(ex, TOP, ENGINE.x, ENGINE.y)
		var st := str(e["state"])
		var ok := bool(e["ok"])
		# the engine body: solid outline, dashed when cold or in standby, doubled when overloaded
		draw_rect(rect, TngTokens.DIM if (st == "cold" or not ok) else col, false, 3.0 if st != "overload" else 5.0)
		for k in (e["chambers"] as Array).size():
			var c := Vector2(ex + ENGINE.x * 0.5, TOP + 22.0 + float(k) * 26.0)
			_paint_lamp(c, st, glow, ok, phase, moving, col)
		if not ok:
			draw_line(rect.position, rect.end, TngTokens.RED, 4.0)          # a failed engine: hollow, crossed
			draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), TngTokens.RED, 4.0)
	if level == "lost":
		_hatch(Rect2(x0, TOP, width, ENGINE.y), TngTokens.RED)
	if bool(g["overload"]):
		var shift := phase * DASH * 2.0 if moving else 0.0
		for i in engines.size():
			if bool((engines[i] as Dictionary)["ok"]):
				_dashed_rect(Rect2(x0 + float(i) * (ENGINE.x + ENGINE_GAP), TOP, ENGINE.x, ENGINE.y).grow(7.0), TngTokens.RED, shift)
		draw_string(TngTokens.font(), Vector2(x0 + width - 14.0, TOP - 3.0), "!", HORIZONTAL_ALIGNMENT_LEFT, 20.0, FONT + 4, TngTokens.RED)
	var word := "%d/%d  %d MW" % [int(g["working"]), int(g["total"]), roundi(float(g["output_mw"]))]
	if level == "failed" or level == "lost":
		word = level.to_upper()
	elif level == "idle":
		word = str(g["state"]).to_upper()
	draw_string(TngTokens.font(), Vector2(x0, TOP + ENGINE.y + 26.0), word, HORIZONTAL_ALIGNMENT_LEFT, maxf(width, 120.0), FONT, col)
	return x0 + width


func _paint_lamp(c: Vector2, st: String, glow: float, ok: bool, phase: float, moving: bool, col: Color) -> void:
	if not ok:
		draw_arc(c, LAMP_R, 0.0, TAU, 16, TngTokens.DIM, 2.0)
		return
	match st:
		"starting":
			var pulse := 0.5 + 0.5 * sin(phase * TAU * PULSE_STEPS) if moving else 1.0
			draw_arc(c, LAMP_R * (0.7 + 0.3 * pulse), 0.0, TAU, 16, col, 3.0)       # a ring, not a disc: the start-up shape
		"standby":
			draw_arc(c, LAMP_R, 0.0, TAU, 16, col, 2.0)
			draw_circle(c, LAMP_R * 0.35, col)
		"online", "overload":
			draw_circle(c, LAMP_R * clampf(0.5 + glow * 0.5, 0.5, 1.15), col)
			if st == "overload":
				draw_arc(c, LAMP_R + 4.0, 0.0, TAU, 16, TngTokens.RED, 2.0)
		_:
			draw_arc(c, LAMP_R, 0.0, TAU, 16, TngTokens.DIM, 2.0)                     # cold: a dim ring


## A dashed rectangle; `shift` slides the dashes along it (0 in the still picture).
func _dashed_rect(r: Rect2, color: Color, shift: float) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	var run := -shift
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[i + 1]
		var len := a.distance_to(b)
		var d := (b - a) / len
		var t := fposmod(run, DASH) - DASH
		while t < len:
			var t0 := maxf(t, 0.0)
			var t1 := minf(t + DASH * 0.55, len)
			if t1 > t0:
				draw_line(a + d * t0, a + d * t1, color, 3.0)
			t += DASH
		run += len


func _hatch(r: Rect2, color: Color) -> void:
	# diagonal lines of slope -1 clipped to the rectangle (a line from the top edge down and to the left)
	var k := 0.0
	while k < r.size.x + r.size.y:
		var t0 := maxf(0.0, k - r.size.x)
		var t1 := minf(r.size.y, k)
		if t1 > t0:
			draw_line(Vector2(r.position.x + k - t0, r.position.y + t0), Vector2(r.position.x + k - t1, r.position.y + t1), color, 2.0)
		k += 12.0


func _paint_bottom(m: Dictionary, phase: float, moving: bool) -> void:
	var y := TOP + ENGINE.y + 62.0
	draw_string(TngTokens.font(), Vector2(0.0, y - 6.0), "SPARE CHAMBER MODULES", HORIZONTAL_ALIGNMENT_LEFT, 230.0, FONT, TngTokens.TEXT)
	var i := 0
	for sp: Dictionary in m.get("spares", []):
		var r := Rect2(240.0 + float(i) * 34.0, y - 22.0, 26.0, 26.0)
		var st := str(sp["state"])
		match st:
			"hot_standby":
				draw_rect(r, TngTokens.PEACH, true)
			"failed":
				draw_rect(r, TngTokens.RED, false, 3.0)
				draw_line(r.position, r.end, TngTokens.RED, 3.0)
			_:
				draw_rect(r, TngTokens.DIM, false, 3.0)
		i += 1
	draw_string(TngTokens.font(), Vector2(420.0, y - 6.0), "AUX FUSION", HORIZONTAL_ALIGNMENT_LEFT, 110.0, FONT, TngTokens.TEXT)
	var j := 0
	for a: Dictionary in m.get("aux", []):
		var c := Vector2(556.0 + float(j) * 44.0, y - 9.0)
		var lvl := str(a["level"])
		match lvl:
			"normal", "stressed":
				draw_circle(c, 7.0 + 6.0 * clampf(float(a["glow"]), 0.0, 1.25), _level_color(lvl))
			"failed":
				draw_arc(c, 11.0, 0.0, TAU, 16, TngTokens.RED, 3.0)
				draw_line(c + Vector2(-9, -9), c + Vector2(9, 9), TngTokens.RED, 3.0)
			_:
				draw_arc(c, 11.0, 0.0, TAU, 16, TngTokens.DIM, 3.0)
		j += 1
	if float(m.get("total_mw", 0.0)) > 0.0:
		draw_string(TngTokens.font(), Vector2(640.0, y - 6.0), "%d MW" % roundi(float(m["total_mw"])), HORIZONTAL_ALIGNMENT_LEFT, 120.0, FONT, TngTokens.TEXT)

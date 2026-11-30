class_name DeflectorView
extends AnimView
## Phase 9 A7: the navigational deflector beam strip of the Deflector panel. Left: the dish with one to three emitter marks (a lost generator
## is a dashed mark with a cross), the beam whose length and width follow the output percent and whose tilt follows the steering angle, and
## a steering scale with its pointer; Bussard collectors with chevrons (and, while collecting, CPU particles) streaming into them. Right: the
## output scale with the blind line (55 percent wide, 70 narrow: D-NAVD-010, D-NAVD-015) and the three sensors (hollow ring when blind,
## dashed when lost). Reads snapshots only and never sends a command. Layout constants: ledger rows D-ANIM-065 to D-ANIM-068.

const SPLIT := 0.50                 # D-ANIM-065: share of the width taken by the dish and beam; the rest is the scale and sensors
const DISH_R := 0.30                # D-ANIM-065: dish radius as a share of the strip height
const SENSOR_LABEL := {"sensor_subspace": "SUB", "sensor_gravimetric": "GRV", "sensor_longrange": "LNG"}
const FLICKER_CYCLES := 5.0         # D-ANIM-066: flicker cycles per clock loop
const PARTICLE_LIFE := 1.6          # D-ANIM-067

var _stream: CPUParticles2D


func _init() -> void:
	super._init()
	_stream = make_particles(DeflectorBeamModel.BUSSARD_PARTICLES, PARTICLE_LIFE, TngTokens.PALE_BLUE)
	_stream.direction = Vector2(-1, 0)
	_stream.spread = 8.0
	_stream.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_stream.scale_amount_min = 0.5
	_stream.scale_amount_max = 0.8
	add_child(_stream)
	resized.connect(_layout)
	_layout()


func compute(snap: Dictionary, prev: Dictionary) -> Dictionary:
	return DeflectorBeamModel.view(snap, prev, {"reduced": UiSettings.reduced_motion, "degraded": perf.degraded, "hidden": not is_visible_in_tree()})


func wants_particles(m: Dictionary) -> bool:
	return int(m.get("particles", 0)) > 0


func _layout() -> void:
	if _stream == null:
		return
	var left_w := size.x * SPLIT
	var top := UiScale.dp(6.0)
	var h := size.y - 2.0 * top
	var cy := top + h * 0.42
	_stream.position = Vector2(left_w - UiScale.dp(8.0), cy)
	_stream.emission_rect_extents = Vector2(UiScale.dp(4.0), h * 0.30)
	var dist := maxf(1.0, left_w * 0.75)
	_stream.initial_velocity_min = dist / PARTICLE_LIFE
	_stream.initial_velocity_max = dist / PARTICLE_LIFE * 1.1


func _calm() -> bool:
	return UiSettings.reduced_motion or perf.degraded


func paint(m: Dictionary, phase: float) -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	var state: String = str(m.get("state", "idle"))
	var mg := UiScale.dp(6.0)
	var lw := maxf(1.5, UiScale.dp(2.0))
	var dash := UiScale.dp(5.0)
	var h := size.y - 2.0 * mg
	var base := TngTokens.PALE_BLUE
	var warn := TngTokens.AMBER
	var alarm := TngTokens.RED
	var dim := TngTokens.DIM
	var main_color := base
	if state == "stressed":
		main_color = warn
	elif state == "failed" or state == "lost":
		main_color = alarm
	elif state == "idle":
		main_color = dim
	var alpha := 1.0
	if bool(m.get("flicker", false)) and not _calm():
		alpha = 0.55 + 0.45 * (0.5 + 0.5 * sin(phase * TAU * FLICKER_CYCLES))

	# ---- dish and emitters
	var left_w := size.x * SPLIT
	var r := h * DISH_R
	var cy := mg + h * 0.42
	var dx := mg + r * 0.35
	var center := Vector2(dx + r * 0.9, cy)
	if state == "lost":
		StripDraw.dashed_arc(self, center, r, PI - 1.0, PI + 1.0, main_color, lw * 1.5, 8)
		StripDraw.cross(self, Vector2(dx + r * 0.55, cy), r * 0.3, alarm, lw)
	else:
		draw_arc(center, r, PI - 1.0, PI + 1.0, 24, Color(main_color, alpha), lw * 1.5)
	var gens: Array = m.get("gens", [])
	for g: Dictionary in gens:
		var gp := Vector2(dx + r * 0.42, cy + (float(g["i"]) - 1.0) * r * 0.5)
		var gr := maxf(3.0, r * 0.13)
		match str(g["state"]):
			"on":
				draw_circle(gp, gr, Color(base, alpha))
			"lost":
				StripDraw.dashed_arc(self, gp, gr, 0.0, TAU, alarm, lw, 4)
				StripDraw.cross(self, gp, gr * 0.7, alarm, lw)
			_:
				draw_arc(gp, gr, 0.0, TAU, 14, dim, lw)

	# ---- beam
	var origin := Vector2(dx + r * 0.6, cy)
	var reach := left_w - origin.x - mg
	var len := float(m.get("beam_len", 0.0)) * reach
	var tilt := deg_to_rad(float(m.get("tilt_deg", 0.0)))
	if len > 1.0:
		var half0 := r * 0.18
		var half1 := half0 + float(m.get("beam_w", 0.0)) * r * 0.85
		var rot := func(p: Vector2) -> Vector2: return origin + (p - origin).rotated(tilt)
		var a: Vector2 = rot.call(origin + Vector2(0, -half0))
		var b: Vector2 = rot.call(origin + Vector2(len, -half1))
		var c: Vector2 = rot.call(origin + Vector2(len, half1))
		var d: Vector2 = rot.call(origin + Vector2(0, half0))
		draw_colored_polygon(PackedVector2Array([a, b, c, d]), Color(main_color, 0.20 * alpha))
		if state == "failed" or state == "stressed":
			draw_dashed_line(a, b, Color(main_color, alpha), lw, dash)
			draw_dashed_line(d, c, Color(main_color, alpha), lw, dash)
		else:
			draw_line(a, b, Color(main_color, alpha), lw)
			draw_line(d, c, Color(main_color, alpha), lw)
		var moving: bool = bool(m.get("motion", true)) and not UiSettings.reduced_motion
		var ang := tilt
		for i in 3:
			var t := (float(i) + (phase if moving else 0.5)) / 3.0
			var p: Vector2 = rot.call(origin + Vector2(len * t, 0))
			StripDraw.chevron(self, p, ang, maxf(4.0, r * 0.14), Color(main_color, alpha * (1.0 - 0.5 * t)), lw)

	# ---- steering scale: -7.2 .. +7.2 degrees, ticks every 3.6, pointer at the angle
	var sy := mg + h * 0.92
	var sx0 := mg + r * 0.6
	var sx1 := left_w - mg
	draw_line(Vector2(sx0, sy), Vector2(sx1, sy), dim, lw)
	for i in 5:
		var tx := lerpf(sx0, sx1, float(i) / 4.0)
		draw_line(Vector2(tx, sy - 4.0), Vector2(tx, sy + 4.0), dim, lw)
	var px := lerpf(sx0, sx1, 0.5 + 0.5 * float(m.get("steer_frac", 0.0)))
	draw_colored_polygon(PackedVector2Array([Vector2(px, sy - 2.0), Vector2(px - 5.0, sy - 11.0), Vector2(px + 5.0, sy - 11.0)]), TngTokens.TEXT)

	# ---- Bussard collectors (top and bottom edge) with chevrons
	var bus: Dictionary = m.get("bussard", {})
	var on: bool = bool(bus.get("on", false))
	for sgn in [-1.0, 1.0]:
		var yy: float = cy + float(sgn) * h * 0.38
		var cx0 := mg + r * 0.2
		if on:
			draw_rect(Rect2(cx0, yy - 4.0, 12.0, 8.0), base)
			for i in int(bus.get("chevrons", 3)):
				var t2 := (float(i) + (phase if (bool(m.get("motion", true)) and not UiSettings.reduced_motion) else 0.5)) / 3.0
				StripDraw.chevron(self, Vector2(lerpf(left_w - mg - r * 0.6, cx0 + 18.0, t2), yy), PI, 6.0, Color(base, 0.9), lw)
		else:
			draw_rect(Rect2(cx0, yy - 4.0, 12.0, 8.0), dim, false, lw)

	# ---- right zone: output scale, blind line, sensors, text
	var x0 := left_w + mg
	var x1 := size.x - mg
	var w := x1 - x0
	var top := mg + StripDraw.fs()
	var out := float(m.get("out", 0.0))
	var arrow := "" if int(m.get("trend", 0)) == 0 else (" UP" if int(m.get("trend", 0)) > 0 else " DOWN")
	StripDraw.text(self, Vector2(x0, top), "OUT %d%%%s" % [roundi(out), arrow], TngTokens.TEXT)
	var bar := Rect2(x0, top + mg, w, maxf(10.0, UiScale.dp(14.0)))
	draw_rect(bar, dim, false, lw)
	if str(m.get("state", "")) == "idle" or out <= 0.0:
		pass
	else:
		var fill := Rect2(bar.position, Vector2(bar.size.x * clampf(out / 100.0, 0.0, 1.0), bar.size.y))
		draw_rect(fill, Color(main_color, 0.55 * alpha))
		if out > float(m.get("limit", 55.0)):
			StripDraw.hatch(self, fill, TngTokens.BLACK, UiScale.dp(5.0), lw)
	var lx := x0 + w * float(m.get("limit", 55.0)) / 100.0
	draw_line(Vector2(lx, bar.position.y - 4.0), Vector2(lx, bar.end.y + 4.0), warn, lw * 1.5)
	StripDraw.text(self, Vector2(x1, top), "BLIND %d%%" % roundi(float(m.get("limit", 55.0))), warn, HORIZONTAL_ALIGNMENT_RIGHT)
	var sens: Array = m.get("sensors", [])
	var sy2 := bar.end.y + mg + UiScale.dp(12.0)
	var sr := UiScale.dp(9.0)
	for i in sens.size():
		var s: Dictionary = sens[i]
		var sc := Vector2(x0 + sr + (w - 2.0 * sr) * (float(i) / maxf(1.0, float(sens.size() - 1))), sy2)
		match str(s["status"]):
			"ok":
				draw_circle(sc, sr, base)
			"degraded":
				draw_circle(sc, sr * (0.35 + 0.65 * float(s["quality"])), base)
				draw_arc(sc, sr, 0.0, TAU, 18, base, lw)
			"blind":
				draw_arc(sc, sr, 0.0, TAU, 18, alarm, lw)
				draw_line(sc + Vector2(-sr, sr), sc + Vector2(sr, -sr), alarm, lw)
			"lost":
				StripDraw.dashed_arc(self, sc, sr, 0.0, TAU, alarm, lw, 5)
				StripDraw.cross(self, sc, sr * 0.55, alarm, lw)
			_:
				StripDraw.dashed_arc(self, sc, sr, 0.0, TAU, dim, lw, 5)
		StripDraw.text(self, Vector2(sc.x, sc.y + sr + StripDraw.fs()), str(SENSOR_LABEL.get(s["id"], "")), TngTokens.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var warp_txt := "WARP %.1f" % float(m.get("warp", 0.0))
	StripDraw.text(self, Vector2(x0, size.y - mg), "GEN %d/3 %s" % [int(m.get("gens_on", 0)), str(m.get("mode", "wide")).to_upper()], TngTokens.TEXT)
	StripDraw.text(self, Vector2(x1, size.y - mg), warp_txt, TngTokens.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)

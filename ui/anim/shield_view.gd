class_name ShieldView
extends AnimView
## Phase 9 A1: the shield display. A small original ship silhouette (top view, fore up) inside four shield arcs (fore, aft, port, stbd).
## ShieldModel gives the facts; this node paints them with `_draw` primitives and the AnimClock phase (no shader reads TIME):
## shimmer dashes run along each arc (more and faster with level and frequency), a ripple ring spreads from the arc whose level just
## dropped (kept here for RIPPLE_SECONDS: a ripple is an event, the model only sees two snapshots), cue rows with an icon each for backup
## generators, computer failover, warp coupling loss, collapse and the Borg match. Shapes carry every state: arc weight and dash style
## (solid, dashed, hollow), a cross over a lost shield, icons and text; colour only adds. Particles: collapse sparks (8 in a strip). It
## never sends a command. Tuning constants: ledger rows D-ANIM-030 to D-ANIM-036.

const RIPPLE_SECONDS := 1.2          # D-ANIM-031
const RIPPLE_REDUCED_SECONDS := 2.4  # reduced motion: the fixed mark stays twice as long
const RIPPLE_STILL := 0.35           # ring progress of a held clock and of the reduced-motion mark
const ARC_FROM := {"fore": -135.0, "stbd": -45.0, "aft": 45.0, "port": 135.0}   # start angle of each 90 degree facing (screen, y down)
const ARC_GAP_DEG := 8.0
const SPARKS := 16                   # D-ANIM-036 (clamped to the strip budget of 10)
const FLICKER_CYCLES := 7.0          # collapse flicker cycles per loop (D-ANIM-033)

var _ripples := {}                   # facing -> {age, strength}
var _prev_kept := {}
var _sparks: CPUParticles2D


func _ready() -> void:
	_sparks = make_particles(SPARKS, 0.8, TngTokens.AMBER)
	_sparks.direction = Vector2(0.0, -1.0)
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = UiScale.dp(18.0)
	_sparks.initial_velocity_max = UiScale.dp(46.0)
	_sparks.scale_amount_min = 0.35
	_sparks.scale_amount_max = 0.7
	_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = UiScale.dp(6.0)
	add_child(_sparks)
	resized.connect(_place_sparks)
	_place_sparks()
	refresh_particles()


# ---------------------------------------------------------------- model hooks

func compute(snap_data: Dictionary, prev: Dictionary) -> Dictionary:
	_prev_kept = prev
	return ShieldModel.view(snap_data, prev, {"reduced": UiSettings.reduced_motion, "degraded": perf.degraded})


func apply(snap_data: Dictionary, prev: Dictionary = {}) -> void:
	super.apply(snap_data, prev)
	var facings: Dictionary = _m.get("facings", {})
	for f: String in facings:
		var r := float(facings[f]["ripple"])
		if r > 0.0:
			_ripples[f] = {"age": 0.0, "strength": r}
	_place_sparks()
	refresh_particles()


func wants_particles(m: Dictionary) -> bool:
	return bool(m.get("flicker", false))


func _on_setting(key: String) -> void:
	if key == "reduced_motion":
		_m = compute(_snap, _prev_kept)
	super._on_setting(key)


func _process(delta: float) -> void:
	super._process(delta)
	if _ripples.is_empty() or not is_visible_in_tree():
		return
	if not clock.hold:                                 # a held clock (tests, screenshots) keeps the ripple where it is
		var life := RIPPLE_REDUCED_SECONDS if UiSettings.reduced_motion else RIPPLE_SECONDS
		for f: String in _ripples.keys():
			_ripples[f]["age"] = float(_ripples[f]["age"]) + delta
			if float(_ripples[f]["age"]) >= life:
				_ripples.erase(f)
	queue_redraw()


## Facing names with a ripple under way (tests).
func ripple_facings() -> Array:
	return _ripples.keys()


# ---------------------------------------------------------------- geometry

func _geom() -> Dictionary:
	var zone := minf(size.x * 0.5, size.y * 1.3)
	var r := maxf(8.0, minf(zone * 0.5, size.y * 0.5) - UiScale.dp(16.0))     # the margin holds the ripple rings inside the strip
	return {"c": Vector2(zone * 0.5, size.y * 0.5), "r": r, "zone": zone}


func _arc_span(f: String) -> Vector2:
	var a0: float = deg_to_rad(float(ARC_FROM[f]) + ARC_GAP_DEG)
	return Vector2(a0, a0 + deg_to_rad(90.0 - 2.0 * ARC_GAP_DEG))


func _anchor(f: String, radius: float) -> Vector2:
	var g := _geom()
	var sp := _arc_span(f)
	var a := (sp.x + sp.y) * 0.5
	return (g["c"] as Vector2) + Vector2(cos(a), sin(a)) * radius


func _place_sparks() -> void:
	if _sparks == null:
		return
	var face := ""
	var facings: Dictionary = _m.get("facings", {})
	for f: String in ShieldModel.FACINGS:
		if facings.has(f) and bool(facings[f]["collapse"]):
			face = f
			break
	var g := _geom()
	if face == "":
		_sparks.position = g["c"]
		return
	_sparks.position = _anchor(face, float(g["r"]) * 0.92)
	var sp := _arc_span(face)
	var a := (sp.x + sp.y) * 0.5
	_sparks.direction = Vector2(cos(a), sin(a))


# ---------------------------------------------------------------- painting

func _tone(state: String) -> Color:
	match state:
		"normal":
			return TngTokens.PALE_BLUE
		"stressed":
			return TngTokens.AMBER
		"failed", "lost":
			return TngTokens.RED
	return TngTokens.DIM


func paint(m: Dictionary, phase: float) -> void:
	var facings: Dictionary = m.get("facings", {})
	if facings.is_empty():
		return
	var g := _geom()
	var c: Vector2 = g["c"]
	var r: float = g["r"]
	var state := str(m.get("state", "idle"))
	_draw_silhouette(c, r, state)
	var live := not perf.degraded and not UiSettings.reduced_motion
	var flick := bool(m.get("flicker", false)) and live
	for f: String in ShieldModel.FACINGS:
		_draw_facing(f, facings[f], m, c, r, phase, flick)
	for f: String in _ripples:
		_draw_ripple(f, _ripples[f], c, r)
	_draw_text(m, g)


func _draw_silhouette(c: Vector2, r: float, state: String) -> void:
	var col := Color(TngTokens.DIM, 0.9)
	var w := maxf(1.5, UiScale.dp(1.5))
	var saucer := PackedVector2Array()
	for i in range(25):
		var a := TAU * float(i) / 24.0
		saucer.append(c + Vector2(cos(a) * 0.36 * r, sin(a) * 0.36 * r - 0.20 * r))
	draw_polyline(saucer, col, w)
	var hull := AnimDraw.round_rect(Rect2(c + Vector2(-0.07 * r, 0.12 * r), Vector2(0.14 * r, 0.40 * r)), 0.05 * r)
	draw_polyline(hull, col, w)
	draw_line(c + Vector2(0.0, -0.02 * r), c + Vector2(0.0, 0.12 * r), col, w)
	for sx in [-1.0, 1.0]:
		var nac := AnimDraw.round_rect(Rect2(c + Vector2(sx * 0.30 * r - 0.03 * r, 0.12 * r), Vector2(0.06 * r, 0.46 * r)), 0.03 * r)
		draw_polyline(nac, col, w)
		draw_line(c + Vector2(sx * 0.07 * r, 0.40 * r), c + Vector2(sx * 0.27 * r, 0.30 * r), col, w)
	if state == "lost":        # a cross over the ship: the shields are gone
		draw_line(c + Vector2(-0.5, -0.5) * r * 0.7, c + Vector2(0.5, 0.5) * r * 0.7, Color(TngTokens.RED, 0.8), UiScale.dp(2.0))
		draw_line(c + Vector2(0.5, -0.5) * r * 0.7, c + Vector2(-0.5, 0.5) * r * 0.7, Color(TngTokens.RED, 0.8), UiScale.dp(2.0))


func _draw_facing(f: String, fm: Dictionary, m: Dictionary, c: Vector2, r: float, phase: float, flick: bool) -> void:
	var sp := _arc_span(f)
	var level: float = fm["level"]
	var style: String = fm["style"]
	var rad := r * 0.92
	var alpha := 1.0
	if flick and bool(fm["collapse"]):
		alpha = 1.0 if sin(phase * TAU * FLICKER_CYCLES) > 0.0 else 0.35
	var base_w := UiScale.dp(2.0) + level * UiScale.dp(5.0)
	if style == "hollow":              # no shield: two thin lines with an empty band between
		var col := Color(TngTokens.DIM, 0.9)
		var hw := UiScale.dp(2.5)
		draw_arc(c, rad - hw, sp.x, sp.y, 24, col, 1.5)
		draw_arc(c, rad + hw, sp.x, sp.y, 24, col, 1.5)
		return
	var tone := TngTokens.RED if style == "dashed" else (TngTokens.AMBER if level < 0.4 else TngTokens.PALE_BLUE)
	tone.a = alpha
	if style == "dashed":              # collapsing: broken arc
		AnimDraw.dashed_arc(self, c, rad, sp.x, sp.y, tone, base_w, 0.16, 0.1)
	else:
		draw_arc(c, rad, sp.x, sp.y, 28, tone, base_w)
	var dens: int = fm["density"]
	if dens > 0:
		var period := (sp.y - sp.x) / float(dens)
		var shim := Color(TngTokens.TEXT, 0.85 * alpha)
		AnimDraw.dashed_arc(self, c, rad - base_w * 0.5 - UiScale.dp(2.0), sp.x, sp.y, shim, maxf(1.5, UiScale.dp(1.5)), period * 0.4, period * 0.6, phase * float(m["speed"]) * period)
	if bool(m.get("backup", false)):    # backup generators feed the grid: a second thin arc outside
		draw_arc(c, rad + base_w * 0.5 + UiScale.dp(2.5), sp.x, sp.y, 24, Color(TngTokens.AMBER, 0.8), 1.5)


func _draw_ripple(f: String, rp: Dictionary, c: Vector2, r: float) -> void:
	var still := clock.hold or UiSettings.reduced_motion
	var life := RIPPLE_REDUCED_SECONDS if UiSettings.reduced_motion else RIPPLE_SECONDS
	var p := RIPPLE_STILL if still else clampf(float(rp["age"]) / life, 0.0, 1.0)
	var at := _anchor(f, r * 0.85)
	var s: float = rp["strength"]
	var max_r := r * (0.2 + 0.2 * s)
	var line_w := maxf(1.5, UiScale.dp(2.0))
	if UiSettings.reduced_motion:       # a fixed mark: two rings and a drop arrow pointing into the ship
		draw_arc(at, max_r * 0.5, 0.0, TAU, 28, TngTokens.TEXT, line_w)
		draw_arc(at, max_r * 0.8, 0.0, TAU, 28, Color(TngTokens.TEXT, 0.6), line_w)
		var dir := (c - at).normalized()
		var tip := at + dir * max_r * 0.3
		draw_colored_polygon(PackedVector2Array([tip, tip - dir * UiScale.dp(9.0) + dir.orthogonal() * UiScale.dp(5.0), tip - dir * UiScale.dp(9.0) - dir.orthogonal() * UiScale.dp(5.0)]), TngTokens.TEXT)
		return
	for k in range(2):
		var q := p - 0.18 * float(k)
		if q <= 0.0:
			continue
		draw_arc(at, max_r * q, 0.0, TAU, 28, Color(TngTokens.TEXT, (1.0 - q) * (0.9 if k == 0 else 0.5)), line_w)


func _draw_text(m: Dictionary, g: Dictionary) -> void:
	var c: Vector2 = g["c"]
	var r: float = g["r"]
	var facings: Dictionary = m["facings"]
	var th := AnimDraw.text_h()
	var inner := r * 0.62
	var spots := {
		"fore": c + Vector2(0.0, -inner - th * 0.2),
		"aft": c + Vector2(0.0, inner * 0.92 - th * 0.55),
		"port": c + Vector2(-inner - AnimDraw.text_w("100") * 0.2, -th * 0.3),
		"stbd": c + Vector2(inner + AnimDraw.text_w("100") * 0.2, -th * 0.3),
	}
	for f: String in ShieldModel.FACINGS:
		var s := str(roundi(float(facings[f]["level"]) * 100.0))
		var w := AnimDraw.text_w(s)
		var at := (spots[f] as Vector2) - Vector2(w * 0.5, th * 0.5)
		draw_rect(Rect2(at - Vector2(UiScale.dp(2.0), 0.0), Vector2(w + UiScale.dp(4.0), th)), Color(TngTokens.BLACK, 0.9))   # a ripple ring or the hull never covers the digits
		AnimDraw.text(self, at, s, TngTokens.TEXT)
	# title and cue rows in the column right of the ship
	var x: float = float(g["zone"]) + UiScale.dp(14.0)
	var y := UiScale.dp(6.0)
	var state := str(m["state"])
	var tone := _tone(state)
	var level := {"normal": "ok", "stressed": "caution", "failed": "alarm", "lost": "alarm"}.get(state, "off") as String
	TngTokens.draw_marker(self, level, Vector2(x + UiScale.dp(7.0), y + th * 0.5), UiScale.dp(7.0), tone)
	var title := {"idle": "SHIELDS DOWN", "normal": "SHIELDS UP", "stressed": "SHIELDS STRAINED", "failed": "SHIELD FACING FAILED", "lost": "SHIELDS LOST"}.get(state, "SHIELDS") as String
	AnimDraw.text(self, Vector2(x + UiScale.dp(20.0), y), "%s %d%%" % [title, roundi(float(m["strength"]) * 100.0)], tone, HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, size.x - x - UiScale.dp(24.0)))
	y += th + UiScale.dp(2.0)
	for cue: Dictionary in m["cues"]:
		if y + th > size.y:
			break
		_draw_cue_icon(str(cue["id"]), Vector2(x + UiScale.dp(7.0), y + th * 0.5), UiScale.dp(7.0))
		AnimDraw.text(self, Vector2(x + UiScale.dp(20.0), y), str(cue["text"]), TngTokens.TEXT, HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, size.x - x - UiScale.dp(24.0)))
		y += th + UiScale.dp(2.0)


## One small icon per cue (radius `h`): the shape says what it is, not the colour.
func _draw_cue_icon(id: String, p: Vector2, h: float) -> void:
	var w := maxf(1.5, UiScale.dp(1.6))
	match id:
		"backup":        # a battery cell, 65 percent filled
			draw_rect(Rect2(p + Vector2(-h, -h * 0.6), Vector2(h * 2.0, h * 1.2)), TngTokens.AMBER, false, w)
			draw_rect(Rect2(p + Vector2(-h + 2.0, -h * 0.6 + 2.0), Vector2((h * 2.0 - 4.0) * 0.65, h * 1.2 - 4.0)), TngTokens.AMBER)
		"failover":      # two chevrons: switching over
			AnimDraw.chevron(self, p + Vector2(-h * 0.45, 0.0), h * 1.6, TngTokens.AMBER, w)
			AnimDraw.chevron(self, p + Vector2(h * 0.45, 0.0), h * 1.6, TngTokens.AMBER, w)
		"coupling":      # a broken link
			draw_line(p + Vector2(-h, 0.0), p + Vector2(-h * 0.3, 0.0), TngTokens.AMBER, w)
			draw_line(p + Vector2(h * 0.3, 0.0), p + Vector2(h, 0.0), TngTokens.AMBER, w)
			draw_line(p + Vector2(-h * 0.2, h * 0.7), p + Vector2(h * 0.2, -h * 0.7), TngTokens.AMBER, w)
		"collapse":      # a zigzag
			draw_polyline(PackedVector2Array([p + Vector2(-h, -h * 0.5), p + Vector2(-h * 0.3, h * 0.5), p + Vector2(h * 0.3, -h * 0.5), p + Vector2(h, h * 0.5)]), TngTokens.RED, w)
		"borg":          # concentric arcs: adaptation
			for k in range(3):
				draw_arc(p, h * (0.4 + 0.3 * float(k)), -PI * 0.6, PI * 0.6, 10, TngTokens.LAVENDER, w)

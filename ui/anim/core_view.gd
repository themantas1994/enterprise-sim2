class_name CoreView
extends Control
## The animated warp core cutaway (Phase 8, design G1; ADR 0005). Reads snapshots only (`apply(snap)`, or `host.snapshot_ready` when
## `host` is set); FlowModel.core turns a snapshot into the view model, this node draws it: injector tabs and streams that converge
## on a reaction chamber (core_reaction.gdshader), two stacks of dilithium frame pills lit outward from the chamber, an annular
## forcefield ring, coolant jackets and the plasma exit feeding the two EPS trunks. One AnimClock supplies the phase; it is advanced
## in `_process` only while the view is visible and moving. `compact` is the strip used inside the Warp core panel: the same art
## turned on its side, without coolant, trunks and captions. A PerfGuard (Paulo, Q8 B) drops the particles and flicker when frames
## stay slow. Tuning constants are ledger rows D-ANIM-### (Task 9).

const SHIP_PATH := "res://ships/1701d.json"
const REACTION := preload("res://ui/anim/core_reaction.gdshader")

const PARTICLES_FULL := 24               # ADR 0005 decision 2
const PARTICLES_COMPACT := 10
const COMPACT_HEIGHT_DP := 160.0
const FULL_MIN_DP := Vector2(300.0, 280.0)
const FLICKER_STEPS := 5.0               # injector-fault tab flicker cycles per loop
const FLICKER_LOW := 0.35

# Design space (the art is drawn around the chamber at the origin; the whole figure is scaled to fit the control).
const PILL := Vector2(70, 30)
const PILL_X := 50.0
const PILL_Y0 := 80.0
const PILL_STEP := 38.0
const TAB := Vector2(78, 22)
const TAB_X := [-95.0, 0.0, 95.0]
const TAB_Y := 314.0
const CHAMBER := 340.0
const RING_RADII := [108.0, 134.0]
const FULL_RECT := Rect2(-250, -340, 830, 680)
const HUB_W := 200.0
const COMPACT_RECT := Rect2(-340, -150, 680, 300)     # the core art turned on its side
const LIT_FAR := Color("c98a3a")
const LIT_NEAR := Color("ffe7a3")

var host: Node:
	set(value):
		_disconnect_host()
		host = value
		if host != null and host.has_signal("snapshot_ready"):
			host.snapshot_ready.connect(_on_snapshot)
			var s: Variant = host.get("snapshot")
			if typeof(s) == TYPE_DICTIONARY and not s.is_empty():
				apply(s)
var clock := AnimClock.new()
var perf := PerfGuard.new()
var unit := ""
var compact := false:
	set(value):
		compact = value
		if _root != null:
			_apply_mode()

static var _topo: Array[Dictionary] = []

var _snap: Dictionary = {}
var _m: Dictionary = {}
var _root: Node2D
var _core_art: Node2D
var _side_art: Node2D
var _chamber: ColorRect
var _mat: ShaderMaterial
var _particles: CPUParticles2D
var _pills: Array = []                 # {panel, style, rank}
var _matter_tabs: Array = []           # {panel, style}
var _anti_tabs: Array = []
var _matter_line: FlowLine
var _anti_line: FlowLine
var _beam: FlowLine
var _trunks := {}                      # conduit id -> FlowLine
var _rings: Array[FlowLine] = []
var _jackets: Array[FlowLine] = []
var _hubs := {}                        # junction id -> {panel, label}
var _captions := {}                    # name -> Label
var _hold_by_lost := false
var _was_frozen := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_build()
	resized.connect(_layout)
	UiSettings.bus.changed.connect(_on_setting)
	_apply_mode()
	apply({})


## Reduced motion switched on or off while the view is open: redraw at once in the other look.
func _on_setting(key: String) -> void:
	if key == "reduced_motion":
		apply(_snap)


func _disconnect_host() -> void:
	if host != null and is_instance_valid(host) and host.has_signal("snapshot_ready") and host.snapshot_ready.is_connected(_on_snapshot):
		host.snapshot_ready.disconnect(_on_snapshot)


func _exit_tree() -> void:
	_disconnect_host()


func _on_snapshot(snap: Dictionary, _prev: Dictionary) -> void:
	apply(snap)


# ---------------------------------------------------------------- queries (tests and panels)

func view_state() -> String:
	return str(_m.get("view", FlowModel.V_COLD))


func lit_count() -> int:
	return int(_m.get("lit", 0))


## kind "matter" or "anti".
func stream_active(kind: String) -> bool:
	return float(_m.get("matter" if kind == "matter" else "anti", 0.0)) > 0.0


func particles_emitting() -> bool:
	return _particles.emitting


func particle_count() -> int:
	return _particles.amount if _particles.emitting else 0


func field_alpha() -> float:
	return float(_m.get("field", 0.0))


## Shader state of the plasma exit (0 ok, 2 dead): it follows the applied output, not the chamber glow.
func beam_state() -> int:
	return _beam.shader_state()


func degraded() -> bool:
	return perf.degraded


func shader_phase() -> float:
	return float(_mat.get_shader_parameter("phase"))


## The text of a hub box: its name and the power passing through it in the ship's power unit (no rating, so no percentage).
func hub_text(id: String) -> String:
	var flow := FlowModel.node_flow(_snap, _topology(), id)
	var u := unit
	if u == "" and host != null and host.has_method("power_unit"):
		u = str(host.power_unit())
	return ("%s %d %s" % [id.trim_prefix("eps_").replace("_", " ").to_upper(), roundi(flow), u]).strip_edges()


static func _topology() -> Array[Dictionary]:
	if _topo.is_empty():
		_topo = FlowModel.topology(ShipData.read_file(SHIP_PATH))
	return _topo


# ---------------------------------------------------------------- build

func _build() -> void:
	_root = Node2D.new()
	add_child(_root)
	_side_art = Node2D.new()
	_root.add_child(_side_art)
	_core_art = Node2D.new()
	_root.add_child(_core_art)
	# central channel
	var channel := Panel.new()
	channel.position = Vector2(-12, -TAB_Y)
	channel.size = Vector2(24, TAB_Y * 2.0)
	channel.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0), TngTokens.DIM, 2, 8))
	_core_art.add_child(channel)
	# frame pills: rank 0 nearest the chamber, lit outward from it
	for side in [-1.0, 1.0]:
		for dir in [-1.0, 1.0]:
			for rank in 6:
				var p := Panel.new()
				p.position = Vector2(side * PILL_X - PILL.x * 0.5, dir * (PILL_Y0 + rank * PILL_STEP) - PILL.y * 0.5)
				p.size = PILL
				var sb := _box(LIT_FAR, TngTokens.DIM, 0, 15)
				p.add_theme_stylebox_override("panel", sb)
				_core_art.add_child(p)
				_pills.append({"panel": p, "style": sb, "rank": rank})
	# injector tabs: matter on top, antimatter below
	for x: float in TAB_X:
		_matter_tabs.append(_tab(Vector2(x, -TAB_Y)))
		_anti_tabs.append(_tab(Vector2(x, TAB_Y)))
	_matter_line = _line(FlowLine.KIND_MATTER, [Vector2(0, -TAB_Y + 12), Vector2(0, -50)], 6.0, _core_art)
	_anti_line = _line(FlowLine.KIND_ANTI, [Vector2(0, TAB_Y - 12), Vector2(0, 50)], 6.0, _core_art)
	# chamber
	_chamber = ColorRect.new()
	_chamber.size = Vector2(CHAMBER, CHAMBER)
	_chamber.position = -_chamber.size * 0.5
	_chamber.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = REACTION
	_mat.set_shader_parameter("core_color", Color(1.0, 0.95, 0.8))
	_mat.set_shader_parameter("dark_color", Color(0.05, 0.04, 0.07))
	_chamber.material = _mat
	_core_art.add_child(_chamber)
	for r: float in RING_RADII:
		var pts := PackedVector2Array()
		for i in 49:
			var a := TAU * float(i) / 48.0
			pts.append(Vector2(cos(a), sin(a)) * r)
		_rings.append(_line(FlowLine.KIND_FIELD, pts, 3.0, _core_art))
	_particles = _make_particles()
	_core_art.add_child(_particles)
	# plasma exit and the two EPS trunks, coolant jackets (full view only)
	_beam = _line(FlowLine.KIND_PLASMA, [Vector2(60, 0), Vector2(200, 0)], 8.0, _side_art)
	for pair in [["eps_trunk_a", -1.0], ["eps_trunk_b", 1.0]]:
		var y: float = pair[1] * 190.0
		var route := FlowLine.rounded(PackedVector2Array([Vector2(200, 0), Vector2(200, y), Vector2(330, y)]), 26.0, 6)
		_trunks[pair[0]] = _line(FlowLine.KIND_EPS, route, 8.0, _side_art)
	for x: float in [-190.0, -222.0]:
		_jackets.append(_line(FlowLine.KIND_COOLANT, [Vector2(x, -280), Vector2(x, 280)], 4.0, _side_art))
	for y: float in [-230.0, -150.0, 150.0, 230.0]:
		_jackets.append(_line(FlowLine.KIND_COOLANT, [Vector2(-190, y), Vector2(-100, y)], 3.0, _side_art))
	# screen-space captions: hub boxes and injector counts
	for id in ["eps_hub_a", "eps_hub_b"]:
		var panel := Panel.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", _box(TngTokens.PEACH, Color(0, 0, 0, 0), 0, 14))
		var label := _label(TngTokens.BLACK)
		panel.add_child(label)
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(panel)
		_hubs[id] = {"panel": panel, "label": label}
	for name in ["matter", "anti"]:
		var l := _label(TngTokens.PALE_BLUE if name == "matter" else TngTokens.SALMON)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(l)
		_captions[name] = l


func _box(fill: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	return sb


func _tab(at: Vector2) -> Dictionary:
	var p := Panel.new()
	p.position = at - TAB * 0.5
	p.size = TAB
	var sb := _box(TngTokens.DIM, TngTokens.DIM, 0, 11)
	p.add_theme_stylebox_override("panel", sb)
	_core_art.add_child(p)
	return {"panel": p, "style": sb}


func _line(kind: String, pts: Variant, width: float, parent: Node) -> FlowLine:
	var f := FlowLine.new()
	f.configure(PackedVector2Array(pts), kind, width)
	parent.add_child(f)
	return f


func _label(color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", color)
	return l


func _make_particles() -> CPUParticles2D:
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 16
	tex.height = 16
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 0.93, 0.6, 1), Color(1, 0.93, 0.6, 0)])
	tex.gradient = g
	var p := CPUParticles2D.new()
	p.amount = PARTICLES_FULL
	p.lifetime = 1.2
	p.preprocess = 1.2
	p.texture = tex
	p.use_fixed_seed = true
	p.seed = 1701
	p.fixed_fps = 30
	p.local_coords = true
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 34.0
	p.direction = Vector2(1, 0)
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 16.0
	p.initial_velocity_max = 44.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.1
	p.emitting = false
	return p


# ---------------------------------------------------------------- state

func _apply_mode() -> void:
	_side_art.visible = not compact
	for l: Label in _captions.values():
		l.visible = not compact
	for h: Dictionary in _hubs.values():
		(h["panel"] as Panel).visible = not compact
	custom_minimum_size = Vector2(UiScale.dp(FULL_MIN_DP.x), UiScale.dp(COMPACT_HEIGHT_DP if compact else FULL_MIN_DP.y))
	if compact:
		custom_minimum_size.x = UiScale.dp(FULL_MIN_DP.x)
	_particles.amount = PARTICLES_COMPACT if compact else PARTICLES_FULL
	_layout()
	_refresh_particles()


func apply(snap: Dictionary) -> void:
	_snap = snap
	_m = FlowModel.core(snap)
	var view := view_state()
	var dead_all := view == FlowModel.V_LOST or view == FlowModel.V_EJECTED
	var lost := view == FlowModel.V_LOST
	# a lost core freezes the picture (the view releases only a hold it set itself)
	if lost:
		if not clock.hold:
			clock.hold = true
			_hold_by_lost = true
	elif _hold_by_lost:
		clock.hold = false
		_hold_by_lost = false
	var fault := view == FlowModel.V_FAULT
	var matter := float(_m["matter"])
	var anti := float(_m["anti"])
	_matter_line.apply({"dir": 1, "rate": matter, "state": FlowModel.S_OK if matter > 0.0 else FlowModel.S_DEAD}, clock)
	_set_width(_matter_line, 6.0)
	var anti_rate := anti * (0.5 if fault else 1.0)
	_anti_line.apply({"dir": 1, "rate": anti_rate, "state": FlowModel.S_OK if anti > 0.0 else FlowModel.S_DEAD}, clock)
	_set_width(_anti_line, 3.0 if fault else 6.0)
	var output := float(_m["output"])
	_beam.apply({"dir": 1, "rate": output, "state": FlowModel.S_OK if output > 0.0 and not dead_all else FlowModel.S_DEAD}, clock)
	for id: String in _trunks:
		var tm := FlowModel.conduit(snap, id)
		if dead_all:
			tm = {"dir": 0, "rate": 0.0, "state": FlowModel.S_DEAD}
		(_trunks[id] as FlowLine).apply(tm, clock)
	var cm := FlowModel.coolant(snap, "coolant_core")
	for j in _jackets:
		j.apply(cm, clock)
	var field := float(_m["field"])
	for r in _rings:
		r.visible = field > 0.0
		r.modulate.a = field
		r.apply({"dir": 1, "rate": field, "state": FlowModel.S_OK if field > 0.0 else FlowModel.S_DEAD}, clock)
		_set_width(r, 6.0 if view == FlowModel.V_CONTAINED else 3.0)
	_style_frame(view)
	_style_chamber(view)
	_captions["matter"].text = "MATTER INJECTORS %d/%d" % [int(_ship_warp().get("matter_usable", 0)), int(FlowModel.MATTER_INJECTORS)]
	_captions["anti"].text = "ANTIMATTER INJECTORS %d/%d" % [int(_ship_warp().get("antimatter_usable", 0)), int(FlowModel.ANTI_INJECTORS)]
	for id: String in _hubs:
		((_hubs[id] as Dictionary)["label"] as Label).text = hub_text(id)
	_refresh_particles()
	_push_phase()
	if not compact:
		_layout()      # hub boxes are as wide as their text


func _ship_warp() -> Dictionary:
	var ship: Variant = _snap.get("ship", {})
	if typeof(ship) != TYPE_DICTIONARY:
		return {}
	var w: Variant = (ship as Dictionary).get("warp", {})
	return w if typeof(w) == TYPE_DICTIONARY else {}


func _set_width(line: FlowLine, w: float) -> void:
	if not is_equal_approx(line.width, w):
		line.configure(line.points, line.kind, w)


func _style_frame(view: String) -> void:
	var lit := lit_count()
	var white := view == FlowModel.V_LOST
	for p: Dictionary in _pills:
		var sb: StyleBoxFlat = p["style"]
		var rank: int = p["rank"]
		if rank < lit:
			sb.bg_color = Color.WHITE if white else LIT_FAR.lerp(LIT_NEAR, 1.0 - float(rank) / 5.0)
			sb.set_border_width_all(0)
		else:
			sb.bg_color = Color(0, 0, 0, 0)          # unlit: a hollow outline, not a missing pill
			sb.border_color = TngTokens.DIM
			sb.set_border_width_all(2)
	_style_tabs(_matter_tabs, float(_m["matter"]) > 0.0, TngTokens.PALE_BLUE, white, -1)
	_style_tabs(_anti_tabs, float(_m["anti"]) > 0.0, TngTokens.SALMON, white, 1 if view == FlowModel.V_FAULT else -1)


## `hollow_index` is the tab of an injector fault: always an outline in the still picture, flickering while moving.
func _style_tabs(tabs: Array, active: bool, color: Color, white: bool, hollow_index: int) -> void:
	for i in tabs.size():
		var sb: StyleBoxFlat = tabs[i]["style"]
		var on := active and i != hollow_index
		if white:
			sb.bg_color = Color.WHITE
			sb.set_border_width_all(0)
		elif on:
			sb.bg_color = color
			sb.set_border_width_all(0)
		else:
			sb.bg_color = Color(0, 0, 0, 0)
			sb.border_color = color if (active and i == hollow_index) else TngTokens.DIM
			sb.set_border_width_all(2)


func _style_chamber(view: String) -> void:
	var tint := TngTokens.AMBER
	var rim := TngTokens.AMBER if float(_m["intensity"]) > 0.0 else TngTokens.DIM
	var spread := 1.0
	match view:
		FlowModel.V_CONTAINED:
			tint = TngTokens.RED
			rim = TngTokens.RED
		FlowModel.V_LOST:
			tint = Color.WHITE
			rim = Color.WHITE
			spread = 2.6
	_mat.set_shader_parameter("intensity", float(_m["intensity"]))
	_mat.set_shader_parameter("pulse_k", int(_m["pulse_k"]))
	_mat.set_shader_parameter("flicker", 0.0 if perf.degraded else float(_m["misalign"]))
	_mat.set_shader_parameter("spread", spread)
	_mat.set_shader_parameter("tint", tint)
	_mat.set_shader_parameter("rim_color", rim)


func _refresh_particles() -> void:
	var view := view_state()
	var want := float(_m.get("intensity", 0.0)) > 0.0 and view != FlowModel.V_COLD and view != FlowModel.V_LOST \
		and view != FlowModel.V_EJECTED and not perf.degraded and not UiSettings.reduced_motion and is_visible_in_tree()
	var frozen := clock.hold
	# Stopped emitters are hidden too: with a held clock (screenshots) live particles would never fade out.
	_particles.visible = want
	_particles.speed_scale = 0.0 if frozen else 1.0
	if want != _particles.emitting or (want and frozen != _was_frozen):
		_particles.emitting = want
		if want:
			_particles.restart()      # with a held clock this re-runs the seeded preprocess: a repeatable still
	_was_frozen = frozen


## Phase only: called every frame while animating.
func _push_phase() -> void:
	var p := clock.phase
	_mat.set_shader_parameter("phase", p)
	for l: FlowLine in [_matter_line, _anti_line, _beam] + _rings + _jackets + _trunks.values():
		l.set_phase(p)
	if view_state() == FlowModel.V_FAULT and clock.is_moving() and not perf.degraded:
		(_anti_tabs[1]["panel"] as Panel).modulate.a = 1.0 if fmod(p * FLICKER_STEPS, 1.0) < 0.55 else FLICKER_LOW
	else:
		(_anti_tabs[1]["panel"] as Panel).modulate.a = 1.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var moving := clock.is_moving()
	clock.advance(delta)
	if moving:
		var was := perf.degraded
		perf.feed(delta)
		if perf.degraded and not was:
			_mat.set_shader_parameter("flicker", 0.0)
			_refresh_particles()
	_push_phase()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_ENTER_TREE:
			if _particles != null:
				if what == NOTIFICATION_ENTER_TREE:
					_layout()
				_refresh_particles()


# ---------------------------------------------------------------- layout

func _layout() -> void:
	var rect := COMPACT_RECT if compact else FULL_RECT
	var s := 0.0001
	if size.x > 1.0 and size.y > 1.0:
		s = minf(size.x / rect.size.x, size.y / rect.size.y)
	var origin := size * 0.5 - rect.get_center() * s
	if compact:
		_root.transform = Transform2D(Vector2(0, s), Vector2(s, 0), origin)   # transpose: the core lies on its side
	else:
		_root.transform = Transform2D(Vector2(s, 0), Vector2(0, s), origin)
	if compact:
		return
	var fs := int(round(UiScale.fs(12.0)))
	for id: String in _hubs:
		var h: Dictionary = _hubs[id]
		var y := (-190.0 if id == "eps_hub_a" else 190.0)
		var panel: Panel = h["panel"]
		var h_px := maxf(UiScale.dp(26.0), 30.0 * s)
		panel.position = origin + Vector2(330.0, y) * s - Vector2(0, h_px * 0.5)
		var label: Label = h["label"]
		label.add_theme_font_size_override("font_size", fs)
		panel.size = Vector2(maxf(HUB_W * s, label.get_minimum_size().x + UiScale.dp(20.0)), h_px)
		panel.position.x = clampf(panel.position.x, 0.0, maxf(0.0, size.x - panel.size.x))     # never clipped by a narrow view
	var m: Label = _captions["matter"]
	var a: Label = _captions["anti"]
	m.add_theme_font_size_override("font_size", fs)
	a.add_theme_font_size_override("font_size", fs)
	m.position = origin + Vector2(150.0, -TAB_Y - 12.0) * s
	a.position = origin + Vector2(150.0, TAB_Y - 12.0) * s

class_name FlowLine
extends Line2D
## One animated flow line (Phase 8, ADR 0005): a Line2D whose ShaderMaterial draws scrolling dashes (moving) or a solid line with
## direction chevrons (reduced motion), red hatching for overload, a hollow outline for a dead line and dots for an isolated one.
## `apply(model, clock)` takes a FlowModel view model ({dir, rate, state}; coolant and plasma models have no dir, flow runs forward)
## and sets every shader uniform from script. Tuning constants: ledger rows D-ANIM-002 to D-ANIM-005.

const KIND_EPS := "eps"
const KIND_COOLANT := "coolant"
const KIND_PLASMA := "plasma"
const KIND_MATTER := "matter"            # core view streams and the forcefield ring (Phase 8 Task 6)
const KIND_ANTI := "anti"
const KIND_FIELD := "field"
const SHADER := preload("res://ui/anim/flow_line.gdshader")

const PERIOD_PX := 16.0                  # dash period
const CHEVRON_PX := 48.0                 # chevron period in the still picture
const BASE_ALPHA := 0.28                 # the idle line behind the dashes
## Dash periods travelled per 2.4 s loop at rate 1.0. Whole numbers so the pattern repeats exactly at the loop wrap.
const BASE_PERIODS := {KIND_EPS: 6, KIND_COOLANT: 4, KIND_PLASMA: 9}
const OVERLOAD_BOOST := 2.0
const RATE_MIN := 0.25                   # a loaded line never crawls slower than this share of its base speed
const RATE_MAX := 1.5
const MAX_PERIODS := 24
const STATE_CODES := {FlowModel.S_OK: 0, FlowModel.S_OVERLOAD: 1, FlowModel.S_DEAD: 2, FlowModel.S_LEAK: 3, FlowModel.S_ISOLATED: 4}
const FLOWING_STATES := [0, 1, 3]

static var _white: ImageTexture

var kind := KIND_EPS
var _mat: ShaderMaterial
var _state := 2
var _still := false
var _moving := false               # the clock was moving at the last apply (sparks flicker only then)
var _heat := 0.0                   # Phase 9 heat tint, 0..1 (set_heat)
var _sparks: FlowSparks            # Phase 9 A4 spark marks, created on first use
var _speed := 0.0                  # signed dash periods per loop (speed_k)
var _last_phase := -1.0
var _offset := 0.0                 # dash pattern shift in periods, 0..1: advanced by speed times the phase moved, so a change of
                                   # speed (the load wobbling at 10 Hz) never makes the dashes jump


static func _white_texture() -> ImageTexture:
	if _white == null:
		var im := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		im.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(im)
	return _white


static func kind_color(k: String) -> Color:
	match k:
		KIND_COOLANT:
			return TngTokens.GREEN
		KIND_PLASMA:
			return TngTokens.AMBER
		KIND_MATTER:
			return TngTokens.PALE_BLUE
		KIND_ANTI:
			return TngTokens.SALMON
		KIND_FIELD:
			return TngTokens.LAVENDER
	return TngTokens.PEACH


## Orthogonal route to a smooth one: every interior corner is replaced by a quarter-arc-like curve of `radius` (clipped to half of
## the shorter neighbouring segment) sampled in `steps` points. Sharp corners shear the dash pattern (Line2D mitres the joint but the
## stretched UV does not follow), so FlowMap rounds its routes with this. Endpoints are kept.
static func rounded(pts: PackedVector2Array, radius: float, steps: int = 6) -> PackedVector2Array:
	if pts.size() < 3 or radius <= 0.0:
		return pts
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size() - 1):
		var a := pts[i - 1]
		var b := pts[i]
		var c := pts[i + 1]
		var d1 := b.distance_to(a)
		var d2 := b.distance_to(c)
		if d1 < 0.001 or d2 < 0.001:
			continue
		var r := minf(radius, minf(d1, d2) * 0.5)
		var p0 := b + (a - b) / d1 * r
		var p1 := b + (c - b) / d2 * r
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			# quadratic Bezier p0 -> b -> p1
			out.append(p0.lerp(b, t).lerp(b.lerp(p1, t), t))
	out.append(pts[pts.size() - 1])
	return out


func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material = _mat
	texture = _white_texture()
	texture_mode = Line2D.LINE_TEXTURE_STRETCH
	joint_mode = Line2D.LINE_JOINT_ROUND
	antialiased = false
	_mat.set_shader_parameter("period_px", PERIOD_PX)
	_mat.set_shader_parameter("chevron_px", CHEVRON_PX)
	_mat.set_shader_parameter("base_alpha", BASE_ALPHA)
	_mat.set_shader_parameter("alert_color", TngTokens.RED)
	_mat.set_shader_parameter("hatch_color", TngTokens.AMBER)
	_mat.set_shader_parameter("dim_color", TngTokens.DIM)
	_mat.set_shader_parameter("isolated_color", TngTokens.LAVENDER)
	_apply_dead()


func configure(pts: PackedVector2Array, line_kind: String, line_width: float) -> void:
	kind = line_kind
	points = pts
	width = line_width
	var length := 0.0
	for i in range(1, pts.size()):
		length += pts[i].distance_to(pts[i - 1])
	_mat.set_shader_parameter("len_px", maxf(length, 1.0))
	_mat.set_shader_parameter("width_px", line_width)
	_mat.set_shader_parameter("color", _tinted(line_kind, _heat))


## Heat tint (Phase 9, A2 and A4): the base colour moves toward amber at heat 0.5 and red at 1.0. A tint is never the only cue: the owner also
## draws heat ticks or sparks, and overload keeps its hatching.
static func _tinted(k: String, heat: float) -> Color:
	var h := clampf(heat, 0.0, 1.0)
	return kind_color(k).lerp(TngTokens.AMBER, clampf(h * 2.0, 0.0, 1.0)).lerp(TngTokens.RED, clampf(h * 2.0 - 1.0, 0.0, 1.0))


func set_heat(heat: float) -> void:
	_heat = clampf(heat, 0.0, 1.0)
	_mat.set_shader_parameter("color", _tinted(kind, _heat))


func heat() -> float:
	return _heat


## Phase 9 A4: `n` zigzag spark marks along the line (0 removes them). They flicker with the phase while moving and all show in the still picture.
func set_sparks(n: int) -> void:
	if n > 0 and _sparks == null:
		_sparks = FlowSparks.new()
		_sparks.configure(points)
		add_child(_sparks)
	if _sparks != null:
		if _sparks.points != points:
			_sparks.configure(points)
		_sparks.set_count(n)
		_sparks.visible = n > 0


func spark_count() -> int:
	return _sparks.count if _sparks != null else 0


func visible_sparks() -> int:
	return _sparks.visible_marks() if _sparks != null and _sparks.visible else 0


func _apply_dead() -> void:
	_state = 2
	_mat.set_shader_parameter("state", 2)
	_mat.set_shader_parameter("speed_k", 0.0)


func apply(model: Dictionary, clock: AnimClock) -> void:
	_still = not clock.is_moving() and UiSettings.reduced_motion
	var st := str(model.get("state", FlowModel.S_DEAD))
	_state = int(STATE_CODES.get(st, 2))
	var rate := maxf(0.0, float(model.get("rate", 0.0)))
	var dir := int(model.get("dir", 1 if rate > 0.0 else 0))
	var speed := 0.0
	if FLOWING_STATES.has(_state) and dir != 0 and rate > 0.0:
		var base := float(BASE_PERIODS.get(kind, BASE_PERIODS[KIND_EPS]))
		var boost := OVERLOAD_BOOST if _state == 1 else 1.0
		speed = float(dir * clampi(roundi(base * clampf(rate, RATE_MIN, RATE_MAX) * boost), 1, MAX_PERIODS))
	_speed = speed
	_mat.set_shader_parameter("state", _state)
	_mat.set_shader_parameter("speed_k", speed)
	_mat.set_shader_parameter("still", _still)
	_mat.set_shader_parameter("phase", clock.phase)
	_advance(clock.phase)
	if _sparks != null:
		_moving = clock.is_moving()
		_sparks.set_phase(clock.phase, not _still and _moving)


## Only the animation phase (a view that animates every frame calls this instead of apply).
func set_phase(p: float) -> void:
	_mat.set_shader_parameter("phase", p)
	_advance(p)
	if _sparks != null:
		_sparks.set_phase(p, not _still and _moving)


func _advance(p: float) -> void:
	if _last_phase < 0.0:
		_offset = fposmod(_speed * p, 1.0)
	else:
		_offset = fposmod(_offset + _speed * fposmod(p - _last_phase, 1.0), 1.0)
	_last_phase = p
	_mat.set_shader_parameter("offset", _offset)


## 0 ok, 1 overload, 2 dead, 3 leak, 4 isolated.
func shader_state() -> int:
	return _state


## True when drawn as the reduced-motion picture (solid line with chevrons).
func is_still() -> bool:
	return _still

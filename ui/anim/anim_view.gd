class_name AnimView
extends Control
## Base of the Phase 9 animated strips (ADR 0007, design 2026-11-30). A view reads snapshots only: `apply(snap, prev)` runs the pure model
## (`compute`, a subclass hook, normally a static function of a *Model class) and `_draw` paints the result with `paint(model, phase)`.
## Everything the Phase 8 views promise is done once here: one `AnimClock` phase (frozen under reduced motion, a held clock and while
## hidden; reduced motion switched on or off while open redraws at once), a `PerfGuard` that latches `degraded` after 3 s above 33 ms
## (subclasses drop flicker and particles on it), the fixed-seed CPUParticles2D recipe and its freeze rules, and the `compact` strip mode.
## Nothing here reads TIME or a wall clock. Particle budgets: ledger rows D-ANIM-022 (full view 24) and D-ANIM-023 (compact view 10).

const PARTICLES_FULL := 24
const PARTICLES_COMPACT := 10
const PARTICLE_SEED := 1701
const PARTICLE_FPS := 30

var host: Node:
	set(value):
		_disconnect_host()
		host = value
		if host != null and host.has_signal("snapshot_ready"):
			host.snapshot_ready.connect(_on_snapshot)
			var s: Variant = host.get("snapshot")
			if typeof(s) == TYPE_DICTIONARY and not (s as Dictionary).is_empty():
				apply(s)
var clock := AnimClock.new()
var perf := PerfGuard.new()
var unit := ""
## Height of this view inside an AnimStrip, in dp (ledger D-ANIM-024); a view with more to show sets a larger value in its _init.
var strip_height_dp := 160.0
var compact := false:
	set(value):
		compact = value
		_refresh_particle_budget()
		queue_redraw()

var _snap: Dictionary = {}
var _prev: Dictionary = {}
var _m: Dictionary = {}
var _particles: Array[CPUParticles2D] = []
var _was_frozen := false
var _stale := false                      # a snapshot arrived while hidden: the model is recomputed when shown or read


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


# ---------------------------------------------------------------- hooks for the subclass

## The pure model: snapshot and previous snapshot to a view model. Must return a valid still picture for `{}` and never throw.
func compute(_snap_data: Dictionary, _prev: Dictionary) -> Dictionary:
	return {}


## Paint the model. `phase` is the AnimClock phase (0..1); a still picture (reduced motion, held clock) must carry the same information
## by shape (chevrons, hatching, outline, icons), never by colour alone.
func paint(_model: Dictionary, _phase: float) -> void:
	pass


## True when the model wants its particles to emit (before the freeze, reduced-motion, visibility and degraded rules of `refresh_particles`).
func wants_particles(_model: Dictionary) -> bool:
	return false


# ---------------------------------------------------------------- public

func apply(snap: Dictionary, prev: Dictionary = {}) -> void:
	var before: Dictionary = prev if not prev.is_empty() else _snap
	_snap = snap
	_prev = before
	if not is_visible_in_tree():
		_stale = true
		return
	_stale = false
	_m = compute(snap, before)
	refresh_particles()
	queue_redraw()


func model() -> Dictionary:
	if _stale:
		_stale = false
		_m = compute(_snap, _prev)
	return _m


func degraded() -> bool:
	return perf.degraded


## No flicker or motion: reduced motion or a slow device.
func _calm() -> bool:
	return UiSettings.reduced_motion or perf.degraded


## Particles currently emitting (0 when stopped), for tests and the budget check.
func particle_count() -> int:
	var n := 0
	for p: CPUParticles2D in _particles:
		if p.emitting:
			n += p.amount
	return n


## The budget of this strip: ledger rows D-ANIM-022 (full) and D-ANIM-023 (compact).
func particle_budget() -> int:
	return PARTICLES_COMPACT if compact else PARTICLES_FULL


## A CPUParticles2D with the fixed-seed recipe of ADR 0005 (stills are repeatable). `amount` is clamped to the budget; the caller adds it as a
## child of a node of its own and sets position, color and motion. Stopped by default.
func make_particles(amount: int, lifetime: float, color: Color) -> CPUParticles2D:
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 16
	tex.height = 16
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(color, 1.0), Color(color, 0.0)])
	tex.gradient = g
	var p := CPUParticles2D.new()
	p.amount = clampi(amount, 1, particle_budget())
	p.lifetime = lifetime
	p.preprocess = lifetime
	p.texture = tex
	p.use_fixed_seed = true
	p.seed = PARTICLE_SEED
	p.fixed_fps = PARTICLE_FPS
	p.local_coords = true
	p.gravity = Vector2.ZERO
	p.emitting = false
	_particles.append(p)
	return p


## Stops or starts every emitter by the rules of the Phase 8 views: off under reduced motion, hidden, degraded, or when the model does not want
## them; a held clock freezes them (speed 0, restarted once so the seeded preprocess gives a repeatable still).
func refresh_particles() -> void:
	var want := wants_particles(_m) and not perf.degraded and not UiSettings.reduced_motion and is_visible_in_tree()
	var frozen := clock.hold
	for p: CPUParticles2D in _particles:
		p.visible = want                       # a stopped emitter is hidden too: with a held clock live particles never fade out
		p.speed_scale = 0.0 if frozen else 1.0
		if want != p.emitting or (want and frozen != _was_frozen):
			p.emitting = want
			if want:
				p.restart()
	_was_frozen = frozen


func _refresh_particle_budget() -> void:
	for p: CPUParticles2D in _particles:
		p.amount = mini(p.amount, particle_budget())


# ---------------------------------------------------------------- engine plumbing

func _ready() -> void:
	if _m.is_empty():
		_m = compute(_snap, _prev)       # not in _init: a subclass's own members do not exist yet there


func _enter_tree() -> void:
	# a strip taken out of the tree and put back (not freed) listens again
	if host != null and host.has_signal("snapshot_ready") and not host.snapshot_ready.is_connected(_on_snapshot):
		host.snapshot_ready.connect(_on_snapshot)
	if not UiSettings.bus.changed.is_connected(_on_setting):
		UiSettings.bus.changed.connect(_on_setting)


func _exit_tree() -> void:
	_disconnect_host()
	if UiSettings.bus.changed.is_connected(_on_setting):
		UiSettings.bus.changed.disconnect(_on_setting)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if _stale and is_visible_in_tree():
			_stale = false
			_m = compute(_snap, _prev)
			queue_redraw()
		refresh_particles()


func _on_setting(key: String) -> void:
	if key == "reduced_motion":
		_m = compute(_snap, _prev)       # a model may bake the setting in (flicker, motion): recompute so it is not stale until the next snapshot
		refresh_particles()
		queue_redraw()


func _disconnect_host() -> void:
	if host != null and is_instance_valid(host) and host.has_signal("snapshot_ready") and host.snapshot_ready.is_connected(_on_snapshot):
		host.snapshot_ready.disconnect(_on_snapshot)


func _on_snapshot(snap: Dictionary, prev: Dictionary) -> void:
	apply(snap, prev)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var moving := clock.is_moving()
	clock.advance(delta)
	if moving:
		var was := perf.degraded
		perf.feed(delta)
		if perf.degraded and not was:
			refresh_particles()
		queue_redraw()


func _draw() -> void:
	paint(_m, clock.phase)

class_name SandboxBar
extends HFlowContainer
## Phase 10: the sandbox clock, always under the tabs while Free Play runs (or while the game is paused): pause and resume,
## advance one tick while paused, 1x 2x 4x, and the speed actually reached. A message says so when the machine cannot keep up.
## UI only: the clock lives in SimHost and the sim only ever sees its fixed 0.1 s steps.

const SPEEDS := [1, 2, 4]

var host: Node
var kit: WidgetKit

var _pause: PanelButton
var _step: PanelButton
var _speeds := {}
var _status: Readout


func _ready() -> void:
	if host == null:
		host = get_node_or_null("/root/SimHost")
	if kit == null:
		kit = TngKit.new()
	name = "sandbox_bar"
	add_theme_constant_override("h_separation", int(UiScale.dp(6.0)))
	add_theme_constant_override("v_separation", int(UiScale.dp(4.0)))
	_pause = _button("sb_pause", 120.0)
	_pause.pressed.connect(toggle_pause)
	_step = _button("sb_step", 100.0)
	_step.pressed.connect(step_one)
	for n: int in SPEEDS:
		var b := _button("sb_speed_%d" % n, 70.0)
		var speed := n
		b.pressed.connect(func() -> void: set_speed(speed))
		_speeds[n] = b
	_status = kit.readout("Clock", "")
	_status.name = "sb_status"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.custom_minimum_size = Vector2(UiScale.dp(220.0), UiScale.row_h())
	_status.compact = true
	add_child(_status)
	if host != null:
		host.snapshot_ready.connect(_on_snapshot)
		host.scenario_changed.connect(_refresh)
		host.clock_changed.connect(_refresh)
	_refresh()


func _exit_tree() -> void:
	if host != null:
		for sig: Signal in [host.snapshot_ready, host.scenario_changed, host.clock_changed]:
			for c: Dictionary in sig.get_connections():
				if (c["callable"] as Callable).get_object() == self:
					sig.disconnect(c["callable"])


func _button(node_name: String, min_w: float) -> PanelButton:
	var b := kit.button()
	b.name = node_name
	b.custom_minimum_size = Vector2(UiScale.dp(min_w), UiScale.touch_min())
	add_child(b)
	return b


func toggle_pause() -> void:
	host.set_paused(not host.paused)


func step_one() -> bool:
	return host.step_paused()


func set_speed(n: int) -> void:
	host.set_speed(n)


func shown() -> bool:
	return host != null and (host.paused or not host.sandbox_info().is_empty())


func _on_snapshot(_s: Dictionary, _p: Dictionary) -> void:
	_refresh()


func _refresh() -> void:
	if _pause == null or host == null:
		return
	visible = shown()
	if not visible:
		return
	_pause.set_caption("RESUME" if host.paused else "PAUSE", "paused" if host.paused else "running")
	_pause.set_level(UiStatus.CAUTION if host.paused else UiStatus.OK)
	_pause.set_toggle_state(host.paused)
	_step.set_caption("STEP", "one tick" if host.paused else "pause first")
	_step.set_level(UiStatus.INFO if host.paused else UiStatus.OFF)
	for n: int in _speeds:
		var b: PanelButton = _speeds[n]
		b.set_caption("%dX" % n)
		b.set_level(UiStatus.OK if n == host.speed else UiStatus.OFF)
		b.set_toggle_state(n == host.speed)
	var tick := int(host.snapshot.get("tick", 0))
	var text := "T+ %s  TICK %d" % [UiStatus.clock(float(tick) * 0.1), tick]
	var level := UiStatus.INFO
	if host.paused:
		text += "  PAUSED"
	elif host.effective_speed > 0.0:
		text += "  ACTUAL %.1fX" % host.effective_speed
		if host.lagging():
			text += " BELOW %dX: THIS DEVICE CANNOT KEEP UP" % host.speed
			level = UiStatus.CAUTION
	_status.set_pair("Clock", text, level)

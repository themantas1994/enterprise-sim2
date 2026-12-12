class_name StationMenu
extends Control
## Station menu: one big button per panel id of the panel map (in ADR order), the scenario select and the
## scenario status readout. Emits panel_requested(panel_id).

signal panel_requested(panel_id: String)
signal sandbox_requested

var host: Node
var kit: WidgetKit

var _stations: HFlowContainer
var _scenarios: HFlowContainer
var _error: Label
var _sig := ""
var _buttons := {}
var _scroll: ScrollContainer
var _free_row: HFlowContainer
var _seed: LineEdit
var _free_msg: Label
var _seed_text := ""


func _ready() -> void:
	if host == null:
		host = get_node_or_null("/root/SimHost")
	if kit == null:
		kit = TngKit.new()
	if theme == null:
		theme = TngTheme.build()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := int(UiScale.dp(8.0))
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, m)
	add_child(margin)
	var frame := kit.frame("STATIONS")
	margin.add_child(frame)
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.body.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", int(UiScale.dp(6.0)))
	scroll.add_child(col)
	_error = Label.new()
	_error.add_theme_color_override("font_color", TngTokens.RED)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.visible = false
	col.add_child(_error)
	# Scenario select and status first, so they are in view on every screen.
	_scenarios = HFlowContainer.new()
	_scenarios.add_theme_constant_override("h_separation", int(UiScale.dp(8.0)))
	_scenarios.add_theme_constant_override("v_separation", int(UiScale.dp(6.0)))
	col.add_child(_scenarios)
	_free_row = HFlowContainer.new()
	_free_row.add_theme_constant_override("h_separation", int(UiScale.dp(8.0)))
	_free_row.add_theme_constant_override("v_separation", int(UiScale.dp(6.0)))
	col.add_child(_free_row)
	_seed = LineEdit.new()
	_seed.name = "free_seed"
	_seed.placeholder_text = "SEED (OPTIONAL)"
	_seed.text = _seed_text
	_seed.max_length = 12
	_seed.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_seed.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.touch_min())
	_seed.add_to_group("touch_target")
	_free_row.add_child(_seed)
	var fb := kit.button()
	fb.name = "free_play"
	fb.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.dp(52.0))
	fb.set_caption("Free play", "random faults")
	fb.pressed.connect(start_free_play)
	_free_row.add_child(fb)
	var sb := kit.button()   # Phase 10: starting configurations, fault modes, manual faults and the clock
	sb.name = "sandbox"
	sb.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.dp(52.0))
	sb.set_caption("Sandbox", "choose the start and the faults")
	sb.pressed.connect(func() -> void: sandbox_requested.emit())
	_free_row.add_child(sb)
	_free_msg = Label.new()
	_free_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_free_msg.add_theme_color_override("font_color", TngTokens.RED)
	_free_msg.visible = false
	col.add_child(_free_msg)
	var strip := StatusStrip.new()
	strip.host = host
	strip.kit = kit
	strip.show_reason = true
	col.add_child(strip)
	_stations = HFlowContainer.new()
	_stations.add_theme_constant_override("h_separation", int(UiScale.dp(8.0)))
	_stations.add_theme_constant_override("v_separation", int(UiScale.dp(6.0)))
	col.add_child(_stations)
	if host != null:
		host.snapshot_ready.connect(func(_s: Dictionary, _p: Dictionary) -> void: _refresh())
		host.scenario_changed.connect(_refresh)
	_refresh()


## Free play with the seed field: empty keeps the current seed, otherwise a whole number of 0 or more.
func start_free_play() -> bool:
	var t := _seed.text.strip_edges()
	var seed_in := -1
	if t != "":
		if not t.is_valid_int() or t.to_int() < 0:
			_free_msg.text = "SEED MUST BE A WHOLE NUMBER OF 0 OR MORE"
			_free_msg.visible = true
			return false
		seed_in = t.to_int()
	_free_msg.visible = false
	if host == null or not host.start_free_play(seed_in):
		_free_msg.text = "FREE PLAY COULD NOT START"
		_free_msg.visible = true
		return false
	return true


func capture_state() -> Dictionary:
	return {"scroll": _scroll.scroll_vertical if _scroll != null else 0, "seed": _seed.text if _seed != null else _seed_text}


func restore_state(d: Dictionary) -> void:
	_seed_text = str(d.get("seed", ""))
	if _seed != null:
		_seed.text = _seed_text


func restore_scroll(d: Dictionary) -> void:
	if _scroll != null:
		_scroll.scroll_vertical = int(d.get("scroll", 0))


func _refresh() -> void:
	if host == null:
		return
	_error.visible = not host.has_runtime()
	_error.text = ("NO SHIP LOADED: " + "; ".join(PackedStringArray(host.load_errors))).to_upper() if _error.visible else ""
	var pids: Array[String] = host.panel_ids()
	var sids: Array = host.scenario_ids()
	var sig := str(pids) + str(sids)
	if sig != _sig:
		_sig = sig
		_buttons.clear()
		for child in _stations.get_children():
			_stations.remove_child(child)
			child.queue_free()
		for child in _scenarios.get_children():
			_scenarios.remove_child(child)
			child.queue_free()
		for pid in pids:
			var b := kit.button()
			b.name = "station_" + pid
			b.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.dp(56.0))
			b.pressed.connect(func() -> void: panel_requested.emit(pid))
			_stations.add_child(b)
			_buttons[pid] = b
		for sid in sids:
			var b := kit.button()
			b.name = "scenario_" + str(sid)
			b.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.dp(52.0))
			b.set_caption(UiStatus.pretty(str(sid)), "start")
			var scenario_id := str(sid)
			b.pressed.connect(func() -> void: host.start_scenario(scenario_id))
			_scenarios.add_child(b)
	var comps: Dictionary = host.snapshot.get("components", {})
	for pid in pids:
		var level := UiStatus.OK
		for id in host.panel_components(pid):
			level = UiStatus.worse(level, UiStatus.level_of(comps.get(id, {})))
		var b: PanelButton = _buttons[pid]
		b.set_caption(host.panel_title(pid), "nominal" if level == UiStatus.OK else ("alarm" if level == UiStatus.ALARM else "check"))
		b.set_level(level)

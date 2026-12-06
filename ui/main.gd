extends Control
## Main shell: alert banner and scenario status on top, quick tabs, and the body, which opens on the station
## menu and swaps in the panel scenes and the save/load and options screens. Panels are loaded from
## res://ui/panels/panel_<id>.tscn. The whole UI (theme, header, tabs, body) is rebuilt when the window size
## changes (resize, phone rotation) or an option changes the text size, keeping the screen, the selection,
## pending confirms and scroll positions (capture_state / restore_state of the screens).

const PANEL_DIR := "res://ui/panels/"
const RESIZE_DELAY := 0.12   # s to wait after the last size_changed before rebuilding
const NOTICE_TICKS := 80   # how long an event notice replaces the alert text (8 s)
const SCREEN_OPTIONS := "options"
const SCREEN_SAVES := "saves"
const SCREEN_SANDBOX := "sandbox"

var host: Node
var kit: WidgetKit
## Tests set this to false to keep the player's real settings file out of the run.
var load_settings := true
var rebuilds := 0
## Window resizing sends size_changed every frame: the rebuild waits this long (s) for the size to settle.
## Tests set 0 for an immediate (next idle) rebuild.
var resize_delay := RESIZE_DELAY

var _ui: Control
var _banner: AlertBanner
var _tabs: HBoxContainer
var _tab_scroll: ScrollContainer
var _body: Control
var _node: Control
var _current := ""
var _notice := ""
var _notice_until := -1
var _last_tick := -1
var _last_level := ""
var _rebuild_queued := false
var _rebuild_token := 0
var _restore_gen := 0
var _building := false
var _pending_state := {}   # the state a scroll restore is still waiting to apply
var _audio: UiAudio


func _ready() -> void:
	if host == null:
		host = get_node_or_null("/root/SimHost")
	if kit == null:
		kit = TngKit.new()
	if load_settings:
		UiSettings.load_file()
		UiSettings.apply_orientation()
	_audio = UiAudio.new()
	_audio.name = "Audio"
	add_child(_audio)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if host != null:
		host.snapshot_ready.connect(_on_snapshot)
		host.scenario_changed.connect(_on_scenario_changed)
		host.station_requested.connect(show_panel)
	get_viewport().size_changed.connect(_on_size_changed)
	UiSettings.bus.changed.connect(_on_setting)
	_build_ui({})
	_on_snapshot(host.snapshot if host != null else {}, {})


func _exit_tree() -> void:
	if UiSettings.bus.changed.is_connected(_on_setting):
		UiSettings.bus.changed.disconnect(_on_setting)


func _on_setting(key: String) -> void:
	if key == "text_scale":
		queue_rebuild()


func _on_size_changed() -> void:
	if resize_delay <= 0.0:
		queue_rebuild()
		return
	_rebuild_token += 1
	_delayed_rebuild(_rebuild_token)


func _delayed_rebuild(token: int) -> void:
	await get_tree().create_timer(resize_delay).timeout
	if token == _rebuild_token and is_inside_tree():
		queue_rebuild()


func _on_scenario_changed() -> void:
	_clear_notice()
	_refresh_tabs()


## A notice belongs to the run that raised it: a load, a new scenario or free play drops it.
func _clear_notice() -> void:
	_notice = ""
	_notice_until = -1
	_last_tick = -1


## Rebuilds on the next idle moment (many size_changed signals in a frame make one rebuild).
func queue_rebuild() -> void:
	if _rebuild_queued:
		return
	_rebuild_queued = true
	_do_rebuild.call_deferred()


func _do_rebuild() -> void:
	_rebuild_queued = false
	rebuild()


func rebuild() -> void:
	# A rebuild right after another one: the new screen has not scrolled back yet, so keep the older state.
	var state := _pending_state.duplicate(true) if not _pending_state.is_empty() else capture_state()
	_build_ui(state)
	rebuilds += 1


func capture_state() -> Dictionary:
	var d := {"current": _current, "tabs": _tab_scroll.scroll_horizontal if _tab_scroll != null else 0}
	if _node != null and _node.has_method("capture_state"):
		d["node"] = _node.call("capture_state")
	return d


func _build_ui(state: Dictionary) -> void:
	if _ui != null:
		remove_child(_ui)
		_ui.queue_free()
		_ui = null
		_node = null
	var vis := get_viewport().get_visible_rect().size
	UiScale.view_w_dp = vis.x / maxf(UiScale.dp(1.0), 0.01)
	UiScale.compact = vis.y / maxf(UiScale.dp(1.0), 0.01) < UiScale.COMPACT_H_DP
	theme = TngTheme.build()
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ui)
	var bg := ColorRect.new()
	bg.color = TngTokens.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(bg)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", int(UiScale.dp(4.0)))
	_ui.add_child(col)
	var portrait := UiScale.is_stacked(self)
	var head: BoxContainer
	if portrait and not UiScale.compact:
		head = VBoxContainer.new()
	else:
		head = HBoxContainer.new()
	col.add_child(head)
	_banner = kit.banner()
	_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_banner.size_flags_stretch_ratio = 1.0
	if UiScale.compact:
		_banner.custom_minimum_size.y = UiScale.dp(46.0)   # not scaled with the text: the panel needs the room
	head.add_child(_banner)
	if not UiScale.compact:
		# On a short window the scenario status lives in the station menu and the engineering log.
		var strip := StatusStrip.new()
		strip.host = host
		strip.kit = kit
		strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		strip.size_flags_stretch_ratio = 2.5
		head.add_child(strip)
	_tab_scroll = ScrollContainer.new()
	_tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if UiScale.compact:
		# short window: alert banner and tabs share one row
		_tab_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tab_scroll.size_flags_stretch_ratio = 2.0
		head.add_child(_tab_scroll)
	else:
		col.add_child(_tab_scroll)
	_tabs = HBoxContainer.new()
	_tab_scroll.add_child(_tabs)
	var bar := SandboxBar.new()   # the Phase 10 clock: only visible while free play runs or the game is paused
	bar.host = host
	bar.kit = kit
	col.add_child(bar)
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_body)
	_build_tabs()
	_apply_alert()
	var id := str(state.get("current", ""))
	_building = true
	_open(id)
	_building = false
	if _node != null and state.has("node") and _node.has_method("restore_state"):
		_node.call("restore_state", state["node"])
	if state.has("node") or state.has("tabs"):
		_restore_scroll_later(_node, state)


## One pending scroll restore at a time: a newer rebuild cancels the older one.
func _restore_scroll_later(node: Control, state: Dictionary) -> void:
	_restore_gen += 1
	var gen := _restore_gen
	_pending_state = state
	for i in 3:
		await get_tree().process_frame
		if gen != _restore_gen or not is_inside_tree():
			return
	if is_instance_valid(node) and node == _node and state.has("node") and node.has_method("restore_scroll"):
		node.call("restore_scroll", state["node"])
	if is_instance_valid(_tab_scroll):
		_tab_scroll.scroll_horizontal = int(state.get("tabs", 0))
	_pending_state = {}


func _on_snapshot(snap: Dictionary, _prev: Dictionary) -> void:
	var ship: Dictionary = snap.get("ship", {})
	var tick := int(snap.get("tick", 0))
	if tick < _last_tick:
		_clear_notice()
	_last_tick = tick
	for ev: Dictionary in ship.get("events", []):
		match str(ev.get("type", "")):
			"field_degraded":
				_notice = "%s DEGRADED: %s" % [str(ev.get("system", "")).to_upper(), str(ev.get("hull", "")).to_upper()]
				_notice_until = tick + NOTICE_TICKS
			"core_kept":
				_notice = "CORE KEPT"
				_notice_until = tick + NOTICE_TICKS
			"free_play_warning":
				_notice = "WARNING: " + str(ev.get("text", ev.get("family", ""))).to_upper()
				_notice_until = tick + NOTICE_TICKS
			"free_play_escalation":
				_notice = "ESCALATING: " + str(ev.get("text", ev.get("family", ""))).to_upper()
				_notice_until = tick + NOTICE_TICKS
	var level := str(ship.get("alert", snap.get("alert", "green")))
	if _last_level != "" and level != _last_level:
		UiAudio.alert(level)
	_last_level = level
	_apply_alert(snap)


func _apply_alert(snap: Dictionary = {}) -> void:
	if _banner == null:
		return
	var s: Dictionary = snap if not snap.is_empty() else (host.snapshot if host != null else {})
	var tick := int(s.get("tick", 0))
	var level := str(s.get("ship", {}).get("alert", s.get("alert", "green")))
	_banner.set_alert(level, _notice if tick <= _notice_until else "")


func _build_tabs() -> void:
	for child in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	var pids: Array[String] = host.panel_ids() if host != null else []
	var h := UiScale.touch_min() if UiScale.compact else maxf(UiScale.touch_min(), UiScale.fs(18.0) * 2.0)
	_add_tab("tab_menu", "Stations", show_menu, h)
	_add_tab("tab_saves", "Save and load", show_saves, h)
	_add_tab("tab_options", "Options", show_options, h)
	_add_tab("tab_sandbox", "Sandbox", show_sandbox, h)
	for pid in pids:
		var p := pid
		_add_tab("tab_" + p, host.panel_title(p), func() -> void: show_panel(p), h)
	_tab_scroll.custom_minimum_size = Vector2(0, h + UiScale.dp(10.0) if UiScale.compact else maxf(UiScale.dp(60.0), h + UiScale.dp(10.0)))


func _add_tab(node_name: String, title: String, on_press: Callable, h: float) -> void:
	var b := kit.button()
	b.name = node_name
	var w := TngTokens.font().get_string_size(title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(UiScale.fs(20.0))).x + UiScale.dp(40.0)
	b.custom_minimum_size = Vector2(maxf(UiScale.dp(130.0), w), h)
	b.set_caption(title)
	b.pressed.connect(on_press)
	_tabs.add_child(b)


func _refresh_tabs() -> void:
	if _tabs == null or host == null:
		return
	var sig := str(host.panel_ids())
	if sig == _tab_sig():
		return
	_build_tabs()


func _tab_sig() -> String:
	var ids: Array[String] = []
	for c in _tabs.get_children():
		var n := str(c.name)
		if n.begins_with("tab_") and n not in ["tab_menu", "tab_saves", "tab_options", "tab_sandbox"]:
			ids.append(n.substr(4))
	return str(ids)


func show_menu() -> void:
	_open("")


func show_panel(panel_id: String) -> void:
	_open(panel_id)


func show_saves() -> void:
	_open(SCREEN_SAVES)


func show_options() -> void:
	_open(SCREEN_OPTIONS)


func show_sandbox() -> void:
	_open(SCREEN_SANDBOX)


func current() -> String:
	return _current


func _open(id: String) -> void:
	var node: Control = null
	if not _building:
		_pending_state = {}
		_restore_gen += 1
	match id:
		"":
			var m := StationMenu.new()
			m.host = host
			m.kit = kit
			m.panel_requested.connect(show_panel)
			m.sandbox_requested.connect(show_sandbox)
			node = m
		SCREEN_OPTIONS:
			var o := OptionsScreen.new()
			o.host = host
			o.kit = kit
			node = o
		SCREEN_SANDBOX:
			var sb := SandboxScreen.new()
			sb.host = host
			sb.kit = kit
			node = sb
		SCREEN_SAVES:
			var s := SaveLoadScreen.new()
			s.host = host
			s.kit = kit
			node = s
		_:
			var path := PANEL_DIR + "panel_%s.tscn" % id
			if not ResourceLoader.exists(path):
				return
			node = (load(path) as PackedScene).instantiate()
			node.set("host", host)
			node.set("kit", kit)
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_current = id
	_node = node
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	_body.add_child(node)

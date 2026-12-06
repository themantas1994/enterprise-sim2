class_name OptionsScreen
extends ScreenBase
## Options: master volume, mute, reduced motion, alert shapes and text size. Every change goes to UiSettings,
## which saves `user://settings.cfg` (never a ship save). The text size is applied when the slider is let go
## (a rebuild of the whole UI while a finger is on the slider would drop it).

var _volume: PanelSlider
var _dragging_volume := false
var _text: PanelSlider
var _toggles := {}
var _dragging_text := false


func _init() -> void:
	screen_title = "OPTIONS"


func _build_body() -> void:
	col.add_child(kit.caption("Sound"))
	_volume = kit.slider()
	_volume.name = "opt_volume"
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.setup_display("Master volume", 100.0, 0, "%")
	_volume.set_value_no_signal(UiSettings.master_volume)
	_volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume.drag_started.connect(func() -> void: _dragging_volume = true)
	_volume.value_changed.connect(func(v: float) -> void: UiSettings.set_master_volume(v, not _dragging_volume))
	_volume.drag_ended.connect(func(_c: bool) -> void:
		_dragging_volume = false
		UiSettings.set_master_volume(_volume.value)
		UiAudio.touch())
	col.add_child(_volume)
	var r1 := row()
	_toggle(r1, "muted", "Mute", func() -> void: UiSettings.set_muted(not UiSettings.muted), func() -> bool: return UiSettings.muted)
	col.add_child(kit.caption("Accessibility"))
	var r2 := row()
	_toggle(r2, "reduced_motion", "Reduced motion", func() -> void: UiSettings.set_reduced_motion(not UiSettings.reduced_motion), func() -> bool: return UiSettings.reduced_motion)
	_toggle(r2, "alert_shapes", "Alert shapes", func() -> void: UiSettings.set_alert_shapes(not UiSettings.alert_shapes), func() -> bool: return UiSettings.alert_shapes)
	_toggle(r2, "lock_landscape", "Lock to landscape", func() -> void: UiSettings.set_lock_landscape(not UiSettings.lock_landscape), func() -> bool: return UiSettings.lock_landscape)
	_text = kit.slider()
	_text.name = "opt_text_scale"
	_text.min_value = UiSettings.TEXT_SCALE_MIN
	_text.max_value = UiSettings.TEXT_SCALE_MAX
	_text.step = 0.1
	_text.setup_display("Text size", 100.0, 0, "%")
	_text.set_value_no_signal(UiSettings.text_scale)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.drag_started.connect(func() -> void: _dragging_text = true)
	_text.drag_ended.connect(func(_c: bool) -> void:
		_dragging_text = false
		UiSettings.set_text_scale(_text.value))
	_text.value_changed.connect(func(v: float) -> void:
		if not _dragging_text:
			UiSettings.set_text_scale(v))
	col.add_child(_text)
	var note := Label.new()
	note.text = "REDUCED MOTION STOPS BLINKING: ALERTS STAY LIT AND KEEP THEIR SHAPE AND TEXT."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", TngTokens.LAVENDER)
	col.add_child(note)
	_sync()
	_text.value_changed.connect(func(_v: float) -> void: _sync_text_label())
	UiSettings.bus.changed.connect(_on_setting)


func _exit_tree() -> void:
	if UiSettings.bus.changed.is_connected(_on_setting):
		UiSettings.bus.changed.disconnect(_on_setting)


func _toggle(parent: Container, key: String, caption: String, on_press: Callable, state: Callable) -> void:
	var b := kit.button()
	b.name = "opt_" + key
	b.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.dp(56.0))
	b.set_caption(caption, "OFF")
	b.pressed.connect(on_press)
	parent.add_child(b)
	_toggles[key] = [b, caption, state]


## The slider shows the size that applies: on a narrow window the option is capped (UiScale.text_factor).
func _sync_text_label() -> void:
	var eff := UiScale.text_factor()
	var capped := eff < UiSettings.text_scale - 0.005
	_text.setup_display("Text size (capped)" if capped else "Text size", 100.0, 0, "%")
	_text.value_override = "%d%%" % int(round(eff * 100.0)) if capped else ""
	_text.queue_redraw()


func _on_setting(_key: String) -> void:
	_sync()


func _sync() -> void:
	for key: String in _toggles:
		var t: Array = _toggles[key]
		var on: bool = t[2].call()
		var b: PanelButton = t[0]
		b.set_caption(t[1], "ON" if on else "OFF")
		b.set_level(UiStatus.OK if on else UiStatus.OFF)
		b.set_toggle_state(on)
	if _volume != null:
		_volume.set_value_no_signal(UiSettings.master_volume)
		_volume.queue_redraw()
	if _text != null and not _dragging_text:
		_text.set_value_no_signal(UiSettings.text_scale)
		_sync_text_label()

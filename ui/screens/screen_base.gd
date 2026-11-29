class_name ScreenBase
extends Control
## Base of the menu screens (options, save/load): a margin, a titled frame and a scrolling column. Subclasses
## fill `col` in `_build_body()`. A rebuild of the UI (window resize, rotation, text size) captures the screen's
## state with `capture_state()` and gives it back with `restore_state()` and `restore_scroll()`.

var host: Node
var kit: WidgetKit
var screen_title := ""

var col: VBoxContainer
var scroll: ScrollContainer
var _pending_scroll := 0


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
	var frame := kit.frame(screen_title)
	margin.add_child(frame)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.body.add_child(scroll)
	col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", int(UiScale.dp(8.0)))
	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_right", int(UiScale.dp(12.0)))
	cm.add_theme_constant_override("margin_bottom", int(UiScale.dp(24.0)))   # the last control scrolls fully into view
	cm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cm.add_child(col)
	scroll.add_child(cm)
	_build_body()


func _build_body() -> void:
	pass


## A wrapping row of controls.
func row() -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", int(UiScale.dp(8.0)))
	r.add_theme_constant_override("v_separation", int(UiScale.dp(6.0)))
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(r)
	return r


## A message line that wraps (long error texts must not be cut).
func message_label() -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.visible = false
	col.add_child(l)
	return l


func capture_state() -> Dictionary:
	return {"scroll": scroll.scroll_vertical if scroll != null else 0}


func restore_state(_d: Dictionary) -> void:
	pass


## Called a couple of frames after the rebuild, when the content has its size.
func restore_scroll(d: Dictionary) -> void:
	if scroll != null:
		scroll.scroll_vertical = int(d.get("scroll", 0))

class_name PanelButton
extends Button
## Era-independent button interface. Panels create buttons through the widget kit and only use this API; the
## era kit subclass decides the look. The caption is drawn by the era subclass (text stays empty).
## A button is also used as a selectable tile: sub-caption, status level and a fill fraction (-1 = none).

var caption := ""
var sub_caption := ""
var level := UiStatus.OK
var fill := -1.0
var selected := false
## A toggle shows its state: `is_on` lights the frame (ON), an off toggle keeps the normal colour (OFF).
var toggle := false
var is_on := false


func _init() -> void:
	custom_minimum_size = Vector2(UiScale.touch_min(), UiScale.touch_min())
	focus_mode = Control.FOCUS_ALL
	add_to_group("touch_target")
	button_down.connect(UiAudio.touch)


func set_caption(main: String, sub: String = "") -> void:
	var cap := main.to_upper()
	var sub_cap := sub.to_upper()
	if cap == caption and sub_cap == sub_caption:
		return
	caption = cap
	sub_caption = sub_cap
	tooltip_text = (caption + " " + sub_caption).strip_edges()
	queue_redraw()


func set_level(value: String) -> void:
	if value == level:
		return
	level = value
	queue_redraw()


func set_fill(value: float) -> void:
	if is_equal_approx(value, fill):
		return
	fill = value
	queue_redraw()


## True when the era's drawing had to cut a caption with an ellipsis (tests check this).
func is_truncated() -> bool:
	return false


## Font sizes the era's drawing uses for the caption and the sub-caption.
func drawn_font_sizes() -> Array:
	return []


func set_selected(value: bool) -> void:
	if value == selected:
		return
	selected = value
	queue_redraw()


## Turns the button into a toggle control and sets its state (the era draws the lit frame).
func set_toggle_state(on: bool) -> void:
	if toggle and is_on == on:
		return
	toggle = true
	is_on = on
	queue_redraw()

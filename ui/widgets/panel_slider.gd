class_name PanelSlider
extends HSlider
## Era-independent slider (0..1 by default) with its own label and value text, so it needs no separate readout.
## The era subclass draws it. Touch target.

var label := ""
var value_scale := 1.0      # shown value = value * value_scale
var value_decimals := 0
var value_suffix := ""
## When set, shown instead of the value (a value that is capped elsewhere shows what applies).
var value_override := ""


func _init() -> void:
	min_value = 0.0
	max_value = 1.0
	step = 0.05
	custom_minimum_size = Vector2(UiScale.dp(180.0), maxf(UiScale.dp(52.0), UiScale.fs(18.0) * 2.4))
	add_to_group("touch_target")


func setup_display(label_text: String, scale_factor: float = 1.0, decimals: int = 0, suffix: String = "") -> void:
	label = label_text.to_upper()
	value_scale = scale_factor
	value_decimals = decimals
	value_suffix = suffix
	_grow_to_fit()
	queue_redraw()


## True when the era's drawing had to cut the label with an ellipsis (tests check this).
func is_clipped() -> bool:
	return false


## Local rectangles of the drawn label and value (tests measure the gaps between neighbours).
func text_rects() -> Dictionary:
	return {}


## Widest value text: the longer of the texts at the minimum and the maximum.
func widest_value_text() -> String:
	var a := ("%." + str(value_decimals) + "f") % (min_value * value_scale) + value_suffix
	var b := ("%." + str(value_decimals) + "f") % (max_value * value_scale) + value_suffix
	return a if a.length() > b.length() else b


## The era sets how wide label and value need to be; the default keeps the minimum size.
func _grow_to_fit() -> void:
	pass


func value_text() -> String:
	if value_override != "":
		return value_override
	return ("%." + str(value_decimals) + "f") % (value * value_scale) + value_suffix

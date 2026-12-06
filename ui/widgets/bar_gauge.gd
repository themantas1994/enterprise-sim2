class_name BarGauge
extends Control
## Era-independent horizontal bar gauge: label, a fill from 0 to max, a numeric text and a status level.

var label := ""
var value := 0.0
var max_value := 1.0
var value_text := ""
var level := UiStatus.OK


func _init() -> void:
	custom_minimum_size = Vector2(UiScale.dp(120.0), UiScale.row_h())


## True when the era's drawing had to cut the label or the value text.
func is_clipped() -> bool:
	return false


func set_label(text: String) -> void:
	var lab := text.to_upper()
	if lab == label:
		return
	label = lab
	queue_redraw()


func set_reading(v: float, max_v: float, status_level: String, text: String = "") -> void:
	var max_new := maxf(max_v, 0.000001)
	var text_new := text if text != "" else str(snappedf(v, 0.1))
	if v == value and max_new == max_value and status_level == level and text_new == value_text:
		return
	value = v
	max_value = max_new
	level = status_level
	value_text = text_new
	queue_redraw()


func fraction() -> float:
	return clampf(value / max_value, 0.0, 1.0)

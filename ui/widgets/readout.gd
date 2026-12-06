class_name Readout
extends Control
## Era-independent label plus value readout with a status level marker.

var label := ""
var value_text := ""
var level := UiStatus.INFO
## Compact readouts put the value right after the label instead of at the right edge (for header strips).
var compact := false


func _init() -> void:
	custom_minimum_size = Vector2(UiScale.dp(120.0), UiScale.row_h())


## True when the era's drawing had to cut the label or the value with an ellipsis (tests check this).
func is_clipped() -> bool:
	return false


func set_pair(label_text: String, text: String, status_level: String = UiStatus.INFO) -> void:
	var lab := label_text.to_upper()
	var val := text.to_upper()
	if lab == label and val == value_text and status_level == level:
		return
	label = lab
	value_text = val
	level = status_level
	queue_redraw()

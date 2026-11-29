class_name SegBar
extends Control
## Era-independent segmented bar: a label, `total` equal segments of which the first `on` are filled, a status
## level and a value text. Filled and hollow segments differ by shape (not by colour alone). The era subclass
## draws it.

var label := ""
var on := 0
var total := 1
var value_text := ""
var level := UiStatus.OK


func _init() -> void:
	custom_minimum_size = Vector2(UiScale.dp(120.0), UiScale.dp(32.0))


## True when the era's drawing had to cut the label or the value text.
func is_clipped() -> bool:
	return false


func set_segments(on_count: int, total_count: int, status_level: String, text: String = "", label_text: String = "") -> void:
	on = clampi(on_count, 0, maxi(total_count, 0))
	total = maxi(total_count, 1)
	level = status_level
	value_text = text if text != "" else "%d/%d" % [on, total]
	if label_text != "":
		label = label_text.to_upper()
	queue_redraw()


func set_label(text: String) -> void:
	label = text.to_upper()
	queue_redraw()

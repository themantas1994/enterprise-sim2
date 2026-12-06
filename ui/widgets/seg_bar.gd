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
	custom_minimum_size = Vector2(UiScale.dp(120.0), UiScale.row_h())


## True when the era's drawing had to cut the label or the value text.
func is_clipped() -> bool:
	return false


func set_segments(on_count: int, total_count: int, status_level: String, text: String = "", label_text: String = "") -> void:
	var on_new := clampi(on_count, 0, maxi(total_count, 0))
	var total_new := maxi(total_count, 1)
	var text_new := text if text != "" else "%d/%d" % [on_new, total_new]
	var label_new := label_text.to_upper() if label_text != "" else label
	if on_new == on and total_new == total and status_level == level and text_new == value_text and label_new == label:
		return
	on = on_new
	total = total_new
	level = status_level
	value_text = text_new
	label = label_new
	queue_redraw()


func set_label(text: String) -> void:
	var lab := text.to_upper()
	if lab == label:
		return
	label = lab
	queue_redraw()

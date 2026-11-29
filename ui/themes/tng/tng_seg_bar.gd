class_name TngSegBar
extends SegBar
## LCARS segmented bar: filled blocks for working segments, outlined blocks for the rest, level marker at the end.


func is_clipped() -> bool:
	var font := get_theme_font("font", "Label")
	var fs := get_theme_font_size("font_size", "Label")
	var label_w := minf(size.x * 0.34, UiScale.dp(150.0))
	var value_w := minf(size.x * 0.24, UiScale.dp(90.0))
	return TngTokens.fit(font, label, fs, label_w) != label or TngTokens.fit(font, value_text, fs, value_w) != value_text


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var fs := get_theme_font_size("font_size", "Label")
	var color := TngTokens.level_color(level)
	var label_w := minf(size.x * 0.34, UiScale.dp(150.0))
	var value_w := minf(size.x * 0.24, UiScale.dp(90.0))
	var ty := size.y * 0.5 + fs * 0.35
	draw_string(font, Vector2(0, ty), TngTokens.fit(font, label, fs, label_w), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TngTokens.TEXT)
	var area := Rect2(Vector2(label_w + UiScale.dp(6.0), size.y * 0.18), Vector2(maxf(4.0, size.x - label_w - value_w - UiScale.dp(14.0)), size.y * 0.64))
	var gap := minf(UiScale.dp(2.0), area.size.x / float(total) * 0.25)
	var seg_w := maxf(1.0, (area.size.x - gap * float(total - 1)) / float(total))
	for i in total:
		var r := Rect2(Vector2(area.position.x + float(i) * (seg_w + gap), area.position.y), Vector2(seg_w, area.size.y))
		if i < on:
			draw_rect(r, color)
		else:
			draw_rect(r, TngTokens.DIM, false, maxf(1.0, UiScale.dp(1.0)))
	draw_string(font, Vector2(size.x - value_w, ty), TngTokens.fit(font, value_text, fs, value_w), HORIZONTAL_ALIGNMENT_RIGHT, value_w, fs, TngTokens.TEXT)

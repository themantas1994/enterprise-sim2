class_name TngSegBar
extends SegBar
## LCARS segmented bar: filled blocks for working segments, outlined blocks for the rest, level marker at the end.


func is_clipped() -> bool:
	var font := get_theme_font("font", "Label")
	var fs := get_theme_font_size("font_size", "Label")
	var label_w := TngTokens.bar_label_w(size.x)
	var value_w := TngTokens.bar_value_w(size.x)
	return TngTokens.fit(font, label, TngTokens.fit_size(font, label, fs, label_w), label_w) != label or TngTokens.fit(font, value_text, TngTokens.fit_size(font, value_text, fs, value_w), value_w) != value_text


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var fs := get_theme_font_size("font_size", "Label")
	var color := TngTokens.level_color(level)
	var label_w := TngTokens.bar_label_w(size.x)
	var value_w := TngTokens.bar_value_w(size.x)
	var lfs := TngTokens.fit_size(font, label, fs, label_w)
	draw_string(font, Vector2(0, size.y * 0.5 + lfs * 0.35), TngTokens.fit(font, label, lfs, label_w), HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, TngTokens.TEXT)
	var area := Rect2(Vector2(label_w + UiScale.dp(6.0), size.y * 0.18), Vector2(maxf(4.0, size.x - label_w - value_w - UiScale.dp(14.0)), size.y * 0.64))
	var gap := minf(UiScale.dp(2.0), area.size.x / float(total) * 0.25)
	var seg_w := maxf(1.0, (area.size.x - gap * float(total - 1)) / float(total))
	for i in total:
		var r := Rect2(Vector2(area.position.x + float(i) * (seg_w + gap), area.position.y), Vector2(seg_w, area.size.y))
		if i < on:
			draw_rect(r, color)
		else:
			draw_rect(r, TngTokens.DIM, false, maxf(1.0, UiScale.dp(1.0)))
	var vfs := TngTokens.fit_size(font, value_text, fs, value_w)
	draw_string(font, Vector2(size.x - value_w, size.y * 0.5 + vfs * 0.35), TngTokens.fit(font, value_text, vfs, value_w), HORIZONTAL_ALIGNMENT_RIGHT, value_w, vfs, TngTokens.TEXT)

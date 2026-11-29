class_name TngBarGauge
extends BarGauge
## LCARS horizontal bar: label left, flat bar with square end blocks in the middle, number right.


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
	var bar := Rect2(Vector2(label_w + UiScale.dp(6.0), size.y * 0.18), Vector2(maxf(4.0, size.x - label_w - value_w - UiScale.dp(14.0)), size.y * 0.64))
	draw_rect(bar, TngTokens.DIM.darkened(0.5))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fraction(), bar.size.y)), color)
	TngTokens.draw_marker(self, level, Vector2(bar.end.x - bar.size.y * 0.5, bar.get_center().y), bar.size.y * 0.28, TngTokens.BLACK, color)
	var vfs := TngTokens.fit_size(font, value_text, fs, value_w)
	draw_string(font, Vector2(size.x - value_w, size.y * 0.5 + vfs * 0.35), TngTokens.fit(font, value_text, vfs, value_w), HORIZONTAL_ALIGNMENT_RIGHT, value_w, vfs, TngTokens.TEXT)

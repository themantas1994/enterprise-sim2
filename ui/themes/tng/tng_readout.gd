class_name TngReadout
extends Readout
## LCARS readout: small pastel label, large value, level marker.


func is_clipped() -> bool:
	var font := get_theme_font("font", "Label")
	var fs := get_theme_font_size("font_size", "Label")
	var x := UiScale.dp(7.0) * 2.4
	var label_w := size.x * 0.45
	if compact:
		label_w = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + UiScale.dp(8.0)
	var value_w := maxf(0.0, size.x - x - label_w)
	if not compact:
		var need := font.get_string_size(value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + UiScale.dp(6.0)
		if need > value_w:
			label_w = maxf(size.x * 0.25, size.x - x - need)
			value_w = maxf(0.0, size.x - x - label_w)
	return TngTokens.fit(font, label, fs, label_w - UiScale.dp(4.0)) != label or TngTokens.fit(font, value_text, fs, value_w) != value_text


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var fs := get_theme_font_size("font_size", "Label")
	var color := TngTokens.level_color(level)
	var m := UiScale.dp(7.0)
	TngTokens.draw_marker(self, level, Vector2(m, size.y * 0.5), m * 0.8, color)
	var x := m * 2.4
	var ty := size.y * 0.5 + fs * 0.35
	var label_w := size.x * 0.45
	if compact:
		label_w = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + UiScale.dp(8.0)
	var value_w := maxf(0.0, size.x - x - label_w)
	if not compact:
		# Keep the value readable: the label gives way when the value needs the room.
		var need := font.get_string_size(value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + UiScale.dp(6.0)
		if need > value_w:
			label_w = maxf(size.x * 0.25, size.x - x - need)
			value_w = maxf(0.0, size.x - x - label_w)
	draw_string(font, Vector2(x, ty), TngTokens.fit(font, label, fs, label_w - UiScale.dp(4.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TngTokens.PEACH)
	var shown := TngTokens.fit(font, value_text, fs, value_w)
	var tw := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(x + label_w + (0.0 if compact else maxf(0.0, value_w - tw)), ty), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TngTokens.TEXT)

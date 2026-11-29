class_name TngReadout
extends Readout
## LCARS readout: small pastel label, large value, level marker. A label or value that does not fit shrinks
## down to the 16 dp floor (TngTokens.floor_font) before it is cut with an ellipsis.


## Widths and font sizes of the label and the value for the current size.
func _layout() -> Dictionary:
	var font := get_theme_font("font", "Label")
	var fs := get_theme_font_size("font_size", "Label")
	var m := UiScale.dp(7.0)
	var x := m * 2.4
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
	var lw := label_w - UiScale.dp(4.0)
	var lfs := TngTokens.fit_size(font, label, fs, lw)
	var vfs := TngTokens.fit_size(font, value_text, fs, value_w)
	return {"font": font, "fs": fs, "m": m, "x": x, "label_w": label_w, "value_w": value_w, "lw": lw, "lfs": lfs, "vfs": vfs,
		"label": TngTokens.fit(font, label, lfs, lw), "value": TngTokens.fit(font, value_text, vfs, value_w)}


func is_clipped() -> bool:
	var l := _layout()
	return l["label"] != label or l["value"] != value_text


func _draw() -> void:
	var l := _layout()
	var font: Font = l["font"]
	var color := TngTokens.level_color(level)
	var m: float = l["m"]
	TngTokens.draw_marker(self, level, Vector2(m, size.y * 0.5), m * 0.8, color)
	var x: float = l["x"]
	var fs: int = l["fs"]
	var lfs: int = l["lfs"]
	var vfs: int = l["vfs"]
	draw_string(font, Vector2(x, size.y * 0.5 + lfs * 0.35), l["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, TngTokens.PEACH)
	var shown: String = l["value"]
	var tw := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs).x
	var value_w: float = l["value_w"]
	draw_string(font, Vector2(x + float(l["label_w"]) + (0.0 if compact else maxf(0.0, value_w - tw)), size.y * 0.5 + vfs * 0.35), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs, TngTokens.TEXT)

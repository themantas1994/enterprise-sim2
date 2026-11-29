class_name TngSlider
extends PanelSlider
## LCARS slider: flat track with a pill knob. The grabber icon is an invisible placeholder that only sets the
## knob size for the engine's hit testing; the visible knob is drawn here.


func _init() -> void:
	super._init()
	# Fully transparent grabber icon: it only sets the knob size for hit testing; the knob is drawn in _draw.
	var img := Image.create_empty(maxi(1, int(UiScale.dp(48.0))), maxi(1, int(UiScale.dp(48.0))), false, Image.FORMAT_RGBA8)
	var k := ImageTexture.create_from_image(img)
	for icon_name in ["grabber", "grabber_highlight", "grabber_disabled"]:
		add_theme_icon_override(icon_name, k)
	for sb in ["slider", "grabber_area", "grabber_area_highlight"]:
		add_theme_stylebox_override(sb, StyleBoxEmpty.new())


const PAD := 8.0   # layout units of clear space at each end of the text line: neighbours never touch
const GAP_DP := 16.0


func _font_size() -> int:
	return TngTokens.min_font() + int(UiScale.dp(2.0))


func _texts() -> Dictionary:
	var font := get_theme_font("font", "Label")
	var fs := _font_size()
	var vw := font.get_string_size(value_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var avail := maxf(0.0, size.x - PAD * 2.0 - vw - UiScale.dp(GAP_DP))
	var shown := TngTokens.fit(font, label, fs, avail)
	return {"fs": fs, "vw": vw, "label_shown": shown, "label_w": font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x}


func is_clipped() -> bool:
	return _texts()["label_shown"] != label


func text_rects() -> Dictionary:
	var t := _texts()
	var fs: int = t["fs"]
	return {"label": Rect2(PAD, 0.0, float(t["label_w"]), float(fs)), "value": Rect2(size.x - PAD - float(t["vw"]), 0.0, float(t["vw"]), float(fs))}


## Wide enough for the whole label, the widest value and a gap between them.
func _grow_to_fit() -> void:
	var font := TngTokens.font()
	var fs := _font_size()
	var need := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + font.get_string_size(widest_value_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + PAD * 2.0 + UiScale.dp(GAP_DP) + 2.0
	if UiScale.view_w_dp > 0.0:
		need = minf(need, UiScale.dp(UiScale.view_w_dp * 0.8))   # never wider than the window
	custom_minimum_size.x = maxf(custom_minimum_size.x, need)


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var t := _texts()
	var fs: int = t["fs"]
	var knob_w := UiScale.dp(48.0)
	var track_h := UiScale.dp(8.0)
	var y := size.y * 0.72
	draw_string(font, Vector2(PAD, fs), t["label_shown"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TngTokens.PEACH)
	draw_string(font, Vector2(size.x - PAD - float(t["vw"]), fs), value_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TngTokens.TEXT)
	var track := Rect2(Vector2(knob_w * 0.5, y - track_h * 0.5), Vector2(maxf(1.0, size.x - knob_w), track_h))
	draw_rect(track, TngTokens.DIM)
	var ratio := 0.0 if max_value <= min_value else (value - min_value) / (max_value - min_value)
	draw_rect(Rect2(track.position, Vector2(track.size.x * ratio, track_h)), TngTokens.LAVENDER)
	var knob := StyleBoxFlat.new()
	knob.bg_color = TngTokens.PEACH if editable else TngTokens.DIM
	knob.set_corner_radius_all(int(UiScale.dp(13.0)))
	draw_style_box(knob, Rect2(Vector2(track.position.x + track.size.x * ratio - knob_w * 0.4, y - UiScale.dp(13.0)), Vector2(knob_w * 0.8, UiScale.dp(26.0))))

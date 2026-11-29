class_name AlertBanner
extends Control
## Era-independent alert banner. Levels "green", "yellow", "red" differ by shape and blink as well as colour
## (PLAN section 6): green is a plain pill, yellow has angled ends and blinks slowly, red has hazard teeth and
## blinks fast. `reduced_motion` stops the blinking and keeps the shapes.

const BLINK_PERIOD := {"green": 0.0, "yellow": 1.2, "red": 0.5}

var alert := "green"
var text := ""
var reduced_motion := false
## Draw the distinct glyph per level (option alert_shapes). The outline shape and the text are always there.
var show_glyph := true
var phase_on := true
var _clock := 0.0


func _init() -> void:
	apply_settings()
	custom_minimum_size = Vector2(UiScale.dp(160.0), UiScale.dp(40.0) * maxf(1.0, UiSettings.text_scale))
	set_process(true)


func _ready() -> void:
	UiSettings.bus.changed.connect(_on_setting)


func _exit_tree() -> void:
	if UiSettings.bus.changed.is_connected(_on_setting):
		UiSettings.bus.changed.disconnect(_on_setting)


func _on_setting(_key: String) -> void:
	apply_settings()


## Reads reduced_motion and alert_shapes from UiSettings.
func apply_settings() -> void:
	reduced_motion = UiSettings.reduced_motion
	show_glyph = UiSettings.alert_shapes
	if blink_period() <= 0.0:
		phase_on = true
	queue_redraw()


## Glyph drawn per level: circle (green), triangle (yellow), square with a cross (red).
static func glyph_for(level: String) -> String:
	match level:
		"yellow":
			return "triangle"
		"red":
			return "square_cross"
	return "circle"


## Everything that tells the levels apart without colour: outline shape, glyph, text and blinking.
func signature() -> Dictionary:
	return {"shape": shape(), "glyph": glyph_for(alert) if show_glyph else "", "text": text, "blinks": blink_period() > 0.0}


func set_alert(level: String, label_text: String = "") -> void:
	alert = level if BLINK_PERIOD.has(level) else "green"
	text = label_text if label_text != "" else default_text(alert)
	queue_redraw()


static func default_text(level: String) -> String:
	match level:
		"yellow":
			return "YELLOW ALERT"
		"red":
			return "RED ALERT"
	return "CONDITION GREEN"


## Outline of the banner: "pill" (green), "angled" (yellow), "teeth" (red). Differs per level, not by colour.
func shape() -> String:
	match alert:
		"yellow":
			return "angled"
		"red":
			return "teeth"
	return "pill"


func blink_period() -> float:
	return 0.0 if reduced_motion else float(BLINK_PERIOD.get(alert, 0.0))


func _process(delta: float) -> void:
	var period := blink_period()
	var on := true
	if period > 0.0:
		_clock = fmod(_clock + delta, period)
		on = _clock < period * 0.5
	if on != phase_on:
		phase_on = on
		queue_redraw()

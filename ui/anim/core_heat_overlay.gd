class_name CoreHeatOverlay
extends Node2D
## Phase 9 A2: what the core view shows about heat, drawn from a CoreHeatModel result in the core view's design space (the chamber at the origin):
## a 270 degree thermometer arc (20 segments, lit up to the heat, ticks at the heat threshold and the critical temperature), a dashed
## overload ring that turns while moving, a draining breach-countdown ring with its seconds, a field-low triangle, and per coolant loop a level
## bar and heat ticks. Every state also shows by shape and text (segments, dashes, ring, ticks, words), never by colour alone. Reduced motion or a
## held clock freezes the dash rotation: the still picture is the same drawing at phase 0. Tuning: ledger rows D-ANIM-090 to D-ANIM-096.

const SEGMENTS := 20
const ARC_RADIUS := 156.0
const ARC_START := deg_to_rad(135.0)
const ARC_SPAN := deg_to_rad(270.0)
const OVERLOAD_RADIUS := 172.0
const OVERLOAD_DASHES := 24
const COUNT_RADIUS := 188.0
const FAULT_RADIUS := 100.0
const LEVEL_X := -244.0
const LEVEL_W := 12.0
const LEVEL_Y0 := -280.0
const LEVEL_H := 560.0
const TICK_X := -258.0
const TEXT_SIZE := 20
const TEXT_X := 224.0
const TEXT_W := 118.0
const COMPACT_SCALE := 0.78    # the compact strip is 300 design units tall: the rings (up to radius 197) are drawn smaller there

var m: Dictionary = {}
var compact := false
var phase := 0.0
var moving := false


func set_model(model_in: Dictionary, is_compact: bool) -> void:
	m = model_in
	compact = is_compact
	scale = Vector2.ONE * (COMPACT_SCALE if compact else 1.0)
	queue_redraw()


func set_phase(p: float, is_moving: bool) -> void:
	phase = p
	moving = is_moving
	if bool(m.get("overload", false)) or str(m.get("cue", "none")) != "none":
		queue_redraw()


static func stage_color(stage: String) -> Color:
	match stage:
		"warm":
			return TngTokens.AMBER
		"hot":
			return TngTokens.SALMON
		"critical":
			return TngTokens.RED
	return TngTokens.TAN


# ---------------------------------------------------------------- queries (tests)

func lit_segments() -> int:
	return roundi(float(m.get("heat", 0.0)) * float(SEGMENTS))


func overload_ring_visible() -> bool:
	return bool(m.get("overload", false))


func fault_ring_visible() -> bool:
	return str(m.get("cue", "none")) == "fault"


func countdown_visible() -> bool:
	var cue := str(m.get("cue", "none"))
	return cue == "countdown" or cue == "breach"


func countdown_fraction() -> float:
	return float(m.get("countdown_frac", 0.0)) if countdown_visible() else 0.0


func level_fill(loop_id: String) -> float:
	return float((m.get("loops", {}) as Dictionary).get(loop_id, {}).get("level", 0.0))


## Heat ticks beside a loop's level bar: 0 cool, 1 warm, 2 hot, 3 critical.
func heat_ticks(loop_id: String) -> int:
	return CoreHeatModel.STAGES.find(str((m.get("loops", {}) as Dictionary).get(loop_id, {}).get("stage", "cool")))


func caption() -> String:
	var cue := str(m.get("cue", "none"))
	if cue == "breach":
		return "BREACH"
	if cue == "countdown":
		return "BREACH %d S" % roundi(float(m.get("countdown_s", 0.0)))
	if cue == "fault":
		return "CORE FAULT"
	if bool(m.get("overload", false)):
		return "OVERLOAD"
	if cue == "warning":
		return "HEAT " + str(m.get("stage", "")).to_upper()
	return ""


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if m.is_empty():
		return
	var heat := float(m.get("heat", 0.0))
	var col := stage_color(str(m.get("stage", "cool")))
	var lit := lit_segments()
	var seg := ARC_SPAN / float(SEGMENTS)
	for i in SEGMENTS:
		var a0 := ARC_START + seg * float(i) + 0.02
		var on := i < lit
		draw_arc(Vector2.ZERO, ARC_RADIUS, a0, a0 + seg - 0.04, 6, col if on else TngTokens.DIM, 9.0 if on else 3.0)
	# ticks: the heat threshold (D-CORE-004 game scale) and the critical temperature
	for t: float in [(CoreHeatModel.WARN - CoreHeatModel.AMBIENT) / (CoreHeatModel.CRIT - CoreHeatModel.AMBIENT), 1.0]:
		var a := ARC_START + ARC_SPAN * t
		var d := Vector2(cos(a), sin(a))
		draw_line(d * (ARC_RADIUS - 12.0), d * (ARC_RADIUS + 12.0), TngTokens.TEXT, 3.0)
	if bool(m.get("overload", false)):
		var amt := float(m.get("overload_amt", 0.0))
		var spin := phase * TAU * (0.5 + amt) if moving else 0.0
		for i in OVERLOAD_DASHES:
			var a0 := spin + TAU * float(i) / float(OVERLOAD_DASHES)
			draw_arc(Vector2.ZERO, OVERLOAD_RADIUS, a0, a0 + TAU / float(OVERLOAD_DASHES) * 0.55, 4, TngTokens.RED, 3.0 + 4.0 * amt)
	if countdown_visible():
		var frac := countdown_fraction()
		var left := 1.0 - frac
		if left > 0.0:
			draw_arc(Vector2.ZERO, COUNT_RADIUS, -PI * 0.5, -PI * 0.5 + TAU * left, 48, TngTokens.RED, 7.0)
		draw_arc(Vector2.ZERO, COUNT_RADIUS + 9.0, 0.0, TAU, 48, TngTokens.TEXT, 1.5)
	if str(m.get("cue", "none")) == "fault":
		# a dashed inner ring (amber): the containment fault, readable without text in the compact strip too
		for i in 14:
			var a0 := TAU * float(i) / 14.0
			draw_arc(Vector2.ZERO, FAULT_RADIUS, a0, a0 + TAU / 14.0 * 0.55, 4, TngTokens.AMBER, 5.0)
	if not compact:
		_draw_text(col, heat)
		_draw_loops()


## The words: in the clear area right of the chamber (between the two EPS trunks), where the frame pills do not cover them.
func _draw_text(col: Color, heat: float) -> void:
	var f := TngTokens.font()
	var text := caption()
	if text != "":
		draw_string(f, Vector2(TEXT_X, -52.0), text, HORIZONTAL_ALIGNMENT_LEFT, TEXT_W, TEXT_SIZE, col if heat > 0.0 else TngTokens.TEXT)
	if heat > 0.0:
		draw_string(f, Vector2(TEXT_X, -26.0), "TEMP %d" % roundi(float(m.get("temp", 0.0))), HORIZONTAL_ALIGNMENT_LEFT, TEXT_W, TEXT_SIZE, TngTokens.TEXT)
	if bool(m.get("field_low", false)):
		var c := Vector2(TEXT_X + 10.0, 58.0)
		draw_polyline(PackedVector2Array([c + Vector2(0, -14), c + Vector2(14, 11), c + Vector2(-14, 11), c + Vector2(0, -14)]), TngTokens.AMBER, 3.0)
		draw_line(c + Vector2(0, -5), c + Vector2(0, 3), TngTokens.AMBER, 3.0)
		draw_string(f, Vector2(TEXT_X + 32.0, 64.0), "FIELD LOW", HORIZONTAL_ALIGNMENT_LEFT, TEXT_W - 32.0, TEXT_SIZE, TngTokens.AMBER)


func _draw_loops() -> void:
	var loops: Dictionary = m.get("loops", {})
	var info: Dictionary = loops.get("coolant_core", {})
	if info.is_empty() or str(info.get("state", "")) == FlowModel.S_DEAD:
		return
	var level := clampf(float(info.get("level", 0.0)), 0.0, 1.0)
	draw_rect(Rect2(LEVEL_X, LEVEL_Y0, LEVEL_W, LEVEL_H), TngTokens.DIM, false, 2.0)
	var fill_h := LEVEL_H * level
	var fcol := TngTokens.GREEN if level > 0.5 else (TngTokens.AMBER if level > 0.25 else TngTokens.RED)
	draw_rect(Rect2(LEVEL_X, LEVEL_Y0 + LEVEL_H - fill_h, LEVEL_W, fill_h), fcol, true)
	if bool(info.get("leak", false)):          # a leak also hatches the bar, so it reads without colour
		var y := LEVEL_Y0 + LEVEL_H - fill_h
		while y < LEVEL_Y0 + LEVEL_H:
			draw_line(Vector2(LEVEL_X, y), Vector2(LEVEL_X + LEVEL_W, minf(y + LEVEL_W, LEVEL_Y0 + LEVEL_H)), TngTokens.BLACK, 2.0)
			y += 14.0
	for i in heat_ticks("coolant_core"):
		var ty := LEVEL_Y0 + 14.0 * float(i)
		draw_line(Vector2(TICK_X, ty), Vector2(TICK_X + 10.0, ty), stage_color(str(info.get("stage", "cool"))), 4.0)

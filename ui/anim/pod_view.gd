class_name PodView
extends AnimView
## Phase 9 A9: the antimatter pod containment strip of the Fuel panel. A grid of 30 pod cells (D-FUEL-001, 10 by 3): a held cell has a solid
## outline whose weight follows its containment field and a slow pulse inside; a weak cell (field below 75 percent) is hatched and flickers;
## a cell that lost containment is hollow and dashed with a cross; an ejected pod is an empty ring with an exit chevron. A feed line below
## shows the `antimatter_containment` power (chevrons moving along, dashed when off, dashed with a cross when the consumer is gone).
## Reads snapshots only and never sends a command. No particles. Layout constants: ledger rows D-ANIM-077 to D-ANIM-079.

const COLS := 10                     # D-ANIM-077: 30 cells drawn as 10 columns by 3 rows
const FLICKER_CYCLES := 5.0          # D-ANIM-078: flicker of a weak cell per clock loop
const PULSE_LOW := 0.12              # D-ANIM-079: slow pulse of a held cell, inner glow alpha range (one cycle per clock loop)
const PULSE_HIGH := 0.34


func compute(snap: Dictionary, prev: Dictionary) -> Dictionary:
	return PodModel.view(snap, prev, {"reduced": UiSettings.reduced_motion, "degraded": perf.degraded, "hidden": not is_visible_in_tree()})


func _calm() -> bool:
	return UiSettings.reduced_motion or perf.degraded


func paint(m: Dictionary, phase: float) -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	var mg := UiScale.dp(6.0)
	var lw := maxf(1.5, UiScale.dp(2.0))
	var dash := UiScale.dp(4.0)
	var fh := float(StripDraw.fs())
	var base := TngTokens.PALE_BLUE
	var warn := TngTokens.AMBER
	var alarm := TngTokens.RED
	var dim := TngTokens.DIM
	var txt := TngTokens.TEXT
	var moving: bool = bool(m.get("motion", true)) and not UiSettings.reduced_motion
	var state := str(m.get("state", "idle"))

	# ---- header
	var pods: Array = m.get("pods", [])
	var held := 0
	for p: Dictionary in pods:
		if str(p["state"]) == "contained" or str(p["state"]) == "weak":
			held += 1
	StripDraw.text(self, Vector2(mg, mg + fh), "PODS %d/%d%s" % [held, pods.size(), "" if bool(m.get("from_components", false)) else " FIELD ONLY"], txt)
	var field_txt := "FIELD %d%%" % roundi(float(m.get("containment", 0.0)) * 100.0)
	if bool(m.get("falling", false)):
		field_txt += " FALLING"
	if bool(m.get("ejected", false)):
		field_txt = "EJECTED"
	StripDraw.text(self, Vector2(size.x - mg, mg + fh), field_txt, alarm if state == "lost" or state == "failed" else (warn if state == "stressed" else txt), HORIZONTAL_ALIGNMENT_RIGHT)

	# ---- grid
	var feed_y := size.y - mg - fh - mg * 0.8
	var gx0 := mg
	var gy0 := mg + fh + mg * 0.5
	var gap := UiScale.dp(3.0)
	var rows := int(ceil(float(maxi(1, pods.size())) / float(COLS)))
	var cw := (size.x - 2.0 * mg - float(COLS - 1) * gap) / float(COLS)
	var ch := (feed_y - mg - gy0 - float(rows - 1) * gap) / float(rows)
	var fill := float(m.get("fill", 0.0))
	var pulse := 0.5 + 0.5 * sin(phase * TAU) if moving else 0.5
	var flick := 1.0
	for p: Dictionary in pods:
		var i := int(p["i"])
		var cell := Rect2(gx0 + float(i % COLS) * (cw + gap), gy0 + float(i / COLS) * (ch + gap), cw, ch)
		var field := float(p["field"])
		var weight := lw * (0.6 + 1.6 * field)
		match str(p["state"]):
			"contained":
				draw_rect(cell, base, false, weight)
				var inner := cell.grow(-weight - 1.0)
				draw_rect(Rect2(inner.position.x, inner.end.y - inner.size.y * fill, inner.size.x, inner.size.y * fill), Color(base, lerpf(PULSE_LOW, PULSE_HIGH, pulse)))
			"weak":
				if bool(m.get("flicker", false)) and not _calm():
					flick = 0.45 + 0.55 * (0.5 + 0.5 * sin(phase * TAU * FLICKER_CYCLES + float(i)))
				else:
					flick = 1.0
				draw_rect(cell, Color(warn, flick), false, weight)
				StripDraw.hatch(self, cell.grow(-weight), Color(warn, 0.7 * flick), UiScale.dp(5.0), lw * 0.7)
			"lost":
				StripDraw.dashed_rect(self, cell, alarm, lw, dash)
				StripDraw.cross(self, cell.get_center(), minf(cw, ch) * 0.22, alarm, lw)
			_:
				var c := cell.get_center() + Vector2(0, -ch * 0.12)
				draw_arc(c, minf(cw, ch) * 0.22, 0.0, TAU, 16, dim, lw)
				StripDraw.chevron(self, cell.get_center() + Vector2(0, ch * 0.36), PI / 2.0, minf(cw, ch) * 0.16, dim, lw)

	# ---- containment power feed
	var feed: Dictionary = m.get("feed", {})
	var y := feed_y + mg * 0.4
	var x0 := mg
	var x1 := size.x - mg
	if bool(feed.get("lost", false)):
		draw_dashed_line(Vector2(x0, y), Vector2(x1, y), alarm, lw, dash)
		StripDraw.cross(self, Vector2((x0 + x1) * 0.5, y), UiScale.dp(5.0), alarm, lw)
	elif bool(feed.get("on", false)):
		draw_line(Vector2(x0, y), Vector2(x1, y), base, lw)
		for k in 5:
			var t := (float(k) + (phase if moving else 0.5)) / 5.0
			StripDraw.chevron(self, Vector2(lerpf(x0, x1, t), y), 0.0, UiScale.dp(5.0), base, lw)
	else:
		draw_dashed_line(Vector2(x0, y), Vector2(x1, y), dim, lw, dash)
	var feed_txt := "CONTAINMENT FEED "
	if bool(feed.get("lost", false)):
		feed_txt += "LOST"
	elif bool(feed.get("on", false)):
		feed_txt += "%.1f %s" % [float(feed.get("mw", 0.0)), unit]
	else:
		feed_txt += "OFF"
	StripDraw.text(self, Vector2(mg, size.y - mg), feed_txt.strip_edges(), txt)
	StripDraw.text(self, Vector2(size.x - mg, size.y - mg), "AM %d M3" % roundi(float(m.get("antimatter_m3", 0.0))), txt, HORIZONTAL_ALIGNMENT_RIGHT)

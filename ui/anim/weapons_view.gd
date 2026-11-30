class_name WeaponsView
extends AnimView
## Phase 9 A8: the phaser and torpedo charge strip of the Weapons panel. Left: twelve array cells (two rows of six) lit by `arrays_on`
## inside a frame whose outline style is the standby level (dashed cold, thin partial, thick full) and a charge bar; a lost array is a
## dashed cell with a cross. Right: three launchers, each ten marks (filled as many as `loaded`), a hollow diamond for primed and a filled
## diamond with a cross for armed (icons, not colour), a draining arc for the reload, a dashed outline for a closed or lost launcher, and
## a flash with a short streak on the snapshot in which `loaded` fell. Reads snapshots only and never sends a command. No particles.
## Layout constants: ledger rows D-ANIM-070 to D-ANIM-074.

const SPLIT := 0.50                  # D-ANIM-072: share of the width taken by the phaser block
const FLICKER_CYCLES := 5.0          # D-ANIM-073: flicker of an armed icon or a lost cell per clock loop
const STREAK_LEN_DP := 26.0          # D-ANIM-074: length of the shot streak
const LAUNCHER_LABEL := {"fwd": "FWD", "aft": "AFT", "saucer": "SAU"}


func compute(snap: Dictionary, prev: Dictionary) -> Dictionary:
	return WeaponsModel.view(snap, prev, {"reduced": UiSettings.reduced_motion, "degraded": perf.degraded, "hidden": not is_visible_in_tree()})


func _calm() -> bool:
	return UiSettings.reduced_motion or perf.degraded


func paint(m: Dictionary, phase: float) -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	var mg := UiScale.dp(6.0)
	var lw := maxf(1.5, UiScale.dp(2.0))
	var dash := UiScale.dp(5.0)
	var fh := float(StripDraw.fs())
	var base := TngTokens.PEACH
	var dim := TngTokens.DIM
	var alarm := TngTokens.RED
	var warn := TngTokens.AMBER
	var txt := TngTokens.TEXT
	var alpha := 1.0
	if bool(m.get("flicker", false)) and not _calm():
		alpha = 0.55 + 0.45 * (0.5 + 0.5 * sin(phase * TAU * FLICKER_CYCLES))
	var state := str(m.get("state", "idle"))

	# ---- phasers
	var lx1 := size.x * SPLIT - mg
	var ph: Dictionary = m.get("phasers", {})
	StripDraw.text(self, Vector2(mg, mg + fh), "PHASERS %s" % str(ph.get("standby", "cold")).to_upper(), txt)
	var frame := Rect2(mg, mg + fh + mg * 0.6, lx1 - mg, size.y * 0.40)
	match str(ph.get("outline", "dashed")):
		"dashed":
			StripDraw.dashed_rect(self, frame, dim if state == "idle" else base, lw, dash)
		"thin":
			draw_rect(frame, base, false, lw)
		_:
			draw_rect(frame, base, false, lw * 2.5)
	var pad := lw * 3.0 + 2.0
	var gap := UiScale.dp(3.0)
	var cw := (frame.size.x - 2.0 * pad - 5.0 * gap) / 6.0
	var ch := (frame.size.y - 2.0 * pad - gap) / 2.0
	for a: Dictionary in m.get("arrays", []):
		var i := int(a["i"])
		var cell := Rect2(frame.position.x + pad + float(i % 6) * (cw + gap), frame.position.y + pad + float(i / 6) * (ch + gap), cw, ch)
		match str(a["state"]):
			"lit":
				draw_rect(cell, Color(base, alpha))
			"lost":
				StripDraw.dashed_rect(self, cell, alarm, lw, dash * 0.6)
				StripDraw.cross(self, cell.get_center(), minf(cw, ch) * 0.3, alarm, lw)
			_:
				draw_rect(cell, dim, false, lw)
	var bar := Rect2(mg, frame.end.y + mg, lx1 - mg, maxf(8.0, UiScale.dp(10.0)))
	draw_rect(bar, dim, false, lw)
	var charge := float(ph.get("charge", 0.0))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * charge, bar.size.y)), Color(base, 0.7))
	for q in 3:
		var qx := bar.position.x + bar.size.x * float(q + 1) / 4.0
		draw_line(Vector2(qx, bar.position.y), Vector2(qx, bar.end.y), TngTokens.BLACK, lw)
	StripDraw.text(self, Vector2(mg, size.y - mg), "CHARGE %d%%  ARRAYS %d/12" % [roundi(charge * 100.0), int(ph.get("arrays_on", 0))], txt)

	# ---- torpedoes
	var rx0 := size.x * SPLIT + mg
	var rx1 := size.x - mg
	StripDraw.text(self, Vector2(rx0, mg + fh), "TORPEDOES", txt)
	StripDraw.text(self, Vector2(rx1, mg + fh), "STOCK %d" % int(m.get("stock", 0)), txt, HORIZONTAL_ALIGNMENT_RIGHT)
	var rows_top := mg + fh + mg
	var rh := (size.y - rows_top - mg) / 3.0
	var label_w := StripDraw.text_w("SAU") + mg
	var icon_r := minf(rh * 0.28, UiScale.dp(9.0))
	var arc_r := icon_r
	var ticks_x0 := rx0 + label_w
	var ticks_x1 := rx1 - 2.0 * icon_r - 2.0 * arc_r - 2.0 * mg
	var tgap := UiScale.dp(2.0)
	var tw := (ticks_x1 - ticks_x0 - 9.0 * tgap) / 10.0
	var row := 0
	for l: Dictionary in m.get("launchers", []):
		var cy := rows_top + rh * (float(row) + 0.5)
		row += 1
		var status := str(l["status"])
		StripDraw.text(self, Vector2(rx0, cy + fh * 0.35), str(LAUNCHER_LABEL.get(l["id"], "")), alarm if status == "lost" else txt)
		var mark_h := minf(rh * 0.5, UiScale.dp(18.0))
		if status == "ok":
			for t in 10:
				var tr := Rect2(ticks_x0 + float(t) * (tw + tgap), cy - mark_h * 0.5, tw, mark_h)
				if t < int(l["loaded"]):
					draw_rect(tr, base)
				else:
					draw_rect(tr, dim, false, lw)
		else:
			var area := Rect2(ticks_x0, cy - mark_h * 0.5, ticks_x1 - ticks_x0, mark_h)
			StripDraw.dashed_rect(self, area, alarm if status == "lost" else dim, lw, dash)
			if status == "lost":
				StripDraw.cross(self, area.get_center(), mark_h * 0.35, alarm, lw)
		var ic := Vector2(ticks_x1 + mg + icon_r, cy)
		match str(l["icon"]):
			"primed":
				draw_polyline(StripDraw.diamond(ic, icon_r), warn, lw)
			"armed":
				var col := Color(alarm, alpha)
				draw_colored_polygon(StripDraw.diamond(ic, icon_r), col)
				StripDraw.cross(self, ic, icon_r * 0.45, TngTokens.BLACK, lw)
		var ac := Vector2(ic.x + icon_r + mg + arc_r, cy)
		var rf := float(l["reload_frac"])
		if rf > 0.0:
			draw_arc(ac, arc_r, 0.0, TAU, 20, dim, lw)
			draw_arc(ac, arc_r, -PI / 2.0, -PI / 2.0 + TAU * rf, 20, warn, lw * 1.5)
		if bool(l["shot"]):
			var ex := ticks_x1 + mg * 0.5
			StripDraw.star(self, Vector2(ex, cy), mark_h * 0.7, txt)
			for dy in [-3.0, 0.0, 3.0]:
				draw_line(Vector2(ex, cy + float(dy)), Vector2(ex - UiScale.dp(STREAK_LEN_DP), cy + float(dy)), txt, lw)

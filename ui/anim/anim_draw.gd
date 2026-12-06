class_name AnimDraw
extends RefCounted
## Small drawing helpers shared by the Phase 9 strips (ShieldView, FieldView, NacelleView). Static, no state. Text always uses the
## theme font Antonio and never goes under the 16 dp floor of the app (TngTokens.min_font), so a strip label is at least 12 px.


static func text(item: CanvasItem, pos: Vector2, s: String, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> float:
	var f := TngTokens.font()
	var fs := TngTokens.min_font()
	item.draw_string(f, pos + Vector2(0.0, f.get_ascent(fs)), s, align, width, fs, color)
	return f.get_height(fs)


static func fs() -> int:
	return TngTokens.min_font()


## Like `text`, but `pos.y` is the baseline; `pos.x` is the left end for LEFT, the right end for RIGHT and the middle for CENTER.
static func text_base(item: CanvasItem, pos: Vector2, s: String, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var x := pos.x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= text_w(s)
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= text_w(s) * 0.5
	item.draw_string(TngTokens.font(), Vector2(x, pos.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs(), color)


static func text_w(s: String) -> float:
	return TngTokens.font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, TngTokens.min_font()).x


## Colour of a module state ("normal", "stressed", "failed"/"lost"; anything else is dim).
static func tone(state: String) -> Color:
	match state:
		"normal":
			return TngTokens.PALE_BLUE
		"stressed":
			return TngTokens.AMBER
		"failed", "lost":
			return TngTokens.RED
	return TngTokens.DIM


static func text_h() -> float:
	return TngTokens.font().get_height(TngTokens.min_font())


## An arc drawn as separate dashes: `dash` and `gap` are angles in radians. `shift` slides the pattern along the arc (radians).
static func dashed_arc(item: CanvasItem, c: Vector2, r: float, a0: float, a1: float, color: Color, w: float, dash: float, gap: float, shift: float = 0.0) -> void:
	var a := a0 + fposmod(shift, dash + gap) - (dash + gap)
	while a < a1:
		var s := maxf(a, a0)
		var e := minf(a + dash, a1)
		if e > s:
			item.draw_arc(c, r, s, e, maxi(2, int((e - s) / 0.12)), color, w)
		a += dash + gap


## A polyline of `pts` drawn as dashes of `dash` px with `gap` px between them.
static func dashed_line(item: CanvasItem, pts: PackedVector2Array, color: Color, w: float, dash: float, gap: float) -> void:
	var carry := 0.0
	var on := true
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var len := a.distance_to(b)
		if len <= 0.0:
			continue
		var d := (b - a) / len
		var p := 0.0
		while p < len:
			var seg := (dash if on else gap) - carry
			var q := minf(p + seg, len)
			if on:
				item.draw_line(a + d * p, a + d * q, color, w)
			if p + seg <= len:
				on = not on
				carry = 0.0
			else:
				carry += q - p
			p = q


## An outline of a rounded rectangle as a closed point list (corner radius `r`).
static func round_rect(rect: Rect2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	r = minf(r, minf(rect.size.x, rect.size.y) * 0.5)
	var corners := [
		[rect.position + Vector2(rect.size.x - r, r), -PI * 0.5],
		[rect.position + Vector2(rect.size.x - r, rect.size.y - r), 0.0],
		[rect.position + Vector2(r, rect.size.y - r), PI * 0.5],
		[rect.position + Vector2(r, r), PI],
	]
	for cr: Array in corners:
		for i in range(5):
			var a: float = float(cr[1]) + PI * 0.5 * float(i) / 4.0
			pts.append((cr[0] as Vector2) + Vector2(cos(a), sin(a)) * r)
	pts.append(pts[0])
	return pts


## A right-pointing chevron centred on `c`, `h` high.
static func chevron(item: CanvasItem, c: Vector2, h: float, color: Color, w: float, dir: float = 1.0) -> void:
	var t := h * 0.5
	item.draw_polyline(PackedVector2Array([c + Vector2(-t * 0.6 * dir, -t), c + Vector2(t * 0.6 * dir, 0.0), c + Vector2(-t * 0.6 * dir, t)]), color, w)

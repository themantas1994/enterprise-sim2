class_name StripDraw
extends RefCounted
## Drawing helpers of the Phase 9 strip views (deflector, weapons, pods): dashed outlines, hatching, chevrons, text in the theme font.
## Everything draws onto the CanvasItem passed in (call from `_draw`). Shape carries state (dashed, hollow, hatched, chevron), never colour
## alone. Text is never smaller than TngTokens.min_font() (16 dp, Antonio).


static func fs() -> int:
	return TngTokens.min_font()


## `pos` is the baseline anchor: the left end for LEFT, the right end for RIGHT and the middle for CENTER.
static func text(item: CanvasItem, pos: Vector2, s: String, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var x := pos.x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= text_w(s)
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= text_w(s) * 0.5
	item.draw_string(TngTokens.font(), Vector2(x, pos.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs(), color)


static func text_w(s: String) -> float:
	return TngTokens.font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs()).x


static func dashed_rect(item: CanvasItem, r: Rect2, color: Color, width: float, dash: float) -> void:
	var a := r.position
	var b := Vector2(r.end.x, r.position.y)
	var c := r.end
	var d := Vector2(r.position.x, r.end.y)
	item.draw_dashed_line(a, b, color, width, dash)
	item.draw_dashed_line(b, c, color, width, dash)
	item.draw_dashed_line(c, d, color, width, dash)
	item.draw_dashed_line(d, a, color, width, dash)


## An arc drawn as separated pieces (`pieces` dashes along the sweep, every other one drawn).
static func dashed_arc(item: CanvasItem, c: Vector2, radius: float, a0: float, a1: float, color: Color, width: float, pieces: int = 12) -> void:
	var step := (a1 - a0) / float(pieces * 2)
	for i in pieces:
		item.draw_arc(c, radius, a0 + step * float(i * 2), a0 + step * float(i * 2 + 1), 4, color, width)


## Diagonal hatching clipped to `r`.
static func hatch(item: CanvasItem, r: Rect2, color: Color, gap: float, width: float) -> void:
	var k := r.position.x + r.position.y + gap
	var k_end := r.end.x + r.end.y
	while k < k_end:
		var x0 := maxf(r.position.x, k - r.end.y)
		var x1 := minf(r.end.x, k - r.position.y)
		if x0 < x1:
			item.draw_line(Vector2(x0, k - x0), Vector2(x1, k - x1), color, width)
		k += gap


## A chevron (open arrowhead) with its tip at `tip`, pointing along `angle` (radians), `size` long.
static func chevron(item: CanvasItem, tip: Vector2, angle: float, size: float, color: Color, width: float) -> void:
	var back := Vector2.from_angle(angle + PI)
	var p0 := tip + back.rotated(0.6) * size
	var p1 := tip + back.rotated(-0.6) * size
	item.draw_polyline(PackedVector2Array([p0, tip, p1]), color, width)


static func cross(item: CanvasItem, c: Vector2, r: float, color: Color, width: float) -> void:
	item.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), color, width)
	item.draw_line(c + Vector2(-r, r), c + Vector2(r, -r), color, width)


static func diamond(c: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)])


## A four-point star (a flash).
static func star(item: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var rr := r if i % 2 == 0 else r * 0.35
		pts.append(c + Vector2.from_angle(float(i) * PI / 4.0 - PI / 2.0) * rr)
	item.draw_colored_polygon(pts, color)

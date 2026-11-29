class_name FlowIcons
extends RefCounted
## The small marks drawn on a flow line (Phase 8): a red cross for an offline line, a valve square with a cross for an isolated
## loop, a falling drop for a leak. Shape says it, colour only supports it. One icon node holds all three; `show_kind` shows one.


static func make(at: Vector2) -> Node2D:
	var root := Node2D.new()
	root.position = at
	root.visible = false
	var x := Node2D.new()
	x.name = "x"
	for pair in [[Vector2(-8, -8), Vector2(8, 8)], [Vector2(-8, 8), Vector2(8, -8)]]:
		x.add_child(_stroke(PackedVector2Array(pair), TngTokens.RED, 3.0))
	root.add_child(x)
	var valve := Node2D.new()
	valve.name = "valve"
	valve.add_child(_stroke(PackedVector2Array([Vector2(-9, -9), Vector2(9, -9), Vector2(9, 9), Vector2(-9, 9), Vector2(-9, -9)]), TngTokens.LAVENDER, 2.5))
	for pair in [[Vector2(-6, -6), Vector2(6, 6)], [Vector2(-6, 6), Vector2(6, -6)]]:
		valve.add_child(_stroke(PackedVector2Array(pair), TngTokens.LAVENDER, 2.5))
	root.add_child(valve)
	var drip := Node2D.new()
	drip.name = "drip"
	var poly := Polygon2D.new()
	poly.color = TngTokens.SALMON
	poly.polygon = PackedVector2Array([Vector2(0, -9), Vector2(5, 0), Vector2(5, 3), Vector2(3, 7), Vector2(0, 8), Vector2(-3, 7), Vector2(-5, 3), Vector2(-5, 0)])
	drip.add_child(poly)
	root.add_child(drip)
	return root


## `kind` is "x", "valve", "drip" or "" (nothing); the icon node is hidden for "".
static func show_kind(icon: Node2D, kind: String) -> void:
	for c: Node in icon.get_children():
		(c as Node2D).visible = c.name == kind
	icon.visible = kind != ""


static func _stroke(pts: PackedVector2Array, color: Color, width: float) -> Line2D:
	var l := Line2D.new()
	l.points = pts
	l.default_color = color
	l.width = width
	return l

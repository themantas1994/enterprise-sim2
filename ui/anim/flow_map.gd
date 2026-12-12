class_name FlowMap
extends Control
## The ship-wide flow map (Phase 8, design G2, G3; ADR 0005): EPS conduits, the two coolant loops and the nacelle plasma feed, drawn
## as FlowLines over the LCARS node layout in ui/anim/flow_layout_1701d.json. Topology (which conduit joins which nodes) comes from the
## ship file through FlowModel.topology; coordinates come only from the layout file; both are read-only inputs. States come from
## snapshots (`apply(snap)`, or `host.snapshot_ready` when `host` is set). The map has no write path: tapping or clicking a line or
## node only selects it and fills the read-only details card (`card`), which the panel places beside or below the map.
##
## View: the design space is fitted to the width of the control (desktop and phone alike); the mouse wheel scrolls vertically,
## dragging pans, ctrl+wheel or a pinch zooms (1x to ZOOM_MAX). Labels are drawn at a fixed design size inside their pills, so
## they never clip at any text scale; zoom is how the map is enlarged. Hubs and nodes show the power passing through them in the
## ship's power unit (they have no rating, so no percentage; Paulo, Q7b C); consumer pills show the load of their feeding conduit.
## Tuning constants: ledger rows D-ANIM-014 to D-ANIM-016 and D-ANIM-021.

signal component_selected(id: String)

const LAYOUT_PATH := "res://ui/anim/flow_layout_1701d.json"
const CORNER_RADIUS := 18.0               # design units, rounded elbows of every route
const HIT_PX := 9.0                       # design units around a line that count as a hit (at least)
const HIT_SCREEN_PX := 14.0               # ... and at least this many screen pixels, so a thin line is still tappable when the map is small
const TAP_SLOP := 8.0                     # screen px a press may move and still be a tap
const ZOOM_MAX := 5.0
const WHEEL_STEP := 70.0
const ZOOM_STEP := 1.15
const FONT_NODE := 15                     # design-space font sizes
const FONT_BAR := 13
const TONES := {"peach": TngTokens.PEACH, "salmon": TngTokens.SALMON, "tan": TngTokens.TAN, "blue": TngTokens.PALE_BLUE, "lavender": TngTokens.LAVENDER}
const LAYER_NAMES := ["eps", "coolant", "plasma"]
const PLASMA_IDS := {"port": "plasma_port", "stbd": "plasma_stbd"}

signal view_changed

var host: Node:
	set(value):
		_disconnect_host()
		host = value
		if host != null and host.has_signal("snapshot_ready"):
			host.snapshot_ready.connect(_on_snapshot)
var clock := AnimClock.new()
var unit := ""
var layers := {"eps": true, "coolant": true, "plasma": true}
var selected := ""
var zoom := 1.0
## The read-only details card; the panel adds it to its layout.
var card: VBoxContainer

var _ship: Dictionary = {}
var _layout: Dictionary = {}
var _design := Vector2(1120, 960)
var _topo: Array[Dictionary] = []
var _feeder := {}                  # consumer id -> feeding conduit id
var _conduit := {}                 # conduit id -> {id, from, to}
var _content: Control
var _hilite: Line2D
var _related := {}                # line id -> Line2D halo of the Phase 10 selection (upstream, downstream, idle route)
var _rel_role := {}               # line id -> "up", "down" or "standby" while selected
var _lines := {}                   # id -> FlowLine (conduit ids, coolant loop ids, plasma_port, plasma_stbd)
var _layer_of := {}                # line id -> layer
var _pts := {}                     # line id -> PackedVector2Array (the rounded route)
var _icons := {}                   # line id -> Node2D
var _nodes := {}                   # node id -> {panel, style, label, value, rect, kind, tone}
var _models := {}                  # line id -> last model
var _snap: Dictionary = {}
var _dirs := {}                    # conduit id -> inferred flow direction (FlowModel.directions)
var _prev: Dictionary = {}
var _pan := Vector2.ZERO
var _down := false
var _moved := false
var _press := Vector2.ZERO
var _card_labels := {}


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	card = VBoxContainer.new()
	for key in ["caption", "name", "load", "state", "heat", "flow", "hint"]:
		var l := Label.new()
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if key == "caption":
			l.text = "SELECTED"
			l.add_theme_color_override("font_color", TngTokens.DIM)
		elif key == "name":
			l.add_theme_color_override("font_color", TngTokens.PEACH)
		elif key == "hint":
			l.add_theme_color_override("font_color", TngTokens.AMBER)
		card.add_child(l)
		_card_labels[key] = l
	resized.connect(_apply_view)
	_refresh_card()


## Reduced motion switched on or off while the view is open: redraw at once in the other look.
func _on_setting(key: String) -> void:
	if key == "reduced_motion":
		apply(_snap)


func _disconnect_host() -> void:
	if host != null and is_instance_valid(host) and host.has_signal("snapshot_ready") and host.snapshot_ready.is_connected(_on_snapshot):
		host.snapshot_ready.disconnect(_on_snapshot)


func _enter_tree() -> void:
	if not UiSettings.bus.changed.is_connected(_on_setting):
		UiSettings.bus.changed.connect(_on_setting)


func _exit_tree() -> void:
	_disconnect_host()
	if UiSettings.bus.changed.is_connected(_on_setting):
		UiSettings.bus.changed.disconnect(_on_setting)


func _on_snapshot(snap: Dictionary, _prev_snap: Dictionary) -> void:
	apply(snap)


# ---------------------------------------------------------------- layout file and coverage check

static func load_layout(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## Ids that the ship file and the layout disagree about, in both directions, one entry each: a conduit with no route, a route for
## a conduit the ship does not have, a conduit endpoint with no node, a coolant loop (store `coolant_*`) with no route or a route for
## a loop that is not there, a missing plasma side ("plasma_port", "plasma_stbd").
static func layout_gaps(ship: Dictionary, layout: Dictionary) -> Array[String]:
	var gaps: Array[String] = []
	var routes: Dictionary = layout.get("routes", {}) if typeof(layout.get("routes", {})) == TYPE_DICTIONARY else {}
	var nodes: Dictionary = layout.get("nodes", {}) if typeof(layout.get("nodes", {})) == TYPE_DICTIONARY else {}
	var coolant: Dictionary = layout.get("coolant", {}) if typeof(layout.get("coolant", {})) == TYPE_DICTIONARY else {}
	var plasma: Dictionary = layout.get("plasma", {}) if typeof(layout.get("plasma", {})) == TYPE_DICTIONARY else {}
	var known := {}
	for t in FlowModel.topology(ship):
		known[t["id"]] = true
		if not routes.has(t["id"]):
			_add_gap(gaps, t["id"])
		for e: String in [t["from"], t["to"]]:
			if e == "" or not nodes.has(e):
				_add_gap(gaps, e if e != "" else "(conduit %s has no endpoint)" % t["id"])
	for r: String in routes:
		if not known.has(r):
			_add_gap(gaps, r)
	var ends := {}
	for t in FlowModel.topology(ship):
		ends[t["from"]] = true
		ends[t["to"]] = true
	for nid: String in nodes:
		if not ends.has(nid):
			_add_gap(gaps, nid)         # a node no conduit reaches (renamed or removed in the ship file)
	var loops := {}
	var stores: Variant = ship.get("stores", [])
	if typeof(stores) == TYPE_ARRAY:
		for s: Variant in stores:
			if typeof(s) == TYPE_DICTIONARY and str(s.get("id", "")).begins_with("coolant_"):
				loops[str(s["id"])] = true
	for id: String in loops:
		if not coolant.has(id):
			_add_gap(gaps, id)
	for c: String in coolant:
		if not loops.has(c):
			_add_gap(gaps, c)
	for side: String in PLASMA_IDS:
		if not plasma.has(side):
			_add_gap(gaps, PLASMA_IDS[side])
	return gaps


static func _add_gap(gaps: Array[String], id: String) -> void:
	if not gaps.has(id):
		gaps.append(id)


# ---------------------------------------------------------------- build

func _clear() -> void:
	if _content != null:
		remove_child(_content)
		_content.free()
		_content = null
	_lines.clear()
	_related.clear()
	_rel_role.clear()
	_layer_of.clear()
	_pts.clear()
	_icons.clear()
	_nodes.clear()
	_models.clear()
	_conduit.clear()
	_feeder.clear()


func build(ship: Dictionary, layout: Dictionary) -> void:
	_clear()
	_ship = ship
	_layout = layout
	unit = str(ship.get("power_unit", ""))
	var sz: Variant = layout.get("size", [1120, 960])
	if typeof(sz) == TYPE_ARRAY and (sz as Array).size() == 2:
		_design = Vector2(float(sz[0]), float(sz[1]))
	_topo = FlowModel.topology(ship)
	for t in _topo:
		_conduit[t["id"]] = t
		if str(t["id"]).begins_with("ld_"):
			_feeder[t["to"]] = t["id"]
	_content = Control.new()
	_content.size = _design
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_hilite = Line2D.new()
	_hilite.default_color = Color(1, 1, 1, 0.3)
	_hilite.joint_mode = Line2D.LINE_JOINT_ROUND
	_hilite.visible = false
	_content.add_child(_hilite)
	var routes: Dictionary = layout.get("routes", {})
	for t in _topo:
		var id: String = t["id"]
		if routes.has(id):
			_add_line(id, FlowLine.KIND_EPS, "eps", routes[id], _width_of(id))
	var coolant: Dictionary = layout.get("coolant", {})
	for id: String in coolant:
		_add_line(id, FlowLine.KIND_COOLANT, "coolant", coolant[id], 4.0)
	var plasma: Dictionary = layout.get("plasma", {})
	for side: String in plasma:
		if PLASMA_IDS.has(side):
			_add_line(PLASMA_IDS[side], FlowLine.KIND_PLASMA, "plasma", plasma[side], 6.0)
	var node_defs: Dictionary = layout.get("nodes", {})
	for id: String in node_defs:
		_add_node(id, node_defs[id])
	_apply_view()
	apply(_snap)


func _width_of(id: String) -> float:
	if id.begins_with("eps_trunk"):
		return 10.0
	if id.begins_with("eps_sub") or id == "eps_cross_link":
		return 8.0
	if id.begins_with("feed_"):
		return 6.0
	return 4.0


func _add_line(id: String, kind: String, layer: String, route: Variant, width: float) -> void:
	var pts := PackedVector2Array()
	for p: Variant in route:
		pts.append(Vector2(float(p[0]), float(p[1])))
	pts = FlowLine.rounded(pts, CORNER_RADIUS, 6)
	var f := FlowLine.new()
	f.configure(pts, kind, width)
	_content.add_child(f)
	_lines[id] = f
	_layer_of[id] = layer
	_pts[id] = pts
	var icon := FlowIcons.make(_midpoint(pts))
	_content.add_child(icon)
	_icons[id] = icon


static func _midpoint(pts: PackedVector2Array) -> Vector2:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	var half := total * 0.5
	for i in range(1, pts.size()):
		var d := pts[i].distance_to(pts[i - 1])
		if d >= half and d > 0.0:
			return pts[i - 1].lerp(pts[i], half / d)
		half -= d
	return pts[0] if pts.size() > 0 else Vector2.ZERO


func _add_node(id: String, d: Dictionary) -> void:
	var rect := Rect2(float(d["x"]), float(d["y"]), float(d["w"]), float(d["h"]))
	var kind := "junction" if id.begins_with("eps_") else ("producer" if _is_producer(id) else "consumer")
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(int(minf(rect.size.y * 0.5, 14.0)))
	panel.add_theme_stylebox_override("panel", style)
	_content.add_child(panel)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = str(d.get("label", id))
	panel.add_child(label)
	var value: Label = null
	if kind == "consumer":
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.offset_left = 10
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", FONT_NODE)
		value = Label.new()
		value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(value)
		value.set_anchors_preset(Control.PRESET_FULL_RECT)
		value.offset_right = -10
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value.add_theme_font_size_override("font_size", FONT_NODE)
	else:
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP if rect.size.y > 60.0 and kind == "junction" else VERTICAL_ALIGNMENT_CENTER
		if label.vertical_alignment == VERTICAL_ALIGNMENT_TOP:
			label.offset_top = 6
		label.add_theme_font_size_override("font_size", FONT_BAR if kind == "junction" else (FONT_NODE if rect.size.y > 60.0 else 13))
	_nodes[id] = {"panel": panel, "style": style, "label": label, "value": value, "rect": rect, "kind": kind, "tone": str(d.get("tone", "peach")), "name": str(d.get("label", id))}


func _is_producer(id: String) -> bool:
	for p: Variant in _ship.get("producers", []):
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == id:
			return true
	return false


# ---------------------------------------------------------------- state

func line_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in _lines:
		out.append(id)
	return out


func line_state(id: String) -> String:
	var m: Variant = _models.get(id, null)
	return str(m["state"]) if typeof(m) == TYPE_DICTIONARY else FlowModel.S_DEAD


func line_dir(id: String) -> int:
	var m: Variant = _models.get(id, null)
	return int(m["dir"]) if typeof(m) == TYPE_DICTIONARY and (m as Dictionary).has("dir") else 0


func line_visible(id: String) -> bool:
	return _lines.has(id) and bool(layers.get(_layer_of[id], true))


func lines_still() -> bool:
	for f: FlowLine in _lines.values():
		if not f.is_still():
			return false
	return not _lines.is_empty()


func node_text(id: String) -> String:
	if not _nodes.has(id):
		return ""
	var n: Dictionary = _nodes[id]
	var t := (n["label"] as Label).text
	if n["value"] != null:
		t += " " + (n["value"] as Label).text
	return t


func set_layer(layer: String, on: bool) -> void:
	if not layers.has(layer):
		return
	layers[layer] = on
	_update_visibility()
	view_changed.emit()


func apply(snap: Dictionary) -> void:
	_prev = _snap
	_snap = snap
	if _content == null:
		return
	_dirs = FlowModel.directions(snap, _topo)
	for t in _topo:
		var id: String = t["id"]
		if _lines.has(id):
			_models[id] = FlowModel.conduit(snap, id, _dirs)
	for id: String in _lines:
		if _layer_of[id] == "coolant":
			_models[id] = FlowModel.coolant(snap, id)
	var pl := FlowModel.plasma(snap)
	for side: String in PLASMA_IDS:
		var rate := float(pl[side])
		# a nacelle that is not at warp has no plasma flow, but nothing is broken: idle, not dead (dead only without a nacelles section)
		_models[PLASMA_IDS[side]] = {"dir": 1, "rate": rate, "state": FlowModel.S_OK if bool(pl["present"]) else FlowModel.S_DEAD}
	for id: String in _lines:
		var line: FlowLine = _lines[id]
		line.apply(_models[id], clock)
		if _layer_of[id] == "eps":
			var hm := EpsHeatModel.view(snap, id)       # Phase 9 A4: heat tint and overload sparks of an EPS conduit
			line.set_heat(float(hm["heat"]))
			line.set_sparks(int(hm["sparks"]))
	_update_visibility()
	_update_icons()
	_update_nodes()
	_update_related()
	_refresh_card()


func _update_visibility() -> void:
	for id: String in _lines:
		var on := line_visible(id)
		(_lines[id] as FlowLine).visible = on
		(_icons[id] as Node2D).visible = on and _icon_kind(id) != ""
	if _hilite != null:
		_hilite.visible = selected != "" and _lines.has(selected) and line_visible(selected)


func _icon_kind(id: String) -> String:
	var st := line_state(id)
	match str(_layer_of.get(id, "")):
		"eps":
			return "x" if st == FlowModel.S_DEAD else ""
		"coolant":
			if st == FlowModel.S_LEAK:
				return "drip"
			if st == FlowModel.S_ISOLATED:
				return "valve"
	return ""


func _update_icons() -> void:
	for id: String in _icons:
		var kind := _icon_kind(id)
		FlowIcons.show_kind(_icons[id], kind)
		(_icons[id] as Node2D).visible = kind != "" and line_visible(id)


func _unit() -> String:
	if unit != "":
		return unit
	if host != null and host.has_method("power_unit"):
		return str(host.power_unit())
	return ""


func _comp(id: String) -> Dictionary:
	var comps: Variant = _snap.get("components", {})
	if typeof(comps) != TYPE_DICTIONARY:
		return {}
	var c: Variant = (comps as Dictionary).get(id, {})
	return c if typeof(c) == TYPE_DICTIONARY else {}


func _update_nodes() -> void:
	for id: String in _nodes:
		var n: Dictionary = _nodes[id]
		var style: StyleBoxFlat = n["style"]
		var tone: Color = TONES.get(n["tone"], TngTokens.PEACH)
		var text_color := TngTokens.BLACK
		var hollow := false
		match str(n["kind"]):
			"consumer":
				var m := FlowModel.conduit(_snap, str(_feeder.get(id, "")), _dirs)
				var v: Label = n["value"]
				if m["state"] == FlowModel.S_DEAD:
					v.text = "OFFLINE"
					hollow = true
				else:
					v.text = "%d%%" % roundi(float(m["rate"]) * 100.0)
					if m["state"] == FlowModel.S_OVERLOAD:
						tone = TngTokens.RED
						text_color = TngTokens.TEXT
				(v as Label).add_theme_color_override("font_color", TngTokens.TEXT if hollow else text_color)
			"junction":
				(n["label"] as Label).text = "%s\n%d %s" % [n["name"], roundi(FlowModel.node_flow(_snap, _topo, id, _dirs)), _unit()]
			_:
				if id == "warp_core":
					(n["label"] as Label).text = "%s\n%d %s" % [n["name"], roundi(absf(float(_comp(id).get("power", 0.0)))), _unit()]
		var label: Label = n["label"]
		label.add_theme_color_override("font_color", TngTokens.TEXT if hollow else text_color)
		if hollow:
			style.bg_color = Color(0, 0, 0, 0)
			style.border_color = tone
			style.set_border_width_all(2)
		else:
			style.bg_color = tone
			style.set_border_width_all(0)
		if id == selected:
			style.border_color = Color.WHITE
			style.set_border_width_all(3)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _content == null:
		return
	clock.advance(delta)
	var p := clock.phase
	for f: FlowLine in _lines.values():
		f.set_phase(p)
	for id: String in _icons:
		var drip := (_icons[id] as Node2D).get_node_or_null("drip") as Node2D
		if drip != null and drip.visible:
			drip.position.y = (fmod(p * 2.0, 1.0) * 10.0 - 4.0) if clock.is_moving() else 0.0


# ---------------------------------------------------------------- selection and the details card

func select_id(id: String) -> void:
	if id == selected or (id != "" and not _lines.has(id) and not _nodes.has(id)):
		return
	selected = id
	_update_selection_look()
	_refresh_card()
	if host != null and is_instance_valid(host) and host.has_method("select"):
		host.select(id)
	if id != "":
		component_selected.emit(id)


func clear_selection() -> void:
	select_id("")


func _update_selection_look() -> void:
	if _hilite != null:
		if selected != "" and _lines.has(selected):
			var f: FlowLine = _lines[selected]
			_hilite.points = _pts[selected]
			_hilite.width = f.width + 8.0
			_hilite.visible = line_visible(selected)
		else:
			_hilite.visible = false
	_update_related()
	_update_nodes()


const REL_COLORS := {"up": Color(0.56, 0.71, 0.91, 0.55), "down": Color(0.95, 0.65, 0.48, 0.55), "standby": Color(0.72, 0.6, 0.84, 0.5)}


## Phase 10: halos around the lines that feed the selection (blue, thick), the loads behind it (peach, thick) and the idle routes
## that could take over (lavender, thin), from FlowModel.relations. A route that carries nothing is thin, so it never looks like flow.
func _update_related() -> void:
	_rel_role.clear()
	if selected != "" and _content != null and not _snap.is_empty():
		var rel := FlowModel.relations(_snap, _topo, selected, _dirs)
		for role: String in ["up", "down", "standby"]:
			for id: String in rel[role]:
				if _lines.has(id) and id != selected and not _rel_role.has(id):
					_rel_role[id] = role
	for id: String in _lines:
		var on := _rel_role.has(id) and line_visible(id)
		if on and not _related.has(id):
			var h := Line2D.new()
			h.points = _pts[id]
			h.joint_mode = Line2D.LINE_JOINT_ROUND
			h.visible = false
			_content.add_child(h)
			_content.move_child(h, 1)
			_related[id] = h
		if _related.has(id):
			var h2: Line2D = _related[id]
			h2.visible = on
			if on:
				var role: String = _rel_role[id]
				h2.default_color = REL_COLORS[role]
				h2.width = (_lines[id] as FlowLine).width + (3.0 if role == "standby" else 7.0)


## "up", "down" or "standby" for a line of the current selection, "" for any other (tests and the card).
func related_role(id: String) -> String:
	return str(_rel_role.get(id, ""))


## What a tap or click at `p` (design units) selects: a node under the point, else the nearest visible line within HIT_PX, else "".
func pick(p: Vector2) -> String:
	for id: String in _nodes:
		if (_nodes[id]["rect"] as Rect2).has_point(p):
			return id
	var best := ""
	var best_d := maxf(HIT_PX, HIT_SCREEN_PX / maxf(view_scale(), 0.0001))
	for id: String in _lines:
		if not line_visible(id):
			continue
		var pts: PackedVector2Array = _pts[id]
		for i in range(1, pts.size()):
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i]))
			if d < best_d:
				best_d = d
				best = id
	return best


func _pretty(id: String) -> String:
	if id.begins_with("ld_"):
		return (id.trim_prefix("ld_").replace("_", " ") + " feed").to_upper()
	return id.replace("_", " ").to_upper()


func _node_name(id: String) -> String:
	return str(_nodes[id]["name"]).replace("\n", " ") if _nodes.has(id) else _pretty(id)


func card_text() -> String:
	var parts: Array[String] = []
	for key in ["name", "load", "state", "heat", "flow", "hint"]:
		var t := (_card_labels[key] as Label).text
		if t != "":
			parts.append(t)
	return "\n".join(parts)


func _refresh_card() -> void:
	var l := _card_labels
	for key in l:
		if key != "caption":
			(l[key] as Label).text = ""
	_card_show_filled()
	if selected == "":
		(l["hint"] as Label).text = "TAP A LINE OR NODE"
		_card_show_filled()
		return
	(l["name"] as Label).text = _pretty(selected)
	var state := FlowModel.S_DEAD
	var load_text := ""
	var flow_text := ""
	var comp_id := selected
	var kind := str(_layer_of.get(selected, ""))
	if kind == "eps":
		var m := FlowModel.conduit(_snap, selected, _dirs)
		state = m["state"]
		load_text = "OFFLINE" if state == FlowModel.S_DEAD else "%d%% OF RATED" % roundi(float(m["rate"]) * 100.0)
		var t: Dictionary = _conduit.get(selected, {})
		flow_text = "%s TO %s" % [_node_name(str(t.get("from", ""))), _node_name(str(t.get("to", "")))]
	elif kind == "coolant":
		var m := FlowModel.coolant(_snap, selected)
		state = m["state"]
		load_text = "LEVEL %d%%" % roundi(float(m["level"]) * 100.0)
		flow_text = "COOLANT LOOP"
	elif kind == "plasma":
		var m: Dictionary = _models.get(selected, {})
		state = str(m.get("state", FlowModel.S_DEAD))
		load_text = "FLOW %d%%" % roundi(float(m.get("rate", 0.0)) * 100.0)
		flow_text = "CORE TO NACELLE"
	elif _nodes.has(selected):
		var n: Dictionary = _nodes[selected]
		match str(n["kind"]):
			"consumer":
				var fid := str(_feeder.get(selected, ""))
				var m := FlowModel.conduit(_snap, fid, _dirs)
				state = m["state"]
				load_text = "OFFLINE" if state == FlowModel.S_DEAD else "%d%% OF RATED" % roundi(float(m["rate"]) * 100.0)
				flow_text = "FROM %s" % _node_name(str(_conduit.get(fid, {}).get("from", "")))
			"junction":
				state = FlowModel.S_OK
				load_text = "%d %s THROUGH" % [roundi(FlowModel.node_flow(_snap, _topo, selected, _dirs)), _unit()]
				flow_text = "JUNCTION"
			_:
				state = FlowModel.S_OK
				load_text = "%d %s OUTPUT" % [roundi(absf(float(_comp(selected).get("power", 0.0)))), _unit()]
				flow_text = "SOURCE"
	(l["load"] as Label).text = load_text
	(l["state"] as Label).text = state.to_upper()
	var temp: Variant = _comp(comp_id).get("temp", null)
	if temp != null:
		var before: Variant = _prev_comp(comp_id).get("temp", null)
		var trend := "STEADY"
		if before != null:
			if float(temp) - float(before) > 0.5:
				trend = "RISING"
			elif float(before) - float(temp) > 0.5:
				trend = "FALLING"
		(l["heat"] as Label).text = "HEAT %d %s" % [roundi(float(temp)), trend]
	(l["flow"] as Label).text = flow_text
	(l["hint"] as Label).text = _hint(state)
	_card_show_filled()


## Rows without text take no room (no gap between the caption and the hint when nothing is selected).
func _card_show_filled() -> void:
	for key: String in _card_labels:
		var lab: Label = _card_labels[key]
		lab.visible = key == "caption" or lab.text != ""


func _prev_comp(id: String) -> Dictionary:
	var comps: Variant = _prev.get("components", {})
	if typeof(comps) != TYPE_DICTIONARY:
		return {}
	var c: Variant = (comps as Dictionary).get(id, {})
	return c if typeof(c) == TYPE_DICTIONARY else {}


static func _hint(state: String) -> String:
	match state:
		FlowModel.S_OVERLOAD:
			return "SHED LOAD OR REROUTE"
		FlowModel.S_DEAD:
			return "REPAIR OR REROUTE"
		FlowModel.S_LEAK:
			return "ASSIGN A REPAIR TEAM"
		FlowModel.S_ISOLATED:
			return "OPEN THE VALVE TO RESTORE FLOW"
	return "NO ACTION NEEDED"


# ---------------------------------------------------------------- view: fit to width, scroll, pan, zoom

func fit_scale() -> float:
	return size.x / _design.x if size.x > 1.0 else 1.0


func view_scale() -> float:
	return fit_scale() * zoom


func to_design(p: Vector2) -> Vector2:
	return (p - _pan) / maxf(view_scale(), 0.0001)


func set_zoom(z: float, anchor: Vector2 = Vector2(-1, -1)) -> void:
	var z2 := clampf(z, 1.0, ZOOM_MAX)
	if anchor.x >= 0.0:
		var d := to_design(anchor)
		zoom = z2
		_pan = anchor - d * view_scale()
	else:
		zoom = z2
	_apply_view()


func set_pan(p: Vector2) -> void:
	_pan = p
	_apply_view()


func _apply_view() -> void:
	if _content == null:
		return
	var s := view_scale()
	_content.scale = Vector2(s, s)
	var w := _design.x * s
	var h := _design.y * s
	_pan.x = (size.x - w) * 0.5 if w <= size.x else clampf(_pan.x, size.x - w, 0.0)
	_pan.y = 0.0 if h <= size.y else clampf(_pan.y, size.y - h, 0.0)
	_content.position = _pan
	view_changed.emit()


func view_state() -> Dictionary:
	return {"layers": layers.duplicate(), "selected": selected, "zoom": zoom, "pan": [_pan.x, _pan.y]}


func set_view_state(d: Dictionary) -> void:
	var ls: Variant = d.get("layers", {})
	if typeof(ls) == TYPE_DICTIONARY:
		for k: String in LAYER_NAMES:
			if (ls as Dictionary).has(k):
				layers[k] = bool(ls[k])
	_update_visibility()
	var z: Variant = d.get("zoom", 1.0)
	zoom = clampf(float(z), 1.0, ZOOM_MAX) if typeof(z) == TYPE_FLOAT or typeof(z) == TYPE_INT else 1.0
	var pan: Variant = d.get("pan", [0.0, 0.0])
	if typeof(pan) == TYPE_ARRAY and (pan as Array).size() == 2:
		_pan = Vector2(float(pan[0]), float(pan[1]))
	_apply_view()
	var sel: Variant = d.get("selected", "")
	if typeof(sel) == TYPE_STRING:
		select_id(str(sel))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.pressed and (b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var up := b.button_index == MOUSE_BUTTON_WHEEL_UP
			if b.ctrl_pressed:
				set_zoom(zoom * (ZOOM_STEP if up else 1.0 / ZOOM_STEP), b.position)
			else:
				set_pan(_pan + Vector2(0, WHEEL_STEP if up else -WHEEL_STEP))
			accept_event()
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_down = true
				_moved = false
				_press = b.position
			else:
				if _down and not _moved:
					select_id(pick(to_design(b.position)))
				_down = false
			accept_event()
	elif event is InputEventMouseMotion and _down:
		var mm := event as InputEventMouseMotion
		if not _moved and mm.position.distance_to(_press) > TAP_SLOP:
			_moved = true
		if _moved:
			set_pan(_pan + mm.relative)
			accept_event()
	elif event is InputEventMagnifyGesture:
		var g := event as InputEventMagnifyGesture
		set_zoom(zoom * g.factor, g.position)
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_apply_view()
	elif what == NOTIFICATION_PREDELETE:
		# The card is owned by the map until a panel puts it into its layout; then the panel's tree frees it.
		if card != null and is_instance_valid(card) and card.get_parent() == null:
			card.free()

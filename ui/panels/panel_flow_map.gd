extends AnimPanel
## Flow map panel (Phase 8): layer buttons (EPS, coolant, plasma), the FlowMap and its read-only details card. The map reads the
## ship file for its topology and snapshots for its states. Tapping a line or node selects it (Phase 10: the map halos its feeds,
## loads and idle routes, and the SelectionDock beside it shows the trend and the controls; commands go through the dock).

const SHIP_PATH := "res://ships/1701d.json"
const LEGEND := "DASHES MOVE WITH THE FLOW (ARROWS WHEN STILL). RED LINE WITH AMBER HATCHING: OVERLOAD. HOLLOW LINE WITH A CROSS: OFFLINE. DROP: LEAK. DOTS WITH A SQUARE: ISOLATED. THICK BLUE HALO: FEEDS THE SELECTION. THICK PEACH HALO: THE LOADS BEHIND IT. THIN LAVENDER HALO: AN IDLE ROUTE THAT COULD TAKE OVER."

var map: FlowMap
var dock: SelectionDock
var _buttons := {}
var _pending_state := {}


func _build() -> void:
	var frame := kit.frame(title_text())
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	make_margin().add_child(frame)
	var bar := HFlowContainer.new()
	for layer: String in FlowMap.LAYER_NAMES:
		var b := kit.button()
		b.name = "layer_" + layer
		b.custom_minimum_size = Vector2(UiScale.dp(132.0), UiScale.dp(52.0))
		b.set_level(UiStatus.OK)
		var key := layer
		b.pressed.connect(func() -> void: _toggle(key))
		bar.add_child(b)
		_buttons[layer] = b
	frame.body.add_child(bar)
	map = FlowMap.new()
	map.name = "flow_map"
	map.clock = clock
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map.build(ShipData.read_file(SHIP_PATH), FlowMap.load_layout(FlowMap.LAYOUT_PATH))
	var side := VBoxContainer.new()
	side.add_child(map.card)
	dock = SelectionDock.new()
	dock.name = "dock"
	dock.host = host
	dock.kit = kit
	dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(dock)
	map.component_selected.connect(dock.show_id)
	var legend := Label.new()
	legend.text = LEGEND
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend.add_theme_color_override("font_color", TngTokens.DIM)
	side.add_child(legend)
	var side_scroll := ScrollContainer.new()
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_scroll.add_child(side)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _stacked:
		var col := VBoxContainer.new()
		col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		map.size_flags_stretch_ratio = 3.0
		side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side_scroll.size_flags_stretch_ratio = 1.0
		side_scroll.custom_minimum_size = Vector2(0, UiScale.dp(96.0))
		col.add_child(map)
		col.add_child(side_scroll)
		frame.body.add_child(col)
	else:
		var row := HBoxContainer.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side_scroll.custom_minimum_size = Vector2(UiScale.dp(250.0) * maxf(1.0, UiScale.text_factor()), 0)
		row.add_child(map)
		row.add_child(side_scroll)
		frame.body.add_child(row)
	map.host = host
	map.unit = unit_text() if unit_text() != "" else map.unit
	var snap := _snap()
	if not snap.is_empty():
		map.apply(snap)
	if not _pending_state.is_empty():
		map.set_view_state(_pending_state)
		_pending_state = {}
	_refresh_buttons()
	map.view_changed.connect(_refresh_buttons)


func _toggle(layer: String) -> void:
	map.set_layer(layer, not bool(map.layers.get(layer, true)))
	_refresh_buttons()


func _refresh_buttons() -> void:
	for layer: String in _buttons:
		var on := bool(map.layers.get(layer, true))
		var b: PanelButton = _buttons[layer]
		b.set_caption(layer.to_upper(), "ON" if on else "OFF")
		b.set_level(UiStatus.OK if on else UiStatus.OFF)
		b.set_toggle_state(on)


func capture_state() -> Dictionary:
	return {"map": map.view_state()} if map != null else {}


func restore_state(d: Dictionary) -> void:
	var m: Variant = d.get("map", {})
	if typeof(m) != TYPE_DICTIONARY:
		return
	if map == null:
		_pending_state = m
	else:
		map.set_view_state(m)
		_refresh_buttons()

class_name SelectionDock
extends VBoxContainer
## Phase 10: the engineering view of one selected component, shared by the flow map and the station inspectors. It shows what
## the solver delivers against what is requested, the conduits that feed the component and the loads behind it (and the idle
## routes that could take over), a rolling trend of power and temperature with the recent commands and fault events marked,
## and the few controls that matter: isolate or restore a conduit, a consumer's allocation and priority, and the way to the
## owning station. Commands go through host.send, so the sim validates them; a refusal is shown with its reason.
## UI only: it reads snapshots and the host's TrendStore and holds nothing the sim needs.

const SHIP_PATH := "res://ships/1701d.json"
const ALLOC_STEP := 0.1
const LIST_MAX := 6

static var _topo_cache: Array[Dictionary] = []

var host: Node
var kit: WidgetKit
var selected := ""
## False: no conduit, allocation or priority buttons (a panel that has its own); the station button stays.
var with_commands := true

var _name: Label
var _ro_power: Readout
var _ro_state: Readout
var _feeds: Label
var _loads: Label
var _standby: Label
var _power_graph: TrendGraph
var _temp_graph: TrendGraph
var _legend: Label
var _controls: HFlowContainer
var _result: Readout
var _sig := ""


static func topology() -> Array[Dictionary]:
	if _topo_cache.is_empty():
		_topo_cache = FlowModel.topology(ShipData.read_file(SHIP_PATH))
	return _topo_cache


func _ready() -> void:
	if host == null:
		host = get_node_or_null("/root/SimHost")
	if kit == null:
		kit = TngKit.new()
	add_theme_constant_override("separation", int(UiScale.dp(4.0)))
	_name = kit.caption("SELECT A COMPONENT")
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_name)
	_ro_power = kit.readout("Pwr / want", "")
	_ro_state = kit.readout("Integrity / temp", "")
	add_child(_ro_power)
	add_child(_ro_state)
	_feeds = _text_label("feeds")
	_loads = _text_label("loads")
	_standby = _text_label("standby")
	_power_graph = TrendGraph.new()
	_power_graph.name = "power_graph"
	_power_graph.title = "Power"
	add_child(_power_graph)
	_temp_graph = TrendGraph.new()
	_temp_graph.name = "temp_graph"
	_temp_graph.title = "Temperature"
	_temp_graph.minimum_h = 64.0
	add_child(_temp_graph)
	_legend = Label.new()
	_legend.name = "legend"
	_legend.text = "SOLID: DELIVERED. DASHED: REQUESTED. MARKS: TRIANGLE = YOUR COMMAND, CROSS = FAULT, BAR = WARNING, RING = RESOLVED."
	_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend.add_theme_color_override("font_color", TngTokens.DIM)
	add_child(_legend)
	_controls = HFlowContainer.new()
	_controls.name = "controls"
	add_child(_controls)
	_result = kit.readout("Result", "")
	add_child(_result)
	if host != null:
		host.snapshot_ready.connect(_on_snapshot)
		if selected == "" and str(host.get("selection")) != "":
			selected = str(host.get("selection"))
	refresh()


func _exit_tree() -> void:
	if host != null and host.snapshot_ready.is_connected(_on_snapshot):
		host.snapshot_ready.disconnect(_on_snapshot)


func _text_label(node_name: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", int(UiScale.fs(15.0)))
	add_child(l)
	return l


func show_id(id: String) -> void:
	selected = id
	_result.set_pair("Result", "", UiStatus.INFO)
	refresh()


func _on_snapshot(_s: Dictionary, _p: Dictionary) -> void:
	refresh()


func _comp(snap: Dictionary, id: String) -> Dictionary:
	var c: Variant = snap.get("components", {}).get(id, {})
	return c if typeof(c) == TYPE_DICTIONARY else {}


func _unit() -> String:
	return host.power_unit() if host != null and host.has_method("power_unit") else ""


func refresh() -> void:
	if _name == null or host == null:
		return
	var snap: Dictionary = host.snapshot
	var c := _comp(snap, selected)
	if selected == "" or c.is_empty():
		_name.text = "SELECT A COMPONENT"
		for n in [_ro_power, _ro_state, _feeds, _loads, _standby, _power_graph, _temp_graph, _legend, _controls]:
			(n as Control).visible = false
		return
	for n in [_ro_power, _ro_state, _power_graph, _temp_graph, _legend, _controls]:
		(n as Control).visible = true
	var kind := str(c.get("kind", ""))
	_name.text = "%s (%s)" % [UiStatus.pretty(selected).to_upper(), (str(c.get("state", "")) + " " + kind).to_upper()]
	var u := _unit()
	var delivered := float(c.get("power", 0.0))
	if kind == "consumer":
		var want := float(c.get("demand", 0.0)) * float(c.get("allocation", 1.0))
		_ro_power.set_pair("Pwr / want", ("%d / %d %s" % [roundi(delivered), roundi(want), u]).strip_edges(), UiStatus.OK if delivered >= want - 0.5 else (UiStatus.ALARM if delivered <= 0.0 and want > 0.0 else UiStatus.CAUTION))
	else:
		_ro_power.set_pair("Power" if kind != "conduit" else "Carrying", ("%d %s" % [roundi(delivered), u]).strip_edges(), UiStatus.INFO)
	_ro_state.set_pair("Integrity / temp", "%d%% / %d" % [roundi(float(c.get("integrity", 100.0))), roundi(float(c.get("temp", 0.0)))], UiStatus.level_of(c))
	_relations(snap)
	_graphs(c)
	_rebuild_controls(c)


func _relations(snap: Dictionary) -> void:
	var topo := topology()
	var rel := FlowModel.relations(snap, topo, selected)
	_feeds.text = _list("FEEDS", rel["up"], snap, "NONE CARRYING POWER IN")
	_loads.text = _list("LOADS", rel["down"], snap, "NONE CARRYING POWER OUT")
	_standby.text = _list("IDLE ROUTES", rel["standby"], snap, "NONE")
	for l: Label in [_feeds, _loads, _standby]:
		l.visible = true


func _list(head: String, ids: Array, snap: Dictionary, none: String) -> String:
	if ids.is_empty():
		return "%s: %s" % [head, none]
	var parts: Array[String] = []
	for i in mini(ids.size(), LIST_MAX):
		var cid: String = ids[i]
		parts.append("%s %d" % [UiStatus.pretty(cid).to_upper(), roundi(absf(float(_comp(snap, cid).get("power", 0.0))))])
	if ids.size() > LIST_MAX:
		parts.append("+%d MORE" % (ids.size() - LIST_MAX))
	return "%s: %s" % [head, ", ".join(PackedStringArray(parts))]


func _graphs(c: Dictionary) -> void:
	var tr: Variant = host.get("trends")   # a test host may have no history
	_power_graph.visible = tr != null
	_temp_graph.visible = tr != null
	_legend.visible = tr != null
	if tr == null:
		return
	var s: Dictionary = host.trends.series(selected)
	var lines := [{"name": "delivered", "color": TngTokens.PALE_BLUE, "dash": 0.0, "values": s["power"]}]
	if c.has("demand"):
		lines.append({"name": "requested", "color": TngTokens.PEACH, "dash": 6.0, "values": s["demand"]})
	_power_graph.unit_text = _unit()
	_power_graph.set_data(s["ticks"], lines, host.trends.marks)
	_temp_graph.set_data(s["ticks"], [{"name": "temp", "color": TngTokens.SALMON, "dash": 0.0, "values": s["temp"]}], host.trends.marks)


# ---- controls -----------------------------------------------------------------------------------

func _rebuild_controls(c: Dictionary) -> void:
	var sig := "%s|%s|%s" % [selected, c.get("kind", ""), c.get("cut", "")]
	if sig == _sig:
		return
	_sig = sig
	for ch in _controls.get_children():
		_controls.remove_child(ch)
		ch.queue_free()
	var kind := str(c.get("kind", ""))
	if kind == "conduit" and with_commands:
		var cut: bool = bool(c.get("cut", false))
		_add("dock_isolate" if not cut else "dock_restore", "RESTORE" if cut else "ISOLATE",
			{"type": "restore_conduit" if cut else "cut_conduit", "target": selected})
	elif kind == "consumer" and with_commands:
		_add("dock_alloc_down", "ALLOC -10%", {}, func() -> Dictionary: return {"type": "set_allocation", "target": selected, "value": maxf(0.0, snappedf(float(_comp(host.snapshot, selected).get("allocation", 1.0)) - ALLOC_STEP, 0.01))})
		_add("dock_alloc_up", "ALLOC +10%", {}, func() -> Dictionary: return {"type": "set_allocation", "target": selected, "value": minf(1.0, snappedf(float(_comp(host.snapshot, selected).get("allocation", 1.0)) + ALLOC_STEP, 0.01))})
		_add("dock_prio_down", "PRIORITY -1", {}, func() -> Dictionary: return {"type": "set_priority", "target": selected, "value": int(_comp(host.snapshot, selected).get("priority", 100)) - 1})
		_add("dock_prio_up", "PRIORITY +1", {}, func() -> Dictionary: return {"type": "set_priority", "target": selected, "value": int(_comp(host.snapshot, selected).get("priority", 100)) + 1})
	var station := owning_station(selected)
	var b := kit.button()
	b.name = "dock_station"
	b.custom_minimum_size = Vector2(UiScale.dp(140.0), UiScale.touch_min())
	b.set_caption(host.panel_title(station).to_upper() if station != "" else "NO STATION")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void: go_to_station())
	_controls.add_child(b)


func _add(node_name: String, caption: String, cmd: Dictionary, make: Callable = Callable()) -> void:
	var b := kit.button()
	b.name = node_name
	b.custom_minimum_size = Vector2(UiScale.dp(120.0), UiScale.touch_min())
	b.set_caption(caption)
	b.pressed.connect(func() -> void: command(make.call() if make.is_valid() else cmd))
	_controls.add_child(b)


## Sends a command through the host and shows the answer: sent, or refused with the sim's reason.
func command(cmd: Dictionary) -> Dictionary:
	if not host.has_method("send"):
		return {"accepted": false, "reason": "no ship"}
	var res: Dictionary = host.send(cmd)
	if res.get("accepted", false):
		_result.set_pair("Result", "SENT " + str(cmd.get("type", "")).to_upper().replace("_", " "), UiStatus.OK)
	else:
		_result.set_pair("Result", "REFUSED: " + str(res.get("reason", "no reason given")).to_upper(), UiStatus.CAUTION)
	return res


## The station that owns `id`: the first panel of the map that lists it, ignoring the overview panels.
func owning_station(id: String) -> String:
	if not host.has_method("panel_ids"):
		return ""
	var overview := ["msd", "flow_map", "engineering_log"]
	var fallback := ""
	for pid: String in host.panel_ids():
		if host.panel_components(pid).has(id):
			if not overview.has(pid):
				return pid
			if fallback == "":
				fallback = pid
	return fallback


func go_to_station() -> bool:
	var pid := owning_station(selected)
	if pid == "":
		_result.set_pair("Result", "NO OWNING STATION", UiStatus.CAUTION)
		return false
	if host.has_signal("station_requested"):
		host.station_requested.emit(pid)
	return true

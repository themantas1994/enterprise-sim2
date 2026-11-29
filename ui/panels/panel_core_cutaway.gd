extends AnimPanel
## Core cutaway panel (Phase 8): the animated warp core (CoreView) beside the numbers the sim provides for it. Every readout has a
## sim source (ship.warp, ship.coolant, the warp_core component); nothing is invented. Read only: no controls, no commands.

const READOUTS := [
	["stage", "Stage"], ["warp", "Warp factor"], ["output", "Output"], ["ratio", "Ratio"], ["pressure", "Pressure"], ["field", "Field"],
	["alignment", "Alignment"], ["matter", "Matter usable"], ["anti", "Antimatter usable"], ["temp", "Core temp"],
	["containment", "Containment"], ["coolant", "Coolant loop"], ["ring", "Forcefield"],
]

var view: CoreView
var _ro := {}
var _scroll: ScrollContainer


func _build() -> void:
	var frame := kit.frame(title_text())
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	make_margin().add_child(frame)
	view = CoreView.new()
	view.name = "core_view"
	view.clock = clock
	view.unit = unit_text()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for r: Array in READOUTS:
		var ro := kit.readout(r[1], "")
		ro.name = "ro_" + str(r[0])
		list.add_child(ro)
		_ro[r[0]] = ro
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if _stacked:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(_padded(list))
		view.custom_minimum_size = Vector2(0, UiScale.dp(400.0))
		view.size_flags_vertical = Control.SIZE_FILL
		col.add_child(view)
		_scroll.add_child(col)
		frame.body.add_child(_scroll)
	else:
		var row := HBoxContainer.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_scroll.custom_minimum_size = Vector2(UiScale.dp(290.0) * maxf(1.0, UiScale.text_factor()), 0)
		_scroll.add_child(_padded(list))
		row.add_child(_scroll)
		row.add_child(view)
		frame.body.add_child(row)
	view.host = host


## The readout list with a gap on the right, so values never touch the scrollbar.
func _padded(list: Control) -> MarginContainer:
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_right", int(UiScale.dp(16.0)))
	m.add_child(list)
	return m


func _put(key: String, text: String, level: String = UiStatus.INFO) -> void:
	(_ro[key] as Readout).set_pair(str(READOUTS.filter(func(r: Array) -> bool: return r[0] == key)[0][1]), text, level)


func _on_snapshot(snap: Dictionary, _prev: Dictionary) -> void:
	if _ro.is_empty():
		return
	var w := ship("warp")
	var core_id := "warp_core"
	var comps: Variant = snap.get("components", {})
	var core: Dictionary = (comps as Dictionary).get(core_id, {}) if typeof(comps) == TYPE_DICTIONARY and typeof((comps as Dictionary).get(core_id, {})) == TYPE_DICTIONARY else {}
	var stage := str(w.get("stage", ""))
	_put("stage", stage if stage != "" else "-", UiStatus.STATE_LEVEL.get(stage, UiStatus.INFO))
	_put("warp", "WARP %.1f" % float(ship("propulsion").get("warp", 0.0)))
	_put("output", "%d%%" % roundi(float(w.get("cap", 0.0)) * 100.0))
	var ratio := float(w.get("ratio", 0.0))
	var target := float(w.get("ratio_target", 0.0))
	var off := target > 0.0 and absf(ratio - target) / target > 0.15 and stage == "online"
	_put("ratio", "%.1f:1" % ratio, UiStatus.CAUTION if off else UiStatus.INFO)
	_put("pressure", "%d KPA" % roundi(float(w.get("pressure_kpa", 0.0))))
	var field := float(w.get("field_pct", 0.0))
	_put("field", "%d%%" % roundi(field), UiStatus.ALARM if field < 50.0 else (UiStatus.CAUTION if field < 80.0 else UiStatus.OK))
	_put("alignment", "%d%%" % roundi(float(w.get("alignment", 0.0)) * 100.0))
	_put("matter", "%d/%d" % [int(w.get("matter_usable", 0)), int(FlowModel.MATTER_INJECTORS)])
	_put("anti", "%d/%d" % [int(w.get("antimatter_usable", 0)), int(FlowModel.ANTI_INJECTORS)])
	_put("temp", "%d" % roundi(float(core.get("temp", 0.0))), UiStatus.STATE_LEVEL.get(str(core.get("state", "")), UiStatus.INFO))
	var breach := str(w.get("breach", ""))
	if breach == "uncontained":
		_put("containment", "LOST", UiStatus.ALARM)
	elif breach == "contained":
		_put("containment", "CONTAINED", UiStatus.CAUTION)
	elif stage == "containment_failing":
		_put("containment", "FAILING", UiStatus.ALARM)
	elif stage == "ejected":
		_put("containment", "EJECTED", UiStatus.CAUTION)
	else:
		_put("containment", "OK", UiStatus.OK)
	var cl := FlowModel.coolant(snap, "coolant_core")
	var cl_text := "%d%%" % roundi(float(cl["level"]) * 100.0)
	if cl["state"] == FlowModel.S_LEAK:
		_put("coolant", cl_text + " LEAK", UiStatus.ALARM)
	elif cl["state"] == FlowModel.S_ISOLATED:
		_put("coolant", cl_text + " ISOLATED", UiStatus.CAUTION)
	elif cl["state"] == FlowModel.S_DEAD:
		_put("coolant", "-", UiStatus.OFF)
	else:
		_put("coolant", cl_text, UiStatus.OK)
	_put("ring", ("ON %d%%" % roundi(float(w.get("forcefield", 0.0)) * 100.0)) if bool(w.get("forcefield_on", false)) else "OFF", UiStatus.OK if bool(w.get("forcefield_on", false)) else UiStatus.OFF)


func capture_state() -> Dictionary:
	return {"scroll": _scroll.scroll_vertical if _scroll != null else 0}


func restore_scroll(d: Dictionary) -> void:
	if _scroll != null:
		_scroll.scroll_vertical = int(d.get("scroll", 0))

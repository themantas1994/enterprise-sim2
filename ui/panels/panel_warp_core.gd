extends PanelBase
## Warp core panel: reactor controls, forcefield, mode, coolant loop, start-up steps and warp factor.
## Reads only the ids of its map entry (layout hints below match parts of id names) and the `ship` sections.

const WARP_MAX := 9.6   # D-DESIGN-003 maximum warp factor; the runtime validates every request
const EJECT_ARM_TICKS := 30

var _core: Readout
var _core_view: CoreView
var _core_toggle: PanelButton
var _core_open := true
var _core_user_set := false        # only a choice the player made is kept over a rebuild; the default follows the layout


func _group_defs() -> Array:
	return [
		["CORE", ["warp_core"]],
		["MATTER INJECTORS", ["injector_matter"]],
		["ANTIMATTER INJECTORS", ["injector_antimatter"]],
		["CONSTRICTORS", ["constrictor"]],
		["DILITHIUM FRAME", ["dilithium"]],
		["NACELLES", ["nacelle"]],
		["COOLANT", ["coolant"]],
	]


func _inspector_reactor() -> bool:
	return false


func _core_cmd(key: String, type: String) -> void:
	var id := reactor_id()
	if id == "":
		_ctl_error(key, "no reactor in this panel")
		return
	send_ctl(key, {"type": type, "target": id})


func _on_eject() -> void:
	if tick_now() - _arm_tick <= EJECT_ARM_TICKS:
		_arm_tick = -1000
		_core_cmd("eject", "reactor_eject")
	else:
		_arm_tick = tick_now()
	_update_controls(_snap())


func _build_controls() -> void:
	add_button("shutdown", "SHUTDOWN", func() -> void: _core_cmd("shutdown", "reactor_shutdown"))
	add_button("eject", "EJECT", _on_eject, UiStatus.CAUTION)
	add_button("field", "FIELD", func() -> void: send_ctl("field", {"type": "containment_field", "value": not ship("warp").get("forcefield_on", false)}))
	var loop := id_with("coolant")
	if loop != "":
		add_button("isolate", "ISOLATE LOOP", func() -> void: send_ctl("isolate", {"type": "coolant_isolate", "target": loop, "value": not ship("coolant").get(loop, {}).get("isolated", false)}))
		add_button("refill", "REFILL LOOP", func() -> void: send_ctl("refill", {"type": "coolant_refill", "target": loop, "value": not ship("coolant").get(loop, {}).get("refilling", false)}))
	add_button("start", "START", func() -> void: _core_cmd("start", "reactor_start"))
	add_button("online", "ONLINE", func() -> void: _core_cmd("online", "reactor_online"))
	add_button("mode", "MODE", func() -> void: send_ctl("mode", {"type": "core_set_mode", "value": "power" if ship("warp").get("mode", "power") == "warp" else "warp"}))
	add_cmd_button("inject", "INJECT", {"type": "core_inject"})
	add_cmd_button("pressurize", "PRESSURIZE", {"type": "core_pressurize"})
	add_cmd_button("align", "ALIGN", {"type": "core_align"})
	add_slider("warp", "Warp factor", 0.0, WARP_MAX, 0.1, func(v: float) -> Dictionary: return {"type": "set_warp", "value": snappedf(v, 0.1)}, 1.0, 1, "", _controls)


func _build_extra(c: VBoxContainer) -> void:
	# the compact animated core (Phase 8): shown on desktop and phone landscape, collapsed by default on a phone held upright
	_core_open = not UiScale.is_portrait(self)
	_core_toggle = kit.button()
	_core_toggle.name = "core_view_toggle"
	_core_toggle.custom_minimum_size = Vector2(UiScale.dp(132.0), UiScale.dp(52.0))
	_core_toggle.pressed.connect(func() -> void:
		_core_user_set = true
		_set_core_open(not _core_open))
	c.add_child(_core_toggle)
	_core_view = CoreView.new()
	_core_view.name = "core_view"
	_core_view.compact = true
	_core_view.unit = host.power_unit() if host != null else ""
	_core_view.host = host
	c.add_child(_core_view)
	_set_core_open(_core_open)
	_core = kit.readout("Core")
	c.add_child(_core)
	add_seg(c, "step", "Cold start steps")


func _set_core_open(open: bool) -> void:
	_core_open = open
	if _core_view != null:
		_core_view.visible = open
	if _core_toggle != null:
		_core_toggle.set_caption("CORE VIEW", "SHOWN" if open else "HIDDEN")
		_core_toggle.set_toggle_state(open)


func _local_state() -> Dictionary:
	return {"core_view_open": _core_open} if _core_user_set else {}


func _set_local_state(d: Dictionary) -> void:
	if d.has("core_view_open"):
		_core_user_set = true
		_set_core_open(bool(d["core_view_open"]))


func _update_controls(_snap_data: Dictionary) -> void:
	var w := ship("warp")
	var on := UiStatus.OK
	set_toggle("field", "FIELD", w.get("forcefield_on", false), on)
	set_button("mode", "MODE", str(w.get("mode", "")), UiStatus.INFO)
	var armed := tick_now() - _arm_tick <= EJECT_ARM_TICKS
	set_button("eject", "CONFIRM EJECT" if armed else "EJECT", "", UiStatus.ALARM if armed else UiStatus.CAUTION)
	var loop := id_with("coolant")
	if loop != "":
		var cl: Dictionary = ship("coolant").get(loop, {})
		set_button("isolate", "ISOLATE LOOP", "ON" if cl.get("isolated", false) else "OFF", UiStatus.CAUTION if cl.get("isolated", false) else UiStatus.OK)
		set_button("refill", "REFILL LOOP", "ON" if cl.get("refilling", false) else "OFF", UiStatus.INFO if cl.get("refilling", false) else UiStatus.OK)
	sync_slider("warp", float(ship("propulsion").get("warp_target", 0.0)))


func _update_extra(_snap_data: Dictionary) -> void:
	var step := int(ship("warp").get("step", 0))
	var online: bool = str(ship("warp").get("stage", "")) == "online" or str(comp(reactor_id()).get("state", "")) == "online"
	if online:
		set_seg("step", 3, 3, UiStatus.OK, "ONLINE")
	else:
		set_seg("step", step, 3, UiStatus.INFO)
	var id := reactor_id()
	if id == "":
		return
	var c := comp(id)
	var cd := float(c.get("countdown", 0.0))
	var stage := str(ship("warp").get("stage", ""))
	var st := str(c.get("state", ""))
	_core.set_pair("Core " + st + ("" if stage == "" or stage == st else " " + stage), UiStatus.clock(cd) if cd > 0.0 else fmt(float(c.get("temp", 0.0))), UiStatus.level_of(c))

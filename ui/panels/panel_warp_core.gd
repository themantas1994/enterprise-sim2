extends PanelBase
## Warp core panel: reactor controls, forcefield, mode, coolant loop, start-up steps and warp factor.
## Reads only the ids of its map entry (layout hints below match parts of id names) and the `ship` sections.

const WARP_MAX := 9.6   # D-DESIGN-003 rated maximum warp factor; the runtime validates every request
const OVERDRIVE_MAX := 9.975   # D-OVRD-001 top of the armed overdrive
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
	add_button("overdrive", "OVERDRIVE", func() -> void: send_ctl("overdrive", {"type": "warp_overdrive_set", "value": not ship("propulsion").get("overdrive", false)}), UiStatus.OK, "SAFE")
	add_button("override", "OVERRIDE", func() -> void: send_ctl("override", {"type": "warp_override_set", "value": not ship("propulsion").get("override", false)}), UiStatus.OK, "OFF")
	add_slider("warp", "Warp factor", 0.0, WARP_MAX, 0.1, func(v: float) -> Dictionary:
		var od: bool = ship("propulsion").get("overdrive", false)
		return {"type": "set_warp", "value": clampf(snappedf(v, 0.025 if od else 0.1), 0.0, OVERDRIVE_MAX if od else WARP_MAX)}, 1.0, 1, "", _controls)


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
	add_bar(c, "stress", "Warp stress")
	add_ro(c, "stress_why", "Stress cause")
	add_ro(c, "computer", "Computer")
	add_ro(c, "failure", "Last failure")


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
	var pr := ship("propulsion")
	var od: bool = pr.get("overdrive", false)
	set_button("overdrive", "OVERDRIVE", "ARMED" if od else "SAFE", UiStatus.CAUTION if od else UiStatus.OK)
	var b: PanelButton = _ctl.get("overdrive")
	if b != null:
		b.set_toggle_state(od)
	var ov: bool = pr.get("override", false)
	set_button("override", "OVERRIDE", "ON" if ov else "OFF", UiStatus.ALARM if ov else UiStatus.OK)
	var bo: PanelButton = _ctl.get("override")
	if bo != null:
		bo.set_toggle_state(ov)
	var sl: PanelSlider = _ctl.get("warp")
	if sl != null:
		var hi := OVERDRIVE_MAX if od else WARP_MAX
		if not is_equal_approx(sl.max_value, hi):
			_updating = true   # the range change must not send a command
			sl.step = 0.025 if od else 0.1
			sl.max_value = hi
			sl.value_decimals = 3 if od else 1
			_updating = false
			sl.queue_redraw()
	sync_slider("warp", float(pr.get("warp_target", 0.0)))


func _update_extra(_snap_data: Dictionary) -> void:
	_update_stress()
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


const FAIL_TEXT := {
	"injector_timing": "INJECTOR TIMING", "conduit_damage": "PLASMA CONDUIT", "coil_instability": "COIL INSTABILITY", "field_control": "FIELD CONTROL",
}


## Computer status line: what the protection is doing now (D-OVRD-007, D-OVRD-008).
static func computer_text(pr: Dictionary) -> Array:
	var left := ceili(float(pr.get("shutdown_left", 0)) * 0.1)
	if left > 0:
		return ["ISOLATED, PURGING %d S" % left, UiStatus.ALARM]
	if bool(pr.get("override", false)):
		return ["OVERRIDE: PROTECTION OFF", UiStatus.ALARM]
	if bool(pr.get("throttled", false)):
		return ["THROTTLED TO %.1f" % float(pr.get("warp_sustained", 9.2)), UiStatus.CAUTION]
	if float(pr.get("warp_stress", 0.0)) >= 0.5:
		return ["WARNING: STRESS HIGH", UiStatus.CAUTION]
	return ["NORMAL", UiStatus.OK]


## Warp stress (D-OVRD-002..010): the bar fills toward the field failure; the cause line says what is adding to it.
func _update_stress() -> void:
	var pr := ship("propulsion")
	var st := clampf(float(pr.get("warp_stress", 0.0)), 0.0, 1.0)
	set_bar("stress", st, 1.0, UiStatus.OK if st < 0.5 else (UiStatus.CAUTION if st < 0.8 else UiStatus.ALARM), "%d%%" % int(round(st * 100.0)))
	var why := str(pr.get("stress_cause", "none"))
	var txt := {"none": "COOLING" if st > 0.0 else "NONE", "overdrive": "OVERDRIVE", "deflector": "DEFLECTOR SHORT OF POWER", "both": "OVERDRIVE AND DEFLECTOR"}
	set_ro("stress_why", str(txt.get(why, "NONE")), UiStatus.INFO if why == "none" else UiStatus.CAUTION)
	var ct := computer_text(pr)
	set_ro("computer", str(ct[0]), str(ct[1]))
	var lf: Dictionary = pr.get("last_failure", {})
	if lf.is_empty():
		set_ro("failure", "NONE", UiStatus.INFO)
	else:
		set_ro("failure", str(FAIL_TEXT.get(str(lf.get("mode", "")), "UNKNOWN")) + (", CORE STRESSED" if bool(lf.get("core", false)) else ""), UiStatus.ALARM if bool(pr.get("eject_advised", false)) else UiStatus.CAUTION)
	if bool(pr.get("eject_advised", false)):
		set_ro("computer", "CORE FAILING: EJECT IS LAST RESORT", UiStatus.ALARM)

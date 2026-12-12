extends PanelBase
## Nacelles panel (ADR 0003 section 4): coils and injectors of both nacelles by warp band, nacelle release,
## pod ejection (core ejection is on the warp core panel, which owns the reactor id), antimatter generator, Bussard collectors and the shield compensation switch.
## Reads `ship.nacelles`, `ship.fuel`, `ship.warp`, `ship.propulsion`, `ship.shields`, `ship.separation` and the
## ids of its map entry. Writes only through the commands of the note.

const SIDES := ["port", "stbd"]

var _strip: AnimStrip


func _group_defs() -> Array:
	return [
		["NACELLE COILS", ["nacelle_coil"]],
		["NACELLE LATCHES", ["nacelle_latches"]],
		["WARP NACELLES", ["warp_nacelle"]],
		["ANTIMATTER", ["antimatter"]],
		["BUSSARD", ["bussard"]],
	]


func _collapse_numbered() -> bool:
	return true


func _closed(side: String) -> bool:
	var n := _nac(side)
	return bool(n["injectors_closed"]) if n.has("injectors_closed") else float(n.get("inj_hz", 0.0)) <= 0.0


func _build_controls() -> void:
	begin_group("Nacelle release (second press confirms)")
	for side: String in SIDES:
		var s := side
		add_confirm_button("release_" + s, "RELEASE " + s.to_upper(), func() -> Dictionary: return {"type": "nacelle_eject", "target": s})
	add_confirm_button("pods", "EJECT PODS", func() -> Dictionary: return {"type": "pods_eject"})
	begin_group("Injectors")
	for side: String in SIDES:
		var s := side
		# value true opens the injectors (ADR 0003): a closed pair is opened, an open pair is closed
		add_button("inj_" + s, "INJECTORS " + s.to_upper(), func() -> void: send_ctl("inj_" + s, {"type": "nacelle_injector_set", "target": s, "value": _closed(s)}), UiStatus.INFO)
	begin_group("Fuel and shields")
	add_button("generator", "GENERATOR", func() -> void: send_ctl("generator", {"type": "antimatter_generator_set", "value": not ship("fuel").get("generator_on", false)}))
	add_button("bussard", "BUSSARD", func() -> void: send_ctl("bussard", {"type": "bussard_set", "value": not ship("fuel").get("bussard_on", false)}))
	add_button("compensation", "SHIELD COMP", func() -> void: send_ctl("compensation", {"type": "shield_compensation_set", "value": not ship("shields").get("compensation", true)}))


func _nac(side: String) -> Dictionary:
	var n: Variant = ship("nacelles").get(side, {})
	return n if typeof(n) == TYPE_DICTIONARY else {}


func _build_extra(c: VBoxContainer) -> void:
	_strip = AnimStrip.new()
	_strip.setup(kit, "nacelle_view", "NACELLE VIEW", NacelleView.new(), self, host)   # Phase 9 A6: reads ship.nacelles and ship.propulsion only, sends nothing
	c.add_child(_strip)
	for side: String in SIDES:
		add_heading(c, "Nacelle " + side)
		add_seg(c, "coils_" + side, "Coils")
		add_ro(c, "inj_" + side, "Injectors")
		add_bar(c, "flow_" + side, "Plasma flow")
		add_bar(c, "heat_" + side, "Coil heat")
		add_bar(c, "wear_" + side, "Wear")
		add_ro(c, "att_" + side, "Attached")
		add_ro(c, "pwr_" + side, "Grid power")
	add_ro(c, "limit", "Warp limit")
	add_ro(c, "shape", "Shape")
	add_ro(c, "retune", "Retune")
	add_heading(c, "Fuel and ejection")
	add_ro(c, "eject_ready", "Ejection power")
	add_ro(c, "auto_eject", "Auto eject")
	add_ro(c, "pods", "Pods ejected")
	add_ro(c, "generator", "Generator rate")
	add_ro(c, "burn", "Burn")
	add_ro(c, "bussard", "Bussard")
	add_ro(c, "bussard_tank", "Bussard tank")
	add_ro(c, "comp", "Shield compensation")
	add_ro(c, "coupling", "Coupling loss")
	add_ro(c, "sep", "Separation")


func _update_controls(_snap_data: Dictionary) -> void:
	var f := ship("fuel")
	set_toggle("generator", "GENERATOR", f.get("generator_on", false))
	set_toggle("bussard", "BUSSARD", f.get("bussard_on", false))
	set_toggle("compensation", "SHIELD COMP", ship("shields").get("compensation", true))
	for side: String in SIDES:
		var n := _nac(side)
		set_button("inj_" + side, "INJECTORS " + side.to_upper(), "CLOSED" if _closed(side) else "OPEN", UiStatus.OFF if _closed(side) else UiStatus.INFO)
		set_button("release_" + side, "RELEASE " + side.to_upper(), "GONE" if not n.get("attached", true) else "", UiStatus.OFF if not n.get("attached", true) else UiStatus.CAUTION)


func _update_extra(_snap_data: Dictionary) -> void:
	for side: String in SIDES:
		var n := _nac(side)
		var coils := int(n.get("coils_ok", 0))
		set_seg("coils_" + side, coils, 18, frac_level(float(coils) / 18.0, 1.0, 0.5))
		set_ro("inj_" + side, "%.0f HZ / %.0f NS" % [float(n.get("inj_hz", 0.0)), float(n.get("inj_open_ns", 0.0))], UiStatus.INFO)
		var flow := float(n.get("plasma_flow", 0.0))
		set_bar("flow_" + side, flow, 1.0, UiStatus.OK, "%d%%" % int(round(flow * 100.0)))
		var heat := float(n.get("coil_heat", 0.0))
		set_bar("heat_" + side, heat, 1.0, UiStatus.OK if heat < 0.6 else (UiStatus.CAUTION if heat < 0.85 else UiStatus.ALARM), "%d%%" % int(round(heat * 100.0)))
		var wear := float(n.get("wear", 0.0))
		set_bar("wear_" + side, wear, 1.0, UiStatus.OK if wear < 0.5 else (UiStatus.CAUTION if wear < 0.8 else UiStatus.ALARM), "%d%%" % int(round(wear * 100.0)))
		var nc := comp("warp_nacelle_" + side)
		if not nc.is_empty():
			var want := float(nc.get("demand", 0.0)) * float(nc.get("allocation", 1.0))
			var got := float(nc.get("power", 0.0))
			set_ro("pwr_" + side, ("%d / %d %s" % [roundi(got), roundi(want), unit()]).strip_edges(), UiStatus.OK if got >= want - 0.5 else (UiStatus.ALARM if got <= 0.0 else UiStatus.CAUTION))
		set_ro("att_" + side, "ATTACHED" if n.get("attached", true) else "RELEASED", UiStatus.OK if n.get("attached", true) else UiStatus.OFF)
	var lim := NacelleModel.limit(_snap(), host.prev if host != null else {})
	var words := NacelleModel.limit_text(lim)
	set_ro("limit", words if words != "" else "NONE (STRESS %d%%)" % roundi(float(lim["stress"]) * 100.0), {"purge": UiStatus.ALARM, "throttled": UiStatus.CAUTION, "recovering": UiStatus.INFO}.get(str(lim["kind"]), UiStatus.OK))
	var shape := str(ship("nacelles").get("shape", "intact"))
	set_ro("shape", shape, UiStatus.OK if shape == "intact" else (UiStatus.CAUTION if shape == "altered" else UiStatus.ALARM))
	var retune := str(ship("nacelles").get("retune", "none"))
	set_ro("retune", retune, UiStatus.CAUTION if retune == "retuning" else UiStatus.INFO)
	var w := ship("warp")
	var can_eject: bool = w.get("eject_ready", false)
	set_ro("eject_ready", "READY" if can_eject else "NOT READY", UiStatus.OK if can_eject else UiStatus.ALARM)
	set_ro("auto_eject", "LATCHED" if w.get("auto_eject", false) else "ARMED", UiStatus.CAUTION if w.get("auto_eject", false) else UiStatus.INFO)
	var f := ship("fuel")
	set_ro("pods", yes_no(f.get("pods_ejected", false)), UiStatus.CAUTION if f.get("pods_ejected", false) else UiStatus.OK)
	set_ro("generator", "%.3f M3/H" % float(f.get("generator_rate_m3h", 0.0)), UiStatus.INFO)
	set_ro("burn", "%.3f M3/H" % float(f.get("burn_m3h", 0.0)), UiStatus.INFO)
	set_ro("bussard", ("ON %.3f M3/H" % float(f.get("bussard_rate_m3h", 0.0))) if f.get("bussard_on", false) else "OFF", UiStatus.OK if f.get("bussard_on", false) else UiStatus.OFF)
	set_ro("bussard_tank", "%.1f M3" % float(f.get("bussard_tank_m3", 0.0)), UiStatus.INFO)
	var sh := ship("shields")
	set_ro("comp", ("ON, OK" if sh.get("compensation_ok", false) else "ON, FAILED") if sh.get("compensation", true) else "OFF", UiStatus.OK if sh.get("compensation_ok", false) and sh.get("compensation", true) else (UiStatus.OFF if not sh.get("compensation", true) else UiStatus.CAUTION))
	var loss := float(ship("propulsion").get("coupling_loss_pct", 0.0))
	set_ro("coupling", "%.1f %%" % loss, UiStatus.OK if loss <= 0.0 else UiStatus.CAUTION)
	set_ro("sep", str(ship("separation").get("state", "docked")), UiStatus.INFO)


func _local_state() -> Dictionary:
	return _strip.state() if _strip != null else {}


func _set_local_state(d: Dictionary) -> void:
	if _strip != null:
		_strip.restore(d)

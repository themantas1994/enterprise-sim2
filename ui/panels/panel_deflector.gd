extends PanelBase
## Deflector panel (ADR 0003 section 4): navigational deflector generators and output, sensor blind zone,
## tractor emitters and RCS. Reads `ship.deflector`, `ship.tractor`, `ship.rcs`, `ship.propulsion` and the ids
## of its map entry. Writes only through the commands of the note (and the generic allocation slider).

const EMITTERS := ["fore", "aft", "dorsal"]
const SENSORS := ["subspace", "gravimetric", "longrange"]
const RANGE_MAX_KM := 20000.0   # ADR 0003 section 2: capacity falls to about 1 t at 20,000 km
const MASS_MAX_T := 7500000.0   # ADR 0003 section 2: 7.5e6 t under 1 km


func _group_defs() -> Array:
	return [
		["DEFLECTOR", ["nav_deflector", "navdef"]],
		["SENSORS", ["sensor"]],
		["TRACTOR", ["tractor"]],
		["RCS", ["rcs"]],
	]


func _build_controls() -> void:
	begin_group("Generators")
	for n in range(0, 4):
		var gens := n
		add_button("gens_%d" % gens, "GENERATORS %d" % gens, func() -> void: send_ctl("gens_%d" % gens, {"type": "deflector_set", "gens": gens}), UiStatus.INFO)
	begin_group("Sensor mode")
	for mode in ["narrow", "wide"]:
		var m: String = mode
		add_button("sensor_" + m, "SENSORS " + m.to_upper(), func() -> void: send_ctl("sensor_" + m, {"type": "sensor_mode_set", "value": m}), UiStatus.INFO)
	begin_group("Thrusters")
	add_button("rcs", "RCS", func() -> void: send_ctl("rcs", {"type": "rcs_set", "value": not ship("rcs").get("active", false)}))
	begin_group("Tractor beam")
	add_value_slider("range", "Tractor range", 0.0, RANGE_MAX_KM, 50.0, 100.0, 0, " km", group_box())
	add_value_slider("mass", "Tractor mass", 0.0, MASS_MAX_T, 1000.0, 1000.0, 0, " t", group_box())
	for e in EMITTERS:
		var em: String = e
		add_button("engage_" + em, "HOLD " + em.to_upper(), func() -> void: send_ctl("engage_" + em, {"type": "tractor_engage", "emitter": em, "range_km": val("range"), "mass_t": val("mass")}))
		add_button("release_" + em, "RELEASE " + em.to_upper(), func() -> void: send_ctl("release_" + em, {"type": "tractor_release", "emitter": em}), UiStatus.CAUTION)


var _strip: AnimStrip


## Phase 9 A7: the beam strip (DeflectorView) is kept collapsed or open across a rebuild.
func _local_state() -> Dictionary:
	return _strip.state() if _strip != null else {}


func _set_local_state(d: Dictionary) -> void:
	if _strip != null:
		_strip.restore(d)


func _build_extra(c: VBoxContainer) -> void:
	_strip = AnimStrip.new()
	_strip.setup(kit, "deflector_view", "DEFLECTOR VIEW", DeflectorView.new(), self, host)
	c.add_child(_strip)
	add_heading(c, "Navigational deflector")
	add_seg(c, "gens", "Generators")
	add_bar(c, "output", "Output")
	add_bar(c, "protection", "Protection")
	add_ro(c, "mw", "Draw")
	add_ro(c, "steer", "Steering")
	add_seg(c, "saucer", "Saucer units")
	add_ro(c, "warp", "Warp factor")
	add_ro(c, "mode", "Sensor mode")
	add_ro(c, "blind", "Sensor blind zone")
	for s in SENSORS:
		add_bar(c, "sensor_" + s, "Sensor " + s)
	add_heading(c, "Tractor")
	for e in EMITTERS:
		add_ro(c, "em_" + e, "Emitter " + e)
	add_ro(c, "held", "Held")
	add_ro(c, "range", "Range")
	add_ro(c, "capacity", "Mass / capacity")
	add_ro(c, "tdraw", "Tractor draw")
	add_heading(c, "RCS")
	add_seg(c, "quads", "Quads")
	add_ro(c, "thrust", "Thrust")
	add_ro(c, "rfuel", "RCS fuel")
	add_ro(c, "ractive", "RCS")


func _update_controls(_snap_data: Dictionary) -> void:
	var d := ship("deflector")
	var gens := int(d.get("gens_on", 0))
	for n in range(0, 4):
		set_button("gens_%d" % n, "GENERATORS %d" % n, "RUNNING" if n == gens else "", UiStatus.OK if n == gens else UiStatus.INFO)
	var mode := str(d.get("sensor_mode", "narrow"))
	for m in ["narrow", "wide"]:
		set_button("sensor_" + m, "SENSORS " + m.to_upper(), "SET" if m == mode else "", UiStatus.OK if m == mode else UiStatus.INFO)
	set_toggle("rcs", "RCS", ship("rcs").get("active", false))
	var t := ship("tractor")
	for e in EMITTERS:
		var on: bool = t.get("emitters", {}).get(e, {}).get("on", false)
		set_button("engage_" + e, "HOLD " + e.to_upper(), "ON" if on else "", UiStatus.OK if on else UiStatus.INFO)


func _update_extra(_snap_data: Dictionary) -> void:
	var d := ship("deflector")
	var gens := int(d.get("gens_on", 0))
	set_seg("gens", gens, 3, UiStatus.OK if gens > 0 else UiStatus.OFF)
	var out := float(d.get("output_pct", 0.0))
	set_bar("output", out, 100.0, UiStatus.OK if out < 70.0 else (UiStatus.CAUTION if out < 90.0 else UiStatus.ALARM), "%d%%" % int(round(out)))
	var prot := clampf(float(d.get("protection", 1.0)), 0.0, 1.0)
	var at_warp := float(ship("propulsion").get("warp", 0.0)) > 0.0
	set_bar("protection", prot, 1.0, UiStatus.OK if prot >= 0.999 else (UiStatus.CAUTION if not at_warp or prot >= 0.8 else UiStatus.ALARM), "%d%%" % int(round(prot * 100.0)))
	set_ro("mw", "%s %s" % [fmt(float(d.get("mw", 0.0))), unit()], UiStatus.INFO)
	set_ro("steer", "%.1f DEG" % float(d.get("steer_deg", 0.0)), UiStatus.INFO)
	var su := int(d.get("saucer_units_on", 0))
	set_seg("saucer", su, 4, UiStatus.OK if su > 0 else UiStatus.OFF)
	set_ro("warp", "%.1f" % float(ship("propulsion").get("warp", 0.0)), UiStatus.INFO)
	set_ro("mode", str(d.get("sensor_mode", "narrow")), UiStatus.INFO)
	var blind: bool = d.get("blind", false)
	set_ro("blind", "BLIND" if blind else "CLEAR", UiStatus.ALARM if blind else UiStatus.OK)
	var sens: Dictionary = d.get("sensors", {})
	for s in SENSORS:
		var e: Dictionary = sens.get(s, {})
		var q := float(e.get("quality", 0.0))
		var usable: bool = e.get("usable", false)
		set_bar("sensor_" + s, q, 1.0, UiStatus.OK if usable else UiStatus.ALARM, ("%d%%" % int(round(q * 100.0))) if usable else "BLIND")
	var t := ship("tractor")
	for e in EMITTERS:
		var em: Dictionary = t.get("emitters", {}).get(e, {})
		set_ro("em_" + e, ("ON %s %s" % [fmt(float(em.get("mw", 0.0))), unit()]) if em.get("on", false) else "OFF", UiStatus.OK if em.get("on", false) else UiStatus.OFF)
	var held: bool = t.get("held", false)
	set_ro("held", "HOLDING" if held else "NONE", UiStatus.CAUTION if held else UiStatus.INFO)
	set_ro("range", "%.0f KM" % float(t.get("range_km", 0.0)), UiStatus.INFO)
	var mass := float(t.get("mass_t", 0.0))
	var cap := float(t.get("capacity_t", 0.0))
	set_ro("capacity", "%.0f / %.0f T" % [mass, cap], UiStatus.ALARM if mass > cap else UiStatus.INFO)
	set_ro("tdraw", "%s %s" % [fmt(float(t.get("draw_mw", 0.0))), unit()], UiStatus.INFO)
	var r := ship("rcs")
	var q := int(r.get("quads_on", 0))
	set_seg("quads", q, 6, UiStatus.OK if q > 0 else UiStatus.OFF)
	set_ro("thrust", "%.0f N" % float(r.get("thrust_n", 0.0)), UiStatus.INFO)
	set_ro("rfuel", "%.1f M3" % float(r.get("fuel_m3", 0.0)), UiStatus.INFO)
	set_ro("ractive", "ACTIVE" if r.get("active", false) else "OFF", UiStatus.OK if r.get("active", false) else UiStatus.OFF)

extends PanelBase
## Environment panel (ADR 0003 section 4): life support, atmosphere, gravity, reserve times, shelters and the
## three fire zones. Reads `ship.environment` (and `.fire`) and the ids of its map entry. Writes only through
## the commands of the note; venting a zone needs a second press.

const ZONES := ["saucer", "engineering", "nacelles"]
const LIMIT_MIN := 0.5   # ADR 0003 section 3: env_limit_set 0.5..1


func _group_defs() -> Array:
	return [
		["LIFE SUPPORT", ["life_support", "env_"]],
		["GRAVITY", ["gravity"]],
		["SHELTERS", ["shelters", "contingency"]],
		["FIRE ZONES", ["fire_zone"]],
	]


func _env() -> Dictionary:
	return ship("environment")


func _zone(z: String) -> Dictionary:
	var f: Variant = _env().get("fire", {}).get(z, {})
	return f if typeof(f) == TYPE_DICTIONARY else {}


func _sheltering() -> bool:
	var e := _env()
	return bool(e.get("evacuating", false)) or bool(e.get("evacuated", false))


func _build_controls() -> void:
	begin_group("Life support")
	for s in ["a", "b"]:
		var sys: String = s
		add_button("system_" + sys, "SYSTEM " + sys.to_upper(), func() -> void: send_ctl("system_" + sys, {"type": "env_system_set", "value": sys}), UiStatus.INFO)
	add_button("reserve", "RESERVE", func() -> void: send_ctl("reserve", {"type": "env_reserve_set", "value": not _env().get("reserve_on", false)}))
	var lim := add_slider("limit", "Supply limit", LIMIT_MIN, 1.0, 0.05, func(v: float) -> Dictionary: return {"type": "env_limit_set", "value": snappedf(v, 0.05)}, 100.0, 0, "%", group_box())
	lim.set_value_no_signal(1.0)
	group_box().move_child(_ctl_parent, -1)
	begin_group("Shelters")
	# While an evacuation runs or is complete the same button cancels it; it never sends a second start order.
	add_button("shelter", "SHELTER ORDER", func() -> void: send_ctl("shelter", {"type": "shelter_order", "value": not _sheltering()}), UiStatus.CAUTION)
	for z in ZONES:
		var zone: String = z
		begin_group("Fire zone " + zone)
		add_button("contain_" + zone, "CONTAIN " + zone.to_upper(), func() -> void: send_ctl("contain_" + zone, {"type": "fire_contain", "zone": zone}))
		add_button("isolate_" + zone, "ISOLATE " + zone.to_upper(), func() -> void: send_ctl("isolate_" + zone, {"type": "fire_isolate", "zone": zone, "value": not _zone(zone).get("isolated", false)}), UiStatus.INFO)
		add_confirm_button("vent_" + zone, "VENT " + zone.to_upper(), func() -> Dictionary: return {"type": "fire_vent", "zone": zone, "co_order": true})


func _build_extra(c: VBoxContainer) -> void:
	add_heading(c, "Atmosphere")
	add_ro(c, "class", "Class")
	add_ro(c, "kpa", "Pressure")
	add_ro(c, "temp", "Temperature")
	add_ro(c, "o2", "Oxygen")
	add_bar(c, "quality", "Air quality")
	add_bar(c, "support", "Life support")
	add_ro(c, "system", "Active system")
	add_ro(c, "cycle", "Cycle left")
	add_ro(c, "reserve", "Reserve")
	add_ro(c, "evac", "Shelters")
	add_heading(c, "Gravity")
	add_ro(c, "g_saucer", "Gravity saucer")
	add_ro(c, "g_battle", "Gravity battle")
	add_ro(c, "g_sync", "Gravity sync")
	add_ro(c, "g_left", "Gravity time left")
	add_heading(c, "Fire zones")
	for z in ZONES:
		add_bar(c, "fire_" + z, "Fire " + z)
		add_ro(c, "fire_state_" + z, "Zone " + z)


func _update_controls(_snap_data: Dictionary) -> void:
	var e := _env()
	var act := str(e.get("active_system", "a"))
	for s in ["a", "b"]:
		set_button("system_" + s, "SYSTEM " + s.to_upper(), "ACTIVE" if s == act else "", UiStatus.OK if s == act else UiStatus.INFO)
	set_toggle("reserve", "RESERVE", e.get("reserve_on", false), UiStatus.CAUTION)
	var evacuating: bool = e.get("evacuating", false)
	if _sheltering():
		set_button("shelter", "CANCEL SHELTER", "EVACUATING" if evacuating and not e.get("evacuated", false) else "EVACUATED", UiStatus.ALARM)
	else:
		set_button("shelter", "SHELTER ORDER", "OFF", UiStatus.OFF)
	sync_slider("limit", float(ship("modes").get("env_limit", 1.0)))
	for z in ZONES:
		var f := _zone(z)
		set_button("contain_" + z, "CONTAIN " + z.to_upper(), "HELD" if f.get("contained", false) else "", UiStatus.OK if f.get("contained", false) else UiStatus.INFO)
		set_toggle("isolate_" + z, "ISOLATE " + z.to_upper(), f.get("isolated", false), UiStatus.CAUTION)
		set_button("vent_" + z, "VENT " + z.to_upper(), "VENTED" if f.get("vented", false) else "", UiStatus.OFF if f.get("vented", false) else UiStatus.CAUTION)


func _hours(h: float) -> String:
	return "%.1f H" % h


func _update_extra(_snap_data: Dictionary) -> void:
	var e := _env()
	set_ro("class", str(e.get("class", "")), UiStatus.INFO)
	var kpa := float(e.get("kpa", 0.0))
	set_ro("kpa", "%.1f KPA" % kpa, UiStatus.OK if kpa >= 80.0 else (UiStatus.CAUTION if kpa >= 60.0 else UiStatus.ALARM))
	set_ro("temp", "%.1f C" % float(e.get("temp_c", 0.0)), UiStatus.INFO)
	var o2 := float(e.get("o2_pct", 0.0))
	set_ro("o2", "%.1f %%" % o2, UiStatus.OK if o2 >= 19.0 else (UiStatus.CAUTION if o2 >= 16.0 else UiStatus.ALARM))
	var q := float(e.get("quality", 0.0))
	set_bar("quality", q, 1.0, frac_level(q, 0.75, 0.4), "%d%%" % int(round(q * 100.0)))
	var sp := float(e.get("support_pct", 0.0))
	set_bar("support", sp, 100.0, frac_level(sp / 100.0, 0.75, 0.4), "%d%%" % int(round(sp)))
	set_ro("system", str(e.get("active_system", "")), UiStatus.INFO)
	set_ro("cycle", _hours(float(e.get("cycle_h_left", 0.0))), UiStatus.INFO)
	var res: bool = e.get("reserve_on", false)
	set_ro("reserve", ("ON " + _hours(float(e.get("reserve_h_left", 0.0)))) if res else ("OFF " + _hours(float(e.get("reserve_h_left", 0.0))) + " HELD"), UiStatus.CAUTION if res else UiStatus.INFO)
	var evac: bool = e.get("evacuated", false)
	set_ro("evac", ("EVACUATED " + _hours(float(e.get("shelter_h_left", 0.0)))) if evac else "STANDBY", UiStatus.ALARM if evac else UiStatus.OK)
	var g: Dictionary = e.get("gravity_g", {})
	set_ro("g_saucer", "%.2f G" % float(g.get("saucer", 0.0)), UiStatus.INFO)
	set_ro("g_battle", "%.2f G" % float(g.get("battle", 0.0)), UiStatus.INFO)
	var sync: bool = e.get("gravity_sync", true)
	set_ro("g_sync", "SYNCED" if sync else "SPLIT", UiStatus.OK if sync else UiStatus.CAUTION)
	set_ro("g_left", _hours(float(e.get("gravity_h_left", 0.0))), UiStatus.INFO)
	for z in ZONES:
		var f := _zone(z)
		var lvl := float(f.get("level", 0.0))
		set_bar("fire_" + z, lvl, 1.0, UiStatus.OK if lvl <= 0.0 else (UiStatus.CAUTION if lvl < 0.5 else UiStatus.ALARM), ("FIRE %d%%" % int(round(lvl * 100.0))) if lvl > 0.0 else "CLEAR")
		var tags: Array = []
		for k in ["contained", "isolated", "vented"]:
			if f.get(k, false):
				tags.append(k.to_upper())
		set_ro("fire_state_" + z, " ".join(PackedStringArray(tags)) if not tags.is_empty() else "OPEN", UiStatus.CAUTION if f.get("vented", false) else UiStatus.INFO)

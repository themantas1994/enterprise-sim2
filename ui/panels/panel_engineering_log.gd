extends PanelBase
## Engineering log (ADR 0003 section 4): bridge orders and event history, scenario objectives, alert and mode.
## Reads `ship.log`, `ship.events`, `ship.scenario`, `ship.modes`, `ship.alert`, `ship.destroyed_reason`.
## Writes only set_alert, set_mode and dock_set.

const MODES := ["cruise", "yellow_alert", "red_alert", "reduced_power", "external_support", "separated_flight"]
const ALERTS := ["green", "yellow", "red"]
const SHOWN := 30   # newest log lines on screen

var _lines: VBoxContainer
var _objectives: VBoxContainer
var _faults: VBoxContainer
var _fault_sig := ""
var _log_sig := ""
var _obj_sig := ""


func _group_defs() -> Array:
	return []


func _build_controls() -> void:
	begin_group("Alert")
	for a in ALERTS:
		var al: String = a
		add_button("alert_" + al, al.to_upper() + " ALERT", func() -> void: send_ctl("alert_" + al, {"type": "set_alert", "value": al}), UiStatus.INFO)
	begin_group("Mode")
	for m in MODES:
		var mode: String = m
		add_button("mode_" + mode, "MODE " + UiStatus.pretty(mode), func() -> void: send_ctl("mode_" + mode, {"type": "set_mode", "value": mode}), UiStatus.INFO)
	begin_group("Hard dock")
	add_button("dock", "DOCK", func() -> void: send_ctl("dock", {"type": "dock_set", "value": true}), UiStatus.INFO)
	add_button("undock", "UNDOCK", func() -> void: send_ctl("undock", {"type": "dock_set", "value": false}), UiStatus.INFO)


func _build_extra(c: VBoxContainer) -> void:
	add_ro(c, "alert", "Alert")
	add_ro(c, "mode", "Mode")
	add_ro(c, "docked", "Hard dock")
	add_ro(c, "load", "Load vs cruise")
	add_ro(c, "restricted", "Restricted systems")
	add_ro(c, "limit", "Environment limit")
	add_ro(c, "destroyed", "Ship")
	add_ro(c, "scenario", "Scenario")
	add_ro(c, "events", "Events this tick")
	add_heading(c, "Free play")
	add_ro(c, "fp_state", "Free play")
	add_ro(c, "fp_time", "Elapsed")
	add_ro(c, "fp_seed", "Seed")
	add_ro(c, "fp_counts", "Faults")
	add_ro(c, "fp_next", "Next fault")
	add_ro(c, "fp_warning", "Last warning")
	_faults = VBoxContainer.new()
	c.add_child(_faults)
	add_heading(c, "Objectives")
	_objectives = VBoxContainer.new()
	c.add_child(_objectives)
	add_heading(c, "Log, newest first")
	_lines = VBoxContainer.new()
	c.add_child(_lines)


func _update_controls(_snap_data: Dictionary) -> void:
	var mode := str(ship("modes").get("mode", ""))
	var alert := str(_snap().get("ship", {}).get("alert", "green"))
	for m in MODES:
		set_button("mode_" + m, "MODE " + UiStatus.pretty(m), "CURRENT" if m == mode else "", UiStatus.OK if m == mode else UiStatus.INFO)
	for a in ALERTS:
		set_button("alert_" + a, a.to_upper() + " ALERT", "CURRENT" if a == alert else "", UiStatus.OK if a == alert else UiStatus.INFO)


func _update_extra(snap: Dictionary) -> void:
	var sh: Dictionary = snap.get("ship", {})
	var alert := str(sh.get("alert", "green"))
	set_ro("alert", alert, UiStatus.OK if alert == "green" else (UiStatus.CAUTION if alert == "yellow" else UiStatus.ALARM))
	var md := ship("modes")
	set_ro("mode", str(md.get("mode", "")), UiStatus.INFO)
	set_ro("docked", "DOCKED" if md.get("docked", false) else "FREE", UiStatus.OK if md.get("docked", false) else UiStatus.INFO)
	var pct := float(md.get("load_pct_cruise", 0.0))
	set_ro("load", "%.0f %%%s" % [pct, " REDUCED ADVISED" if md.get("reduced_advised", false) else ""], UiStatus.CAUTION if md.get("reduced_advised", false) else UiStatus.INFO)
	var rs: Array = md.get("restricted", [])
	set_ro("restricted", ", ".join(PackedStringArray(rs)) if not rs.is_empty() else "NONE", UiStatus.CAUTION if not rs.is_empty() else UiStatus.OK)
	set_ro("limit", "%d %%" % int(round(float(md.get("env_limit", 1.0)) * 100.0)), UiStatus.INFO)
	var why := str(sh.get("destroyed_reason", ""))
	set_ro("destroyed", ("DESTROYED: " + why) if sh.get("destroyed", false) or why != "" else "INTACT", UiStatus.ALARM if sh.get("destroyed", false) or why != "" else UiStatus.OK)
	var sc := ship("scenario")
	set_ro("scenario", ("%s %s" % [str(sc.get("title", "")), str(sc.get("status", ""))]) if not sc.is_empty() else "NONE", UiStatus.INFO)
	var evs: Array = sh.get("events", [])
	var kinds: Array = []
	for e: Dictionary in evs:
		kinds.append(str(e.get("type", "")))
	set_ro("events", ", ".join(PackedStringArray(kinds)) if not kinds.is_empty() else "NONE", UiStatus.INFO)
	_update_free_play(sh.get("freeplay", {}))
	_sync_objectives(sc.get("objectives", []))
	_sync_log(sh.get("log", []))


## ship.freeplay (ADR 0004 section 3): facts and the faults, newest last in the data, open ones first on screen.
func _update_free_play(fp: Variant) -> void:
	var d: Dictionary = fp if typeof(fp) == TYPE_DICTIONARY else {}
	var on: bool = d.get("active", false) == true
	var facts: Dictionary = d.get("facts", {})
	set_ro("fp_state", "ACTIVE" if on else "OFF", UiStatus.OK if on else UiStatus.OFF)
	set_ro("fp_time", UiStatus.clock(float(facts.get("elapsed_ticks", 0))) if on else "-", UiStatus.INFO)
	set_ro("fp_seed", str(int(d.get("seed", 0))) if on else "-", UiStatus.INFO)
	set_ro("fp_counts", "%d RAISED, %d RESOLVED" % [int(d.get("faults_raised", 0)), int(facts.get("resolved", 0))] if on else "-", UiStatus.INFO)
	var nxt := int(d.get("next_fault_ticks", -1))
	set_ro("fp_next", UiStatus.clock(float(nxt)) if on and nxt >= 0 else ("FAULT OPEN" if on else "-"), UiStatus.INFO)
	var warn := str(facts.get("last_warning", ""))
	set_ro("fp_warning", warn if warn != "" else "NONE", UiStatus.CAUTION if warn != "" and on else UiStatus.INFO)
	var rows: Array = []
	for f: Variant in d.get("active_faults", []):
		if typeof(f) == TYPE_DICTIONARY:
			rows.append(f)
	rows.reverse()
	var sig := str(rows)
	if sig == _fault_sig:
		return
	_fault_sig = sig
	for child in _faults.get_children():
		_faults.remove_child(child)
		child.queue_free()
	for f: Dictionary in rows:
		var resolved: bool = f.get("resolved", false)
		var raised := int(f.get("raised_tick", -1)) >= 0
		var state := "RESOLVED" if resolved else ("ACTIVE" if raised else "WARNED")
		var r := kit.readout("%s %s" % [str(f.get("id", "")), state], "%s %s" % [UiStatus.pretty(str(f.get("family", ""))), UiStatus.pretty(str(f.get("target", "")))])
		r.set_pair("%s %s" % [str(f.get("id", "")), state], "%s %s" % [UiStatus.pretty(str(f.get("family", ""))), UiStatus.pretty(str(f.get("target", "")))], UiStatus.OK if resolved else (UiStatus.ALARM if raised else UiStatus.CAUTION))
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_faults.add_child(r)


func _sync_objectives(objs: Array) -> void:
	var sig := str(objs)
	if sig == _obj_sig:
		return
	_obj_sig = sig
	for child in _objectives.get_children():
		_objectives.remove_child(child)
		child.queue_free()
	for o: Dictionary in objs:
		var r := kit.readout("DONE" if o.get("done", false) else "OPEN", str(o.get("text", "")))
		r.set_pair("DONE" if o.get("done", false) else "OPEN", str(o.get("text", "")), UiStatus.OK if o.get("done", false) else UiStatus.OFF)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_objectives.add_child(r)


func _sync_log(log: Array) -> void:
	var sig := "%d|%s" % [log.size(), str(log.back()) if not log.is_empty() else ""]
	if sig == _log_sig:
		return
	_log_sig = sig
	for child in _lines.get_children():
		_lines.remove_child(child)
		child.queue_free()
	var n := mini(SHOWN, log.size())
	for i in n:
		var e: Dictionary = log[log.size() - 1 - i]
		var kind := str(e.get("kind", ""))
		var r := kit.readout("T%d %s" % [int(e.get("tick", 0)), kind], str(e.get("text", "")))
		var bad := kind.contains("reject") or kind.contains("fail") or kind.contains("alarm")
		r.set_pair("T%d %s" % [int(e.get("tick", 0)), kind], str(e.get("text", "")), UiStatus.CAUTION if bad else UiStatus.INFO)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_lines.add_child(r)

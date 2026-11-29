extends PanelBase
## Computer panel (ADR 0003 section 4): core load and status, failover, the diagnostics level runner, the repair
## queue and the separation controls (Battle Bridge crew, start, abort, rejoin). Reads `ship.computer`,
## `ship.damage_control`, `ship.separation` and the ids of its map entry. Writes only through the commands of the note.

const CORES := ["p1", "p2", "e1"]
const LEVELS := [1, 2, 3, 4, 5]

var _queue: VBoxContainer
var _diag_target := ""


func _group_defs() -> Array:
	return [
		["CORES", ["computer_core"]],
		["BRIDGE", ["computer_bridge"]],
	]


func _local_state() -> Dictionary:
	return {"diag_target": _diag_target}


func _set_local_state(d: Dictionary) -> void:
	_diag_target = str(d.get("diag_target", _diag_target))


func diag_target() -> String:
	return _diag_target if _diag_target != "" else selected


func select(id: String) -> void:
	if ids.has(id):
		_diag_target = id
	super.select(id)


func _comp() -> Dictionary:
	return ship("computer")


func _sep() -> Dictionary:
	return ship("separation")


func _core_online(core: String) -> bool:
	return str(_comp().get("cores", {}).get(core, {}).get("state", "ok")) == "ok"


func _build_controls() -> void:
	begin_group("Computer cores")
	for c in CORES:
		var core: String = c
		add_guarded_button("core_" + core, "CORE " + core.to_upper(), func() -> Dictionary: return {"type": "computer_core_set", "target": core, "value": not _core_online(core)}, func() -> bool: return _core_online(core))
	begin_group("Diagnostics")
	for lv in LEVELS:
		var level: int = lv
		add_guarded_button("diag_%d" % level, "DIAGNOSTIC L%d" % level, func() -> Dictionary: return {"type": "diag_run", "level": level, "target": diag_target()}, func() -> bool: return level == 1)   # level 1 takes a consumer target out of service (ADR 0003)
	add_button("diag_cancel", "CANCEL DIAGNOSTIC", func() -> void: send_ctl("diag_cancel", {"type": "diag_cancel"}), UiStatus.CAUTION)
	begin_group("Separation")
	add_button("crew", "BATTLE BRIDGE CREW", func() -> void: send_ctl("crew", {"type": "sep_crew_battle_bridge", "value": not _sep().get("battle_crewed", false)}))
	add_confirm_button("sep_start", "SEPARATE", func() -> Dictionary: return {"type": "sep_start"})
	add_button("sep_abort", "ABORT SEPARATION", func() -> void: send_ctl("sep_abort", {"type": "sep_abort"}), UiStatus.CAUTION)
	add_button("rejoin", "REJOIN", func() -> void: send_ctl("rejoin", {"type": "sep_rejoin", "manual": false}), UiStatus.INFO)
	add_button("rejoin_manual", "REJOIN MANUAL", func() -> void: send_ctl("rejoin_manual", {"type": "sep_rejoin", "manual": true}), UiStatus.INFO)
	begin_group("Repair")
	add_button("assign", "ASSIGN TEAM", func() -> void: _assign_first())


func _teams() -> Array:
	var out: Array = []
	var t: Variant = ship("damage_control").get("teams", {})
	if typeof(t) == TYPE_DICTIONARY:
		out.assign(t.keys())
	return out


func _assign_first() -> void:
	var team := ""
	var teams: Dictionary = ship("damage_control").get("teams", {})
	for id: String in _teams():
		if str(teams[id].get("state", "idle")) == "idle":
			team = id
			break
	if team == "":
		_ctl_error("assign", "no team free")     # never pull a busy team off its job
		return
	send_ctl("assign", {"type": "assign_team", "team": team, "target": diag_target()})


func _set_target(id: String) -> void:
	_diag_target = id
	_update_controls(_snap())
	_update_extra(_snap())


func _build_extra(c: VBoxContainer) -> void:
	add_heading(c, "Computer cores")
	for k in CORES:
		add_bar(c, "load_" + k, "Core " + k)
		add_ro(c, "core_" + k, "Serving " + k)
	add_ro(c, "failover", "Failover")
	add_ro(c, "shed", "Secondary functions")
	add_ro(c, "bridge_main", "Main bridge")
	add_ro(c, "bridge_battle", "Battle bridge")
	add_heading(c, "Diagnostics")
	add_ro(c, "target", "Target")
	add_ro(c, "running", "Running")
	add_ro(c, "last", "Last run")
	add_heading(c, "Repair queue - press to select the target")
	_queue = VBoxContainer.new()
	c.add_child(_queue)
	add_heading(c, "Separation")
	add_ro(c, "sep_state", "State")
	add_seg(c, "latches", "Latches")
	add_ro(c, "pairs", "Failed pairs")
	add_ro(c, "umb", "Umbilicals")
	add_ro(c, "crewed", "Battle bridge crew")
	add_ro(c, "decay", "Warp decay")
	for s in ["saucer", "battle"]:
		add_bar(c, "side_" + s, "Supply " + s)


func _update_controls(_snap_data: Dictionary) -> void:
	var cores: Dictionary = _comp().get("cores", {})
	for k in CORES:
		var st := str(cores.get(k, {}).get("state", "ok"))
		set_button("core_" + k, "CORE " + k.to_upper(), st.to_upper(), UiStatus.OK if st == "ok" else (UiStatus.ALARM if st == "failed" else UiStatus.OFF))
	var running: Dictionary = _comp().get("diag", {}).get("running", {})
	set_button("diag_cancel", "CANCEL DIAGNOSTIC", "RUNNING" if not running.is_empty() else "", UiStatus.CAUTION)
	set_toggle("crew", "BATTLE BRIDGE CREW", _sep().get("battle_crewed", false))


func _update_extra(_snap_data: Dictionary) -> void:
	var cm := _comp()
	var cores: Dictionary = cm.get("cores", {})
	for k in CORES:
		var e: Dictionary = cores.get(k, {})
		var st := str(e.get("state", "ok"))
		var load_pct := float(e.get("load_pct", 0.0))
		set_bar("load_" + k, load_pct, 100.0, (UiStatus.OK if load_pct < 80.0 else UiStatus.CAUTION) if st == "ok" else UiStatus.ALARM, ("%d%%" % int(round(load_pct))) if st == "ok" else st.to_upper())
		set_ro("core_" + k, str(e.get("serving", "")) if st == "ok" else st.to_upper(), UiStatus.INFO if st == "ok" else UiStatus.ALARM)
	var fo := float(cm.get("failover_s", 0.0))
	set_ro("failover", "%.1f S" % fo, UiStatus.CAUTION if fo > 0.0 else UiStatus.OK)
	var shed: bool = cm.get("secondary_shed", false)
	set_ro("shed", "SHED" if shed else "NORMAL", UiStatus.CAUTION if shed else UiStatus.OK)
	set_ro("bridge_main", "OK" if cm.get("bridge_main_ok", true) else "DOWN", UiStatus.OK if cm.get("bridge_main_ok", true) else UiStatus.ALARM)
	set_ro("bridge_battle", "OK" if cm.get("bridge_battle_ok", true) else "DOWN", UiStatus.OK if cm.get("bridge_battle_ok", true) else UiStatus.ALARM)
	set_ro("target", UiStatus.pretty(diag_target()), UiStatus.INFO)
	var diag: Dictionary = cm.get("diag", {})
	var run: Dictionary = diag.get("running", {})
	set_ro("running", ("L%d %s %ds" % [int(run.get("level", 0)), str(run.get("target", "")), int(ceil(float(run.get("left_s", 0.0))))]) if not run.is_empty() else "IDLE", UiStatus.CAUTION if not run.is_empty() else UiStatus.INFO)
	var last: Dictionary = diag.get("last", {})
	var found: Array = last.get("found", [])
	set_ro("last", ("L%d %s: %d FOUND" % [int(last.get("level", 0)), str(last.get("target", "")), found.size()]) if not last.is_empty() else "NONE", UiStatus.CAUTION if not found.is_empty() else UiStatus.INFO)
	var rows: Array = []
	var queued: Array = []
	for entry: Dictionary in ship("damage_control").get("queue", []):
		queued.append(str(entry.get("id", "")))
	for qid in diag.get("queue_ids", []):
		if not queued.has(str(qid)):
			queued.append(str(qid))
	for id: String in queued:
		rows.append({"id": id, "caption": "TARGET " + UiStatus.pretty(id), "sub": "SELECTED" if id == diag_target() else "", "level": UiStatus.OK if id == diag_target() else UiStatus.INFO})
	sync_rows(_queue, rows, _set_target)
	var sp := _sep()
	set_ro("sep_state", str(sp.get("state", "docked")), UiStatus.INFO if str(sp.get("state", "docked")) in ["docked", "separated"] else UiStatus.CAUTION)
	var latches := int(sp.get("latches", 0))
	set_seg("latches", latches, 18, UiStatus.OK if int(sp.get("failed_pairs", 0)) == 0 else UiStatus.CAUTION)
	set_ro("pairs", "%d / 9" % int(sp.get("failed_pairs", 0)), UiStatus.OK if int(sp.get("failed_pairs", 0)) == 0 else UiStatus.ALARM)
	set_ro("umb", "SAFE" if sp.get("umbilicals_safe", false) else "NOT SAFE", UiStatus.OK if sp.get("umbilicals_safe", false) else UiStatus.CAUTION)
	set_ro("crewed", yes_no(sp.get("battle_crewed", false)), UiStatus.OK if sp.get("battle_crewed", false) else UiStatus.INFO)
	var dec := float(sp.get("warp_decay_s", 0.0))
	set_ro("decay", "%.0f S" % dec, UiStatus.CAUTION if dec > 0.0 else UiStatus.OK)
	var sides: Dictionary = sp.get("sides", {})
	for s in ["saucer", "battle"]:
		var side: Dictionary = sides.get(s, {})
		var ratio := float(side.get("ratio", 0.0))
		set_bar("side_" + s, ratio, 1.0, frac_level(ratio, 0.8, 0.5), "%d%%" % int(round(ratio * 100.0)))

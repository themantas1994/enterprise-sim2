extends PanelBase
## Weapons panel (ADR 0003 section 4): phaser feed and standby, the three torpedo launchers and the
## auto-destruct sequence. Reads `ship.weapons`, `ship.separation`, `ship.modes` and the ids of its map entry.
## Writes only through the commands of the note; auto-destruct start and confirm need a second press.

const LAUNCHERS := ["fwd", "aft", "saucer"]
const STANDBY := ["cold", "partial", "full"]
const AUTHORITIES := ["captain", "xo", "ops"]
const OFFICER_NAME := {"captain": "CAPTAIN PRESENT", "xo": "FIRST OFFICER PRESENT", "ops": "OPS MANAGER PRESENT"}
const SECONDS_MIN := 10.0   # ADR 0003 section 3: autodestruct_start seconds 10..3600
const SECONDS_MAX := 3600.0

var _by := "captain"
var _strip: AnimStrip


func _group_defs() -> Array:
	return [
		["PHASERS", ["phaser"]],
		["TORPEDOES", ["torpedo"]],
		["POWER", ["eps_sub_weapons"]],
	]


func _collapse_numbered() -> bool:
	return true


## Officers who can act, from weapons.autodestruct.auth.unavailable (sim: officer_available).
func _available(who: String) -> bool:
	var un: Variant = _ad().get("auth", {}).get("unavailable", [])
	return not (un is Array and (un as Array).has(who))


func _can_start(a: String) -> bool:
	return a == "captain" or (a == "xo" and not _available("captain")) or (a == "ops" and not _available("captain") and not _available("xo"))


func _can_confirm(a: String, started_by: String) -> bool:
	if a == started_by:
		return false
	if a == "ops":
		return not _available("xo") or started_by == "xo"
	if a == "captain":
		return started_by == "ops"
	return true


## The operations manager aborts only while both captain and first officer are unavailable (D-DEST-003).
func _can_abort(a: String) -> bool:
	return a != "ops" or (not _available("captain") and not _available("xo"))


## The officer a step is sent as: the selected authority when the sim accepts it for that step, else the first
## available officer who may do it (so the second step of a sequence does not need a manual switch).
func acting(step: String) -> String:
	var started_by := str(_ad().get("auth", {}).get("started_by", ""))
	var order: Array[String] = [_by]
	for a in AUTHORITIES:
		if not order.has(a):
			order.append(a)
	for a in order:
		if not _available(a):
			continue
		match step:
			"start":
				if _can_start(a):
					return a
			"confirm":
				if _can_confirm(a, started_by):
					return a
			"abort":
				if _can_abort(a):
					return a
	return _by


## The authorities the sim accepts now for the step the sequence is at (weapons_system.gd, D-DEST-001 to 003):
## idle or aborted: who may start; started: who may confirm or abort; counting: who may abort.
## An unavailable officer never acts.
func allowed_authorities() -> Array[String]:
	var ad := _ad()
	var state := str(ad.get("state", "idle"))
	var started_by := str(ad.get("auth", {}).get("started_by", ""))
	var out: Array[String] = []
	for a in AUTHORITIES:
		if not _available(a):
			continue
		var ok := false
		match state:
			"idle", "aborted":
				ok = _can_start(a)
			"started":
				ok = _can_confirm(a, started_by) or _can_abort(a)
			"counting", "confirmed":
				ok = _can_abort(a)
		if ok:
			out.append(a)
	return out


func _local_state() -> Dictionary:
	var d := {"by": _by}
	if _strip != null:
		d.merge(_strip.state())     # Phase 9 A8: the weapons strip stays collapsed or open across a rebuild
	return d


func _set_local_state(d: Dictionary) -> void:
	_by = str(d.get("by", _by))
	if _strip != null:
		_strip.restore(d)


func by() -> String:
	return _by


func _set_by(who: String) -> void:
	_by = who
	_update_controls(_snap())


func _build_controls() -> void:
	begin_group("Phasers")
	for s in STANDBY:
		var st: String = s
		add_button("standby_" + st, "PHASERS " + st.to_upper(), func() -> void: send_ctl("standby_" + st, {"type": "phaser_standby_set", "value": st}), UiStatus.INFO)
	begin_group("Torpedoes")
	add_value_slider("count", "Torpedoes to load", 1.0, 10.0, 1.0, 1.0, 0, "", group_box())
	for l in LAUNCHERS:
		var la: String = l
		add_button("load_" + la, "LOAD " + la.to_upper(), func() -> void: send_ctl("load_" + la, {"type": "torpedo_load", "launcher": la, "count": int(val("count"))}))
		add_button("prime_" + la, "PRIME " + la.to_upper(), func() -> void: send_ctl("prime_" + la, {"type": "torpedo_prime", "launcher": la}), UiStatus.CAUTION)
		add_confirm_button("fire_" + la, "FIRE " + la.to_upper(), func() -> Dictionary: return {"type": "torpedo_fire", "launcher": la})
	begin_group("Auto-destruct")
	add_value_slider("seconds", "Auto-destruct delay", SECONDS_MIN, SECONDS_MAX, 10.0, 60.0, 0, " s", group_box())
	for a in AUTHORITIES:
		var au: String = a
		add_button("by_" + au, "AUTHORITY " + au.to_upper(), func() -> void: _set_by(au), UiStatus.INFO)
	begin_group("Officers present (fallback authority)")
	for o in AUTHORITIES:
		var of: String = o
		add_button("avail_" + of, OFFICER_NAME[of], func() -> void: send_ctl("avail_" + of, {"type": "officer_available", "officer": of, "value": not _available(of)}), UiStatus.INFO)
	begin_group("Auto-destruct sequence")
	add_confirm_button("ad_start", "START DESTRUCT", func() -> Dictionary: return {"type": "autodestruct_start", "by": acting("start"), "seconds": int(val("seconds"))})
	add_confirm_button("ad_confirm", "2ND AUTHORITY", func() -> Dictionary: return {"type": "autodestruct_confirm", "by": acting("confirm")})
	add_button("ad_abort", "ABORT DESTRUCT", func() -> void: send_ctl("ad_abort", {"type": "autodestruct_abort", "by": acting("abort")}), UiStatus.CAUTION)


func _build_extra(c: VBoxContainer) -> void:
	_strip = AnimStrip.new()
	_strip.setup(kit, "weapons_view", "WEAPONS VIEW", WeaponsView.new(), self, host)
	c.add_child(_strip)
	add_heading(c, "Phasers")
	add_ro(c, "standby", "Standby")
	add_seg(c, "arrays", "Arrays")
	add_ro(c, "pmw", "Draw")
	add_bar(c, "charge", "Charge")
	add_heading(c, "Torpedoes")
	add_ro(c, "stock", "Stock")
	for l in LAUNCHERS:
		add_seg(c, "tube_" + l, "Launcher " + l)
		add_ro(c, "state_" + l, "State " + l)
	add_heading(c, "Auto-destruct")
	add_ro(c, "ad", "Sequence")
	add_ro(c, "by", "Authority")
	add_ro(c, "sep", "Separation")
	add_ro(c, "mode", "Mode")


func _update_controls(_snap_data: Dictionary) -> void:
	var st := str(ship("weapons").get("phasers", {}).get("standby", "cold"))
	for s in STANDBY:
		set_button("standby_" + s, "PHASERS " + s.to_upper(), "SET" if s == st else "", UiStatus.OK if s == st else UiStatus.INFO)
	var allowed := allowed_authorities()
	if not allowed.is_empty() and not allowed.has(_by):
		_by = allowed[0]
	for a in AUTHORITIES:
		set_button("by_" + a, "AUTHORITY " + a.to_upper(), "SELECTED" if a == _by else "", UiStatus.OK if a == _by else UiStatus.INFO)
		var ab: PanelButton = _ctl.get("by_" + a)
		if ab != null:
			ab.visible = allowed.has(a)
		set_toggle("avail_" + a, str(OFFICER_NAME[a]), _available(a))
	var tubes: Dictionary = ship("weapons").get("torpedoes", {})
	for l in LAUNCHERS:
		var t: Dictionary = tubes.get(l, {})
		set_button("prime_" + l, "PRIME " + l.to_upper(), "PRIMED" if t.get("primed", false) else "", UiStatus.OK if t.get("primed", false) else UiStatus.CAUTION)
		set_button("fire_" + l, "FIRE " + l.to_upper(), "ARMED" if t.get("armed", false) else "", UiStatus.ALARM)
	var ad := _ad()
	var live := str(ad.get("state", "idle")) in ["started", "confirmed", "counting"]
	set_button("ad_abort", "ABORT DESTRUCT", "LIVE" if live else "", UiStatus.ALARM if live else UiStatus.CAUTION)


func _ad() -> Dictionary:
	var a: Variant = ship("weapons").get("autodestruct", {})
	return a if typeof(a) == TYPE_DICTIONARY else {}


func _update_extra(_snap_data: Dictionary) -> void:
	var p: Dictionary = ship("weapons").get("phasers", {})
	set_ro("standby", str(p.get("standby", "cold")), UiStatus.INFO)
	var arrays := int(p.get("arrays_on", 0))
	set_seg("arrays", arrays, 12, UiStatus.OK if arrays > 0 else UiStatus.OFF)
	set_ro("pmw", "%s %s" % [fmt(float(p.get("mw", 0.0))), unit()], UiStatus.INFO)
	var ch := float(p.get("charge", 0.0))
	set_bar("charge", ch, 1.0, UiStatus.INFO, "%d%%" % int(round(ch * 100.0)))
	var tubes: Dictionary = ship("weapons").get("torpedoes", {})
	set_ro("stock", "%d / 275" % int(tubes.get("stock", 0)), UiStatus.OK if int(tubes.get("stock", 0)) > 0 else UiStatus.ALARM)
	for l in LAUNCHERS:
		var t: Dictionary = tubes.get(l, {})
		var loaded := int(t.get("loaded", 0))
		var usable: bool = t.get("usable", false)
		set_seg("tube_" + l, loaded, 10, UiStatus.OK if usable else UiStatus.OFF)
		var txt := "CLOSED" if not usable else ("ARMED" if t.get("armed", false) else ("PRIMED" if t.get("primed", false) else "READY"))
		if float(t.get("reload_s", 0.0)) > 0.0:
			txt += " RELOAD %ds" % int(ceil(float(t["reload_s"])))
		set_ro("state_" + l, txt, UiStatus.CAUTION if t.get("armed", false) else (UiStatus.OFF if not usable else UiStatus.INFO))
	var ad := _ad()
	var state := str(ad.get("state", "idle"))
	var left := float(ad.get("left_s", 0.0))
	var txt2 := state.to_upper()
	if state in ["started", "confirmed", "counting"]:
		txt2 += " T-%02d:%02d %s" % [int(left) / 60, int(left) % 60, str(ad.get("kind", "")).to_upper()]
	set_ro("ad", txt2, UiStatus.ALARM if state in ["counting", "done"] else (UiStatus.CAUTION if state in ["started", "confirmed"] else UiStatus.INFO))
	set_ro("by", _by, UiStatus.INFO)
	set_ro("sep", str(ship("separation").get("state", "docked")), UiStatus.INFO)
	set_ro("mode", str(ship("modes").get("mode", "")), UiStatus.INFO)

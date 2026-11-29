class_name SaveLoadScreen
extends ScreenBase
## Save and load: a slot name field and SAVE, then one row per slot in user://saves with its game tick and file
## time, LOAD and DELETE. Overwriting, loading and deleting need a second press (one armed action at a time).
## A damaged file shows an error message and leaves the running game untouched.

var _name: LineEdit
var _msg: Label
var _list: VBoxContainer
var _armed := ""
var _msg_text := ""
var _msg_error := false
var _sig := ""


func _init() -> void:
	screen_title = "SAVE AND LOAD"


func _build_body() -> void:
	col.add_child(kit.caption("Slot name"))
	var r := row()
	_name = LineEdit.new()
	_name.name = "slot_name"
	_name.text = "slot1"
	_name.max_length = SimHostNames.MAX
	_name.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.touch_min())
	_name.add_to_group("touch_target")
	_name.text_changed.connect(func(_t: String) -> void: _disarm())
	r.add_child(_name)
	var save := kit.button()
	save.name = "slot_save"
	save.custom_minimum_size = Vector2(UiScale.dp(160.0), UiScale.dp(56.0))
	save.set_caption("Save", "to this slot")
	save.pressed.connect(_press_save)
	r.add_child(save)
	_msg = message_label()
	col.add_child(kit.caption("Saved games"))
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", int(UiScale.dp(6.0)))
	col.add_child(_list)
	_refresh()


func _show(text: String, error: bool) -> void:
	_msg_text = text
	_msg_error = error
	_msg.text = text.to_upper()
	_msg.visible = text != ""
	_msg.add_theme_color_override("font_color", TngTokens.RED if error else TngTokens.PALE_BLUE)


func _disarm() -> void:
	if _armed != "":
		_armed = ""
		_refresh(true)


## First press arms (returns false), second press on the same key goes through (true).
func _confirm(key: String) -> bool:
	if _armed == key:
		_armed = ""
		return true
	_armed = key
	_refresh(true)
	return false


func slot_text() -> String:
	return _name.text.strip_edges()


func _press_save() -> void:
	var n := slot_text()
	if not SimHostNames.valid(n):
		_armed = ""
		_show("Slot name: 1 to %d letters, digits, - or _" % SimHostNames.MAX, true)
		_refresh(true)
		return
	var existing: String = host.resolve_slot(n)
	if existing != "" and not _confirm("save:" + existing.to_lower()):
		_show("Slot %s exists: press SAVE again to overwrite" % existing, false)
		return
	_armed = ""
	if host.save_slot(n):
		_show("Saved " + n, false)
	else:
		_show("Save failed: " + host.last_error, true)
	_refresh(true)


func _press_load(n: String) -> void:
	if not _confirm("load:" + n):
		_show("Press LOAD again: it replaces the running game", false)
		return
	if host.load_slot(n):
		_show("Loaded " + n, false)
	else:
		_show("Load failed: " + host.last_error, true)
	_refresh(true)


func _press_delete(n: String) -> void:
	if not _confirm("delete:" + n):
		_show("Press DELETE again to remove " + n, false)
		return
	if host.delete_slot(n):
		_show("Deleted " + n, false)
	else:
		_show("Delete failed: " + host.last_error, true)
	_refresh(true)


func _refresh(force: bool = false) -> void:
	if host == null or _list == null:
		return
	var names: Array[String] = host.slot_names()
	var sig := str(names) + _armed
	if sig == _sig and not force:
		return
	_sig = sig
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if names.is_empty():
		var none := kit.readout("Saves", "None yet")
		none.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list.add_child(none)
	for n in names:
		var info: Dictionary = host.slot_info(n)
		var box := HFlowContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("h_separation", int(UiScale.dp(8.0)))
		var ro := kit.readout(n, "")
		if info["ok"]:
			ro.set_pair(n, "T%d  %s  %s" % [int(info["tick"]), UiStatus.clock(float(info["tick"])), Time.get_datetime_string_from_unix_time(int(info["modified"]), true)], UiStatus.INFO)
		else:
			ro.set_pair(n, "Damaged file", UiStatus.ALARM)
		ro.name = "slot_info_" + n
		ro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ro.custom_minimum_size.x = UiScale.dp(260.0) * maxf(1.0, UiScale.text_factor())
		box.add_child(ro)
		var lb := kit.button()
		lb.name = "slot_load_" + n
		lb.custom_minimum_size = Vector2(UiScale.dp(140.0), UiScale.dp(52.0))
		lb.set_caption("Confirm load" if _armed == "load:" + n else "Load")
		lb.set_level(UiStatus.ALARM if _armed == "load:" + n else UiStatus.OK)
		lb.pressed.connect(func() -> void: _press_load(n))
		box.add_child(lb)
		var db := kit.button()
		db.name = "slot_delete_" + n
		db.custom_minimum_size = Vector2(UiScale.dp(140.0), UiScale.dp(52.0))
		db.set_caption("Confirm delete" if _armed == "delete:" + n else "Delete")
		db.set_level(UiStatus.ALARM if _armed == "delete:" + n else UiStatus.CAUTION)
		db.pressed.connect(func() -> void: _press_delete(n))
		box.add_child(db)
		_list.add_child(box)


func capture_state() -> Dictionary:
	var d := super.capture_state()
	d.merge({"armed": _armed, "name": _name.text, "msg": _msg_text, "msg_error": _msg_error})
	return d


func restore_state(d: Dictionary) -> void:
	_name.text = str(d.get("name", _name.text))
	_armed = str(d.get("armed", ""))
	_show(str(d.get("msg", "")), bool(d.get("msg_error", false)))
	_refresh(true)

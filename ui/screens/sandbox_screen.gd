class_name SandboxScreen
extends ScreenBase
## Phase 10 engineering sandbox: pick the starting configuration, the fault mode and a seed, start Free Play, inject faults by
## hand and reset the experiment. The choices live here (UI state); a running sandbox keeps its own configuration, mode and
## seed in the sim (snapshot ship.freeplay), so a reset repeats exactly what was started, also after a save and a load.
## Faults go through the player command `sandbox_fault`, the clock controls through the SandboxBar.

const CONFIRM_MS := 3000
const CONFIGS := [
	["cruise", "Normal cruise", "core online"],
	["cold_aux", "Cold ship", "auxiliary power"],
	["warp_ready", "Ready for warp", "core in warp mode"],
]
const MODES := [
	["seeded", "Seeded faults", "random, same seed same faults"],
	["quiet", "Quiet", "no faults"],
	["manual", "Manual", "you inject faults"],
]

var config := "cruise"
var mode := "seeded"
var seed_text := ""

var _cfg_buttons := {}
var _mode_buttons := {}
var _seed: LineEdit
var _start: PanelButton
var _info: Readout
var _faults_label: Label
var _inject_box: Control
var _conduit: OptionButton
var _result: Readout
var _confirm := {}            # key -> {button, caption, until_ms, action}
var _conduits: Array[String] = []
var _msg: Label


func _init() -> void:
	screen_title = "ENGINEERING SANDBOX"


func _build_body() -> void:
	var intro := Label.new()
	intro.text = "RUN THE SHIP YOUR WAY. CHOOSE HOW IT STARTS AND WHICH FAULTS CAN HAPPEN, THEN START FREE PLAY. USE THE CLOCK BAR TO PAUSE, STEP ONE TICK OR RUN AT 2X AND 4X."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_color_override("font_color", TngTokens.LAVENDER)
	col.add_child(intro)
	col.add_child(kit.caption("Starting configuration"))
	var r1 := row()
	for spec: Array in CONFIGS:
		_cfg_buttons[spec[0]] = _toggle(r1, "cfg_" + spec[0], spec[1], spec[2], func() -> void: _pick_config(spec[0]))
	col.add_child(kit.caption("Faults"))
	var r2 := row()
	for spec: Array in MODES:
		_mode_buttons[spec[0]] = _toggle(r2, "mode_" + spec[0], spec[1], spec[2], func() -> void: _pick_mode(spec[0]))
	var r3 := row()
	_seed = LineEdit.new()
	_seed.name = "sandbox_seed"
	_seed.placeholder_text = "SEED (OPTIONAL)"
	_seed.text = seed_text
	_seed.max_length = 12
	_seed.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_seed.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.touch_min())
	_seed.add_to_group("touch_target")
	r3.add_child(_seed)
	_start = kit.button()
	_start.name = "sandbox_start"
	_start.custom_minimum_size = Vector2(UiScale.dp(220.0), UiScale.dp(56.0))
	_start.pressed.connect(func() -> void: _on_start())
	r3.add_child(_start)
	_msg = Label.new()
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.add_theme_color_override("font_color", TngTokens.RED)
	_msg.visible = false
	col.add_child(_msg)
	_info = kit.readout("Running", "")
	col.add_child(_info)
	var box := VBoxContainer.new()
	box.name = "inject_box"
	box.add_theme_constant_override("separation", int(UiScale.dp(6.0)))
	_inject_box = box
	col.add_child(_inject_box)
	box.add_child(kit.caption("Introduce a fault"))
	for ch in SelectionDock.topology():
		_conduits.append(ch["id"])
	var rc := HFlowContainer.new()
	rc.add_theme_constant_override("h_separation", int(UiScale.dp(8.0)))
	box.add_child(rc)
	_conduit = OptionButton.new()
	_conduit.name = "sandbox_conduit"
	_conduit.custom_minimum_size = Vector2(UiScale.dp(260.0), UiScale.touch_min())
	_conduit.add_to_group("touch_target")
	for id in _conduits:
		_conduit.add_item(UiStatus.pretty(id).to_upper())
	rc.add_child(_conduit)
	rc.add_child(_fault_button("fault_cut", "Cut EPS conduit", "selected conduit", func() -> void: _inject("eps_conduit_cut", _selected_conduit())))
	var rf := HFlowContainer.new()
	rf.add_theme_constant_override("h_separation", int(UiScale.dp(8.0)))
	box.add_child(rf)
	rf.add_child(_fault_button("fault_leak", "Coolant leak", "warp core loop", func() -> void: _inject("coolant_leak", "coolant_core")))
	rf.add_child(_fault_button("fault_inj_port", "Injector fault", "port nacelle", func() -> void: _inject("nacelle_injector", "port")))
	rf.add_child(_fault_button("fault_inj_stbd", "Injector fault", "starboard nacelle", func() -> void: _inject("nacelle_injector", "stbd")))
	_result = kit.readout("Result", "")
	box.add_child(_result)
	_faults_label = Label.new()
	_faults_label.name = "fault_list"
	_faults_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_faults_label)
	var reset := _confirm_button("sandbox_reset", "Reset experiment", "same start, same seed", func() -> void: reset_experiment())
	box.add_child(reset)
	if host != null:
		host.snapshot_ready.connect(_on_snapshot)
		host.selection_changed.connect(_on_selection)
		_on_selection(str(host.selection))
	_refresh()


func _exit_tree() -> void:
	if host != null:
		if host.snapshot_ready.is_connected(_on_snapshot):
			host.snapshot_ready.disconnect(_on_snapshot)
		if host.selection_changed.is_connected(_on_selection):
			host.selection_changed.disconnect(_on_selection)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	for key: String in _confirm.keys():
		var c: Dictionary = _confirm[key]
		if c["until"] > 0 and now > int(c["until"]):
			c["until"] = 0
			(c["button"] as PanelButton).set_caption(c["caption"], c["sub"])
			(c["button"] as PanelButton).set_level(UiStatus.INFO)


func _toggle(parent: Container, node_name: String, caption: String, sub: String, on_press: Callable) -> PanelButton:
	var b := kit.button()
	b.name = node_name
	b.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.dp(56.0))
	b.set_caption(caption, sub)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _fault_button(node_name: String, caption: String, sub: String, on_press: Callable) -> PanelButton:
	var b := kit.button()
	b.name = node_name
	b.custom_minimum_size = Vector2(UiScale.dp(200.0), UiScale.dp(56.0))
	b.set_caption(caption, sub)
	b.set_level(UiStatus.CAUTION)
	b.pressed.connect(on_press)
	return b


## A button whose first press arms it (caption CONFIRM ..., for CONFIRM_MS) and whose second press acts.
func _confirm_button(node_name: String, caption: String, sub: String, action: Callable) -> PanelButton:
	var b := kit.button()
	b.name = node_name
	b.custom_minimum_size = Vector2(UiScale.dp(240.0), UiScale.dp(56.0))
	b.set_caption(caption, sub)
	b.set_level(UiStatus.INFO)
	_confirm[node_name] = {"button": b, "caption": caption, "sub": sub, "until": 0}
	b.pressed.connect(func() -> void: press_confirm(node_name, action))
	return b


## Returns true when the action ran (second press in time), false when the press only armed the button.
func press_confirm(key: String, action: Callable) -> bool:
	var c: Dictionary = _confirm[key]
	var now := Time.get_ticks_msec()
	if c["until"] > 0 and now <= int(c["until"]):
		c["until"] = 0
		(c["button"] as PanelButton).set_caption(c["caption"], c["sub"])
		(c["button"] as PanelButton).set_level(UiStatus.INFO)
		action.call()
		return true
	c["until"] = now + CONFIRM_MS
	(c["button"] as PanelButton).set_caption("CONFIRM: " + str(c["caption"]).to_upper(), "this discards the run")
	(c["button"] as PanelButton).set_level(UiStatus.ALARM)
	return false


func is_armed(key: String) -> bool:
	return _confirm.has(key) and int(_confirm[key]["until"]) > Time.get_ticks_msec()


func _pick_config(id: String) -> void:
	config = id
	_refresh()


func _pick_mode(id: String) -> void:
	mode = id
	if host != null and not host.sandbox_info().is_empty():
		var res: Dictionary = host.send({"type": "sandbox_fault_mode", "value": id})   # a running sandbox changes its mode at once
		_say(res, "FAULT MODE " + id.to_upper())
	_refresh()


## Starts the sandbox with the chosen options. When a run is already going the first press only asks for confirmation.
func _on_start() -> void:
	if host != null and _run_in_progress():
		if not is_armed("sandbox_start"):
			_arm_start()
			return
	start_sandbox()


func _arm_start() -> void:
	_confirm["sandbox_start"] = {"button": _start, "caption": _start_caption(), "sub": _start_sub(), "until": Time.get_ticks_msec() + CONFIRM_MS}
	_start.set_caption("CONFIRM: DISCARD THE RUN", "press again to start over")
	_start.set_level(UiStatus.ALARM)


func _run_in_progress() -> bool:
	return int(host.snapshot.get("tick", 0)) > 0


func _start_caption() -> String:
	return "Restart sandbox" if host != null and not host.sandbox_info().is_empty() else "Start sandbox"


func _start_sub() -> String:
	return "free play with these options"


func start_sandbox() -> bool:
	_confirm.erase("sandbox_start")
	var t := _seed.text.strip_edges()
	var seed_in := -1
	if t != "":
		if not t.is_valid_int() or t.to_int() < 0:
			_msg.text = "SEED MUST BE A WHOLE NUMBER OF 0 OR MORE"
			_msg.visible = true
			return false
		seed_in = t.to_int()
	_msg.visible = false
	if host == null or not host.start_free_play(seed_in, config, mode):
		_msg.text = "THE SANDBOX COULD NOT START"
		_msg.visible = true
		return false
	_refresh()
	return true


## Starts the running sandbox again with its own configuration, fault mode and seed.
func reset_experiment() -> bool:
	if host == null or not host.restart_sandbox():
		_say({"accepted": false, "reason": "no sandbox is running"}, "")
		return false
	_say({"accepted": true}, "EXPERIMENT RESET")
	_refresh()
	return true


func _selected_conduit() -> String:
	var i := _conduit.selected
	return _conduits[i] if i >= 0 and i < _conduits.size() else ""


func _on_selection(id: String) -> void:
	var i := _conduits.find(id)
	if i >= 0 and _conduit != null:
		_conduit.select(i)


func _inject(kind: String, target: String) -> Dictionary:
	var res: Dictionary = host.send({"type": "sandbox_fault", "kind": kind, "target": target}) if host != null else {"accepted": false, "reason": "no ship"}
	_say(res, "%s ON %s" % [kind.to_upper().replace("_", " "), target.to_upper().replace("_", " ")])
	return res


func _say(res: Dictionary, ok_text: String) -> void:
	if res.get("accepted", false):
		_result.set_pair("Result", "RAISED: " + ok_text if ok_text.contains("ON ") else ok_text, UiStatus.OK)
	else:
		_result.set_pair("Result", "REFUSED: " + str(res.get("reason", "no reason given")).to_upper(), UiStatus.CAUTION)


func _on_snapshot(_s: Dictionary, _p: Dictionary) -> void:
	_refresh()


func _refresh() -> void:
	if _start == null:
		return
	var info: Dictionary = host.sandbox_info() if host != null else {}
	var running := not info.is_empty()
	for id: String in _cfg_buttons:
		var b: PanelButton = _cfg_buttons[id]
		b.set_level(UiStatus.OK if id == config else UiStatus.OFF)
		b.set_toggle_state(id == config)
	var live_mode: String = str(info.get("mode", mode)) if running else mode
	for id: String in _mode_buttons:
		var b2: PanelButton = _mode_buttons[id]
		b2.set_level(UiStatus.OK if id == live_mode else UiStatus.OFF)
		b2.set_toggle_state(id == live_mode)
	if not _confirm.has("sandbox_start") or int(_confirm["sandbox_start"]["until"]) == 0:
		_start.set_caption(_start_caption(), _start_sub())
		_start.set_level(UiStatus.INFO)
	_info.visible = running
	_inject_box.visible = running
	if not running:
		return
	_info.set_pair("Running", "%s, %s, SEED %d, T+ %s" % [str(info["config"]).to_upper().replace("_", " "), str(info["mode"]).to_upper(), int(info["seed"]), UiStatus.clock(float(host.snapshot.get("tick", 0)) * 0.1)], UiStatus.INFO)
	var lines: Array[String] = []
	for f: Dictionary in info.get("active_faults", []):
		lines.append("%s %s ON %s: %s" % [str(f["id"]).to_upper(), str(f["family"]).to_upper().replace("_", " "), str(f["target"]).to_upper().replace("_", " "), "RESOLVED" if f["resolved"] else "ACTIVE"])
	_faults_label.text = "FAULTS: " + ("NONE" if lines.is_empty() else "; ".join(PackedStringArray(lines)))


func capture_state() -> Dictionary:
	return {"scroll": scroll.scroll_vertical if scroll != null else 0, "config": config, "mode": mode, "seed": _seed.text if _seed != null else seed_text}


func restore_state(d: Dictionary) -> void:
	config = str(d.get("config", config))
	mode = str(d.get("mode", mode))
	seed_text = str(d.get("seed", ""))
	if _seed != null:
		_seed.text = seed_text
	_refresh()


func restore_scroll(d: Dictionary) -> void:
	if scroll != null:
		scroll.scroll_vertical = int(d.get("scroll", 0))

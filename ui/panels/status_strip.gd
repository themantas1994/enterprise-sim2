class_name StatusStrip
extends HFlowContainer
## Scenario status readout: title, status (running, won, lost), time left and, when `show_reason` is set, the
## reason. Reads only the `ship.scenario` entry of the snapshot.

var host: Node
var kit: WidgetKit
var show_reason := false

var _title: Readout
var _status: Readout
var _time: Readout
var _reason: Label


func _ready() -> void:
	if host == null:
		host = get_node_or_null("/root/SimHost")
	if kit == null:
		kit = TngKit.new()
	_title = _add_readout("Scenario")
	_status = _add_readout("Status")
	_time = _add_readout("Time left")
	if show_reason:
		_reason = Label.new()   # a wrapping line: reasons are sentences
		_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_reason.custom_minimum_size.x = UiScale.dp(220.0)
		_reason.add_theme_color_override("font_color", TngTokens.LAVENDER)
		add_child(_reason)
	if host != null:
		host.snapshot_ready.connect(func(snap: Dictionary, _p: Dictionary) -> void: update_from(snap))
		update_from(host.snapshot)


func _add_readout(label: String) -> Readout:
	var w := kit.readout(label)
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.custom_minimum_size = Vector2(UiScale.dp(150.0) * maxf(1.0, UiScale.text_factor()), UiScale.row_h())
	w.compact = true
	add_child(w)
	return w


func update_from(snap: Dictionary) -> void:
	var ship: Dictionary = snap.get("ship", {})
	var sc: Dictionary = ship.get("scenario", {})
	var fp: Variant = ship.get("freeplay", {})
	var fp_on: bool = typeof(fp) == TYPE_DICTIONARY and (fp as Dictionary).get("active", false) == true
	if sc.is_empty() and fp_on:
		_update_free_play(fp)
		return
	if sc.is_empty():
		_title.set_pair("Scenario", "No scenario", UiStatus.INFO)
		_status.set_pair("Status", "Idle", UiStatus.INFO)
		_time.set_pair("Time left", "No timer", UiStatus.INFO)
		if _reason != null:
			_set_reason("", "Pick a scenario or start free play")
		return
	var status := str(sc.get("status", "running"))
	var level := UiStatus.INFO
	if status == "won":
		level = UiStatus.OK
	elif status == "lost":
		level = UiStatus.ALARM
	_title.set_pair("Scenario", str(sc.get("title", sc.get("id", ""))), UiStatus.INFO)
	_status.set_pair("Status", status, level)
	_time.set_pair("Time left", UiStatus.clock(float(sc.get("time_left", 0))), UiStatus.CAUTION if status == "running" else UiStatus.INFO)
	if _reason != null:
		_set_reason("Reason", str(sc.get("reason", "")))


## Free play (ADR 0004 section 3): running time, the open fault or "no fault", and the counters.
func _update_free_play(fp: Dictionary) -> void:
	var facts: Dictionary = fp.get("facts", {})
	var open: Array = []
	for f: Variant in fp.get("active_faults", []):
		if typeof(f) == TYPE_DICTIONARY and not (f as Dictionary).get("resolved", false):
			open.append(f)
	_title.set_pair("Scenario", "Free play", UiStatus.INFO)
	if open.is_empty():
		_status.set_pair("Status", "No fault", UiStatus.OK)
	else:
		var f0: Dictionary = open[0]
		var raised := int(f0.get("raised_tick", -1)) >= 0
		_status.set_pair("Status", "%s %s" % ["Fault" if raised else "Warning", UiStatus.pretty(str(f0.get("family", "")))], UiStatus.ALARM if raised else UiStatus.CAUTION)
	_time.set_pair("Elapsed", UiStatus.clock(float(facts.get("elapsed_ticks", 0))), UiStatus.INFO)
	if _reason != null:
		_set_reason("Faults", "%d raised, %d resolved, %d open" % [int(fp.get("faults_raised", 0)), int(facts.get("resolved", 0)), open.size()])


func _set_reason(label: String, text: String) -> void:
	_reason.text = ((label + ": ") if label != "" and text != "" else "").to_upper() + text.to_upper()


func reason_text() -> String:
	return _reason.text if _reason != null else ""

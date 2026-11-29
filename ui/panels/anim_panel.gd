class_name AnimPanel
extends Control
## Base of the two Phase 8 panels (core cutaway, flow map). Not a PanelBase: these panels are pictures, they read snapshots only
## (through their view, which connects to `host.snapshot_ready` itself) and have no command path at all. The shell (ui/main.gd)
## sets `host` and `kit` before the node enters the tree, then calls `capture_state`, `restore_state` and `restore_scroll` on a
## rebuild (window resize, rotation), exactly as for a PanelBase. Each panel owns one AnimClock and gives it to its view.

@export var panel_id := ""

var host: Node
var kit: WidgetKit
var clock := AnimClock.new()
var _stacked := false


func _ready() -> void:
	if host == null:
		host = get_node_or_null("/root/SimHost")
	if kit == null:
		kit = TngKit.new()
	if theme == null:
		theme = TngTheme.build()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_stacked = UiScale.is_stacked(self)
	_build()
	if host != null:
		host.snapshot_ready.connect(_on_snapshot)
	_on_snapshot(_snap(), {})


func _exit_tree() -> void:
	if host != null and is_instance_valid(host) and host.snapshot_ready.is_connected(_on_snapshot):
		host.snapshot_ready.disconnect(_on_snapshot)


func _snap() -> Dictionary:
	return host.snapshot if host != null else {}


func ship(section: String) -> Dictionary:
	var sh: Variant = _snap().get("ship", {})
	if typeof(sh) != TYPE_DICTIONARY:
		return {}
	var s: Variant = (sh as Dictionary).get(section, {})
	return s if typeof(s) == TYPE_DICTIONARY else {}


func title_text() -> String:
	if host != null:
		var t := str(host.panel_title(panel_id))
		if t != "":
			return t
	return panel_id.replace("_", " ").capitalize()


func unit_text() -> String:
	return str(host.power_unit()) if host != null else ""


## A margin container filling the panel, like the PanelBase frame margin.
func make_margin() -> MarginContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := int(UiScale.dp(6.0))
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, m)
	add_child(margin)
	return margin


func _build() -> void:
	pass


func _on_snapshot(_snap_data: Dictionary, _prev: Dictionary) -> void:
	pass


func capture_state() -> Dictionary:
	return {}


func restore_state(_d: Dictionary) -> void:
	pass


func restore_scroll(_d: Dictionary) -> void:
	pass

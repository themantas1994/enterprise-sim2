class_name AnimStrip
extends VBoxContainer
## A collapsible strip that holds one AnimView above the controls of an existing panel (Phase 9; same behaviour as the compact core view of the
## Warp core panel): shown on desktop and phone landscape, collapsed by default on a phone held upright, a toggle button, and the player's choice
## survives the rebuild on resize and rotation through `state()` and `restore()`. The strip adds no panel id and no command path.
##
## Usage in a PanelBase subclass:
##   _strip = AnimStrip.new()
##   _strip.setup(kit, "shield_view", "SHIELD VIEW", ShieldView.new(), self, host)   # in _build_extra(c); then c.add_child(_strip)
##   func _local_state() -> Dictionary: return _strip.state()
##   func _set_local_state(d: Dictionary) -> void: _strip.restore(d)

const HEIGHT_DP := 160.0       # the default of AnimView.strip_height_dp

var view: AnimView
var toggle: Node
var open := true
var user_set := false
var _key := ""


## `key` names the toggle node and the saved state key; `caption` is the toggle's text; `host` feeds the view (may be null in tests).
func setup(kit: WidgetKit, key: String, caption: String, v: AnimView, owner_control: Control, host: Node) -> void:
	_key = key
	name = key + "_strip"
	open = not UiScale.is_portrait(owner_control)
	toggle = kit.button()
	toggle.name = key + "_toggle"
	(toggle as Control).custom_minimum_size = Vector2(UiScale.dp(132.0), UiScale.dp(52.0))
	toggle.pressed.connect(func() -> void:
		user_set = true
		set_open(not open))
	add_child(toggle)
	view = v
	view.name = key
	view.compact = true
	view.custom_minimum_size = Vector2(0.0, UiScale.dp(view.strip_height_dp))
	if host != null:
		view.unit = str(host.power_unit()) if host.has_method("power_unit") else ""
		view.host = host
	add_child(view)
	_caption = caption
	set_open(open)


var _caption := ""


func set_open(value: bool) -> void:
	open = value
	if view != null:
		view.visible = open
	if toggle != null:
		toggle.set_caption(_caption, "SHOWN" if open else "HIDDEN")
		toggle.set_toggle_state(open)


func state() -> Dictionary:
	return {_key + "_open": open} if user_set else {}


func restore(d: Dictionary) -> void:
	if d.has(_key + "_open"):
		user_set = true
		set_open(bool(d[_key + "_open"]))

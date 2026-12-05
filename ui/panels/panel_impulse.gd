extends PanelBase
## Impulse panel: impulse setting, reactors and fuel. Reads the ids of its map entry and `ship.propulsion`.

var _thrust: BarGauge
var _strip: AnimStrip      # Phase 9 A3: the fusion reactor strip (engines, spare chamber modules, auxiliary generators)


func _group_defs() -> Array:
	return [
		["REACTORS", ["impulse_main", "impulse_saucer"]],
		["AUXILIARY", ["aux_fusion"]],
		["DRIVE", ["impulse_drive"]],
		["FUEL", ["deuterium"]],
	]


func _build_controls() -> void:
	add_slider("impulse", "Impulse", 0.0, 1.0, 0.05, func(v: float) -> Dictionary: return {"type": "set_impulse", "value": v}, 100.0, 0, "%", _controls)


func _build_extra(c: VBoxContainer) -> void:
	_strip = AnimStrip.new()
	_strip.setup(kit, "reactor_view", "REACTOR VIEW", ReactorView.new(), self, host)
	c.add_child(_strip)
	_thrust = kit.gauge("Impulse")
	c.add_child(_thrust)
	add_ro(c, "drive", "Impulse drive")


func _local_state() -> Dictionary:
	return _strip.state() if _strip != null else {}


func _set_local_state(d: Dictionary) -> void:
	if _strip != null:
		_strip.restore(d)


func _at_warp() -> bool:
	var p := ship("propulsion")
	return float(p.get("warp", 0.0)) > 0.0 or float(p.get("warp_target", 0.0)) > 0.0


func _update_controls(_snap_data: Dictionary) -> void:
	sync_slider("impulse", float(ship("propulsion").get("impulse_target", 0.0)))
	(_ctl["impulse"] as PanelSlider).editable = not _at_warp()   # a sublight drive: locked while warp is set


func _update_extra(_snap_data: Dictionary) -> void:
	var p := ship("propulsion")
	var v := float(p.get("impulse", 0.0))
	_thrust.set_reading(v, 1.0, UiStatus.OK, "%d%%" % int(round(v * 100.0)))
	if _at_warp():
		var standby: bool = str(p.get("impulse_main_state", "active")) == "hot_standby"
		set_ro("drive", "AT WARP: NO THRUST. REACTORS " + ("ON STANDBY" if standby else "FEED THE EPS GRID"), UiStatus.INFO)
	else:
		set_ro("drive", "SUBLIGHT THRUST %d%%" % int(round(v * 100.0)) if v > 0.0 else "SUBLIGHT, IDLE", UiStatus.OK if v > 0.0 else UiStatus.OFF)

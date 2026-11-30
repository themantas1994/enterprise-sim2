extends PanelBase
## Fuel panel: antimatter generator switch, pods and tanks. Reads the ids of its map entry and `ship.fuel`.

var _pods: BarGauge
var _strip: AnimStrip


## Phase 9 A9: the pod containment strip (PodView) stays collapsed or open across a rebuild.
func _local_state() -> Dictionary:
	return _strip.state() if _strip != null else {}


func _set_local_state(d: Dictionary) -> void:
	if _strip != null:
		_strip.restore(d)


func _group_defs() -> Array:
	return [
		["ANTIMATTER PODS", ["antimatter_pod"]],
		["TANKS", ["deuterium"]],
		["GENERATOR", ["antimatter_generator"]],
	]


func _build_controls() -> void:
	add_button("bussard", "BUSSARD", func() -> void: send_ctl("bussard", {"type": "bussard_set", "value": not ship("fuel").get("bussard_on", false)}))
	add_button("generator", "GENERATOR", func() -> void: send_ctl("generator", {"type": "antimatter_generator_set", "value": not ship("fuel").get("generator_on", false)}))


func _build_extra(c: VBoxContainer) -> void:
	_strip = AnimStrip.new()
	_strip.setup(kit, "pod_view", "POD CONTAINMENT VIEW", PodView.new(), self, host)
	c.add_child(_strip)
	_pods = kit.gauge("Pods nominal")
	c.add_child(_pods)
	add_ro(c, "bussard", "Bussard")
	add_ro(c, "bussard_level", "Bussard tank")
	add_ro(c, "gen_rate", "Generator rate")
	add_ro(c, "burn", "Burn")


func _update_controls(_snap_data: Dictionary) -> void:
	var on: bool = ship("fuel").get("generator_on", false)
	set_toggle("generator", "GENERATOR", on)
	set_toggle("bussard", "BUSSARD", ship("fuel").get("bussard_on", false))


func _update_extra(_snap_data: Dictionary) -> void:
	var f := ship("fuel")
	set_ro("bussard", ("ON %.3f M3/H" % float(f.get("bussard_rate_m3h", 0.0))) if f.get("bussard_on", false) else "OFF", UiStatus.OK if f.get("bussard_on", false) else UiStatus.OFF)
	set_ro("bussard_level", "%.1f M3" % float(f.get("bussard_tank_m3", 0.0)), UiStatus.INFO)
	set_ro("gen_rate", "%.3f M3/H" % float(f.get("generator_rate_m3h", 0.0)), UiStatus.INFO)
	set_ro("burn", "%.3f M3/H" % float(f.get("burn_m3h", 0.0)), UiStatus.INFO)
	var total := 0
	var good := 0
	for id in ids:
		if id.contains("antimatter_pod"):
			total += 1
			if UiStatus.is_nominal(comp(id)):
				good += 1
	_pods.set_reading(float(good), maxf(1.0, float(total)), UiStatus.OK if good == total else UiStatus.CAUTION, "%d/%d" % [good, total])

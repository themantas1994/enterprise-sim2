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
	_pods = kit.gauge("Pod integrity")
	c.add_child(_pods)
	# the real levels: a full tank is tuned to last years, so the gauges show enough decimals to see the burn
	add_bar(c, "am", "Antimatter, all pods")
	add_bar(c, "dmain", "Deuterium, main tank")
	add_bar(c, "daux", "Deuterium, saucer aux")
	add_bar(c, "bussard_bar", "Bussard holding tank")
	add_ro(c, "bussard", "Bussard")
	add_ro(c, "bussard_level", "Bussard tank")
	add_ro(c, "bussard_flow", "Bussard to main tank")
	add_ro(c, "generator", "Generator")
	add_ro(c, "gen_rate", "Generator rate")
	add_ro(c, "burn", "Burn")
	add_ro(c, "endurance", "Main tank lasts")


func _update_controls(_snap_data: Dictionary) -> void:
	var on: bool = ship("fuel").get("generator_on", false)
	set_toggle("generator", "GENERATOR", on)
	set_toggle("bussard", "BUSSARD", ship("fuel").get("bussard_on", false))


## Time left at `rate` per hour as the largest sensible unit.
static func lasts(level: float, rate_per_h: float) -> String:
	if rate_per_h <= 1e-12:
		return "NOT BURNING"
	var hours := level / rate_per_h
	if hours >= 24.0 * 365.0:
		return "%.2f YEARS" % (hours / (24.0 * 365.0))
	if hours >= 48.0:
		return "%.1f DAYS" % (hours / 24.0)
	return "%.1f HOURS" % hours


static func bussard_text(f: Dictionary) -> Array:
	var rate := float(f.get("bussard_rate_m3h", 0.0))
	match str(f.get("bussard_state", "off")):
		"collecting":
			return ["ON %.3f M3/H" % rate, UiStatus.OK]
		"no_speed":
			return ["ON, NO SPEED: NOTHING TO SCOOP", UiStatus.CAUTION]
		"no_power":
			return ["ON, COLLECTORS UNPOWERED", UiStatus.CAUTION]
	if float(f.get("bussard_tank_m3", 0.0)) >= float(f.get("bussard_tank_max_m3", 1.0e12)) - 1e-6:
		return ["OFF, HOLDING TANK FULL", UiStatus.INFO]
	return ["OFF", UiStatus.OFF]


static func generator_text(f: Dictionary) -> Array:
	match str(f.get("generator_state", "off")):
		"producing":
			return ["MAKING %.3f M3/H OF ANTIMATTER" % float(f.get("generator_rate_m3h", 0.0)), UiStatus.OK]
		"pods_full":
			return ["PODS FULL, NOTHING TO MAKE", UiStatus.INFO]
		"no_power":
			return ["ON, NO POWER", UiStatus.CAUTION]
		"no_deuterium":
			return ["ON, NO DEUTERIUM", UiStatus.CAUTION]
		"ejected":
			return ["PODS EJECTED, NOTHING TO FILL", UiStatus.ALARM]
	return ["OFF", UiStatus.OFF]


func _level_bar(key: String, v: float, max_v: float, decimals: int) -> void:
	var frac := v / maxf(max_v, 1e-9)
	set_bar(key, v, max_v, frac_level(frac, 0.5, 0.2), ("%." + str(decimals) + "f M3  %.2f%%") % [v, frac * 100.0])


func _update_extra(_snap_data: Dictionary) -> void:
	var f := ship("fuel")
	var bt := bussard_text(f)
	set_ro("bussard", bt[0], bt[1])
	var gt := generator_text(f)
	set_ro("generator", gt[0], gt[1])
	var xfer := float(f.get("bussard_transfer_m3h", 0.0))
	var room := float(f.get("deuterium_main_max_m3", 0.0)) - float(f.get("deuterium_main_m3", 0.0))
	if xfer > 0.0:
		set_ro("bussard_flow", "%.1f M3/H" % xfer, UiStatus.OK)
	elif float(f.get("bussard_tank_m3", 0.0)) > 0.0 and room <= 1e-6:
		set_ro("bussard_flow", "WAITING: MAIN TANK FULL", UiStatus.INFO)
	else:
		set_ro("bussard_flow", "IDLE", UiStatus.OFF)
	if f.has("antimatter_max_m3"):
		_level_bar("am", float(f.get("antimatter_m3", 0.0)), float(f["antimatter_max_m3"]), 3)
		_level_bar("dmain", float(f.get("deuterium_main_m3", 0.0)), float(f["deuterium_main_max_m3"]), 3)
		_level_bar("daux", float(f.get("deuterium_aux_m3", 0.0)), float(f["deuterium_aux_max_m3"]), 3)
		_level_bar("bussard_bar", float(f.get("bussard_tank_m3", 0.0)), float(f["bussard_tank_max_m3"]), 2)
	set_ro("endurance", lasts(float(f.get("deuterium_main_m3", 0.0)), float(f.get("burn_m3h", 0.0))), UiStatus.INFO)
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

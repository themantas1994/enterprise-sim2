class_name FuelSystem
extends ShipSystem
## Fuel: 30 antimatter pods (D-FUEL-001..003), the main deuterium tank (D-FUEL-006, D-FUEL-007), the saucer auxiliary
## deuterium tank (D-IMP-005) and the antimatter generator (D-FUEL-013, D-FUEL-014).
## Live levels are in snapshot().ship.detail[id].level (m3). Burn is proportional to delivered power over the
## endurance of a full load (D-FUEL-004, D-FUEL-009). Pods need containment power (consumer
## antimatter_containment): below the powered threshold the containment falls, and at or below the collapse
## level the pod assembly is ejected automatically (D-FUEL-005, D-SAFE-005), which empties all pods; the ejection
## system must be powered (warp.eject_ready, D1): without it nothing fires, and a containment that reaches zero
## destroys the ship (antimatter_breach, estimate, D-SAFE-005).
## Bussard ramscoop (D-BUSS-001..007): two collectors (consumers bussard_collector_port and _stbd) fill the store
## `bussard_tank`, which feeds the main deuterium tank; it needs a running navigational deflector (D-BUSS-004).
## `generator_state` and `bussard_state` say why the generator or the collectors are or are not producing (the panel shows them);
## `bussard_transfer_m3h` is the flow from the holding tank into the main tank.
## Commands: antimatter_generator_set {value bool}, pods_eject {} (sequential ejection, D-SAFE-010, needs the ejection
## system), bussard_set {value bool}. Hooks for scenarios and tests: set_level(id, m3), burn_scale.

const PODS := [
	"antimatter_pod_01", "antimatter_pod_02", "antimatter_pod_03", "antimatter_pod_04", "antimatter_pod_05",
	"antimatter_pod_06", "antimatter_pod_07", "antimatter_pod_08", "antimatter_pod_09", "antimatter_pod_10",
	"antimatter_pod_11", "antimatter_pod_12", "antimatter_pod_13", "antimatter_pod_14", "antimatter_pod_15",
	"antimatter_pod_16", "antimatter_pod_17", "antimatter_pod_18", "antimatter_pod_19", "antimatter_pod_20",
	"antimatter_pod_21", "antimatter_pod_22", "antimatter_pod_23", "antimatter_pod_24", "antimatter_pod_25",
	"antimatter_pod_26", "antimatter_pod_27", "antimatter_pod_28", "antimatter_pod_29", "antimatter_pod_30",
]
const MAIN := "deuterium_tank_main"
const AUX_TANK := "deuterium_aux_saucer"
const CONTAIN := "antimatter_containment"
const GEN := "antimatter_generator"
const SAUCER_SOURCES := ["impulse_saucer_1", "impulse_saucer_2", "aux_fusion_1", "aux_fusion_2"]

var levels: Dictionary = {}
var containment: float = 1.0
var pods_ejected: bool = false
var generator_on: bool = false
var bussard_on: bool = false
var bussard_tank: float = 0.0
var bussard_rate_m3h: float = 0.0
var generator_rate_m3h: float = 0.0
var burn_m3h: float = 0.0
var burn_scale: float = 1.0  # scenario hook: multiplies the deuterium burn
var generator_state: String = "off"  # off | ejected | no_power | no_deuterium | pods_full | producing
var bussard_state: String = "off"  # off | no_speed | no_power | collecting | full
var bussard_transfer_m3h: float = 0.0
const COLLECTORS := ["bussard_collector_port", "bussard_collector_stbd"]


func setup(runtime: Variant) -> void:
	super.setup(runtime)
	var pod_m3 := float(rt.tune("fuel", "pod_m3"))
	for id: String in PODS:
		levels[id] = pod_m3
	levels[MAIN] = float(rt.tune("fuel", "deuterium_main_m3"))
	levels[AUX_TANK] = _aux_total_m3()


## The saucer has 32 auxiliary tanks of 113 m3 with cross-feeds (D-IMP-017, D-IMP-005, D-FUEL-012), modelled as one store.
func _aux_total_m3() -> float:
	return float(rt.tune("fuel", "deuterium_aux_tanks")) * float(rt.tune("fuel", "deuterium_aux_tank_m3"))


func set_level(id: String, m3: float) -> void:
	levels[id] = maxf(0.0, m3)


func antimatter_total() -> float:
	var t := 0.0
	for id: String in PODS:
		t += levels[id]
	return t


func warp_fuel_factor() -> float:
	return 1.0 if (not pods_ejected and antimatter_total() > 0.0 and levels[MAIN] > 0.0) else 0.0


func impulse_fuel_ok() -> bool:
	return levels[MAIN] > 0.0


## Takes up to `amount` m3 from the main deuterium tank for another system; returns what was taken.
func draw_main(amount: float) -> float:
	var take := clampf(amount, 0.0, levels[MAIN])
	levels[MAIN] -= take
	return take


func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	if type == "antimatter_generator_set" or type == "bussard_set":
		var eb := chk_bool(cmd)
		if eb != "":
			return no(eb)
	if type == "antimatter_generator_set":
		generator_on = cmd["value"]
		return ok()
	if type == "pods_eject":
		if pods_ejected:
			return no("the pod assembly is already ejected")
		if not rt.warp.eject_ready():
			return no("ejection system offline, nothing fires (D1, D-SAFE-005)")
		_eject_pods("manual sequential ejection (D-SAFE-010)")
		return ok()
	if type == "bussard_set":
		var want: bool = cmd["value"]
		if not want:
			bussard_on = false
			return ok()
		if rt.deflector.gens_eff() < 1:
			return no("the Bussard collectors need a running navigational deflector (D-BUSS-004)")
		for id: String in COLLECTORS:
			if not rt.alive(id):
				return no("collector %s is lost" % id)
		if bussard_tank >= float(rt.tune("bussard", "tank_m3")) - 1e-9:
			return no("the Bussard holding tank is full (D-BUSS-006)")
		bussard_on = true
		return ok()
	return null


func update(_snap: Dictionary) -> void:
	_containment()
	_burn()
	_generator()
	_bussard()
	rt.set_scale("impulse_main", "fuel", 1.0 if levels[MAIN] > 0.0 else 0.0)
	var aux_ok := 1.0 if levels[AUX_TANK] > 0.0 else 0.0
	for id: String in SAUCER_SOURCES:
		rt.set_scale(id, "fuel", aux_ok)


func _containment() -> void:
	rt.set_demand(CONTAIN, float(rt.tune("fuel", "containment_mw")))
	if pods_ejected:
		return
	if rt.pf(CONTAIN) >= float(rt.tune("fuel", "containment_ok_pf")) and rt.alive(CONTAIN):
		containment = minf(1.0, containment + float(rt.tune("fuel", "containment_regain")))
	else:
		containment = maxf(0.0, containment - float(rt.tune("fuel", "containment_decay")))
	if containment <= float(rt.tune("fuel", "containment_collapse")) and rt.warp.eject_ready():
		_eject_pods("containment collapse, automatic pod ejection (D-FUEL-005, D-SAFE-005)")
	elif containment <= 0.0:
		rt.destroy_ship("antimatter_breach")


func _eject_pods(why: String) -> void:
	pods_ejected = true
	for id: String in PODS:
		levels[id] = 0.0
	rt.event("pods_ejected", {"reason": why})


func _burn() -> void:
	var nominal := float(rt.tune("fuel", "nominal_mw"))
	var endurance := float(rt.tune("fuel", "endurance_ticks"))
	var p_core: float = rt.comp("warp_core").get("power", 0.0)
	var p_imp: float = rt.comp("impulse_main").get("power", 0.0)
	var burn: float = (p_core + p_imp) / nominal * float(rt.tune("fuel", "deuterium_main_m3")) / endurance * burn_scale
	burn_m3h = burn * float(rt.tune("fuel", "ticks_per_hour"))
	levels[MAIN] = maxf(0.0, levels[MAIN] - burn)
	var am_burn := p_core / nominal * float(rt.tune("fuel", "pod_m3")) * PODS.size() / endurance
	for id: String in PODS:
		if am_burn <= 0.0:
			break
		var take := minf(levels[id], am_burn)
		levels[id] -= take
		am_burn -= take
	var leak := float(rt.tune("fuel", "pod_leak_m3"))
	for id: String in PODS:
		var integ: float = rt.comp(id).get("integrity", 100.0)
		if integ < 100.0:
			levels[id] = maxf(0.0, levels[id] - leak * (100.0 - integ) / 100.0)
	var p_saucer := 0.0
	for id: String in SAUCER_SOURCES:
		p_saucer += rt.comp(id).get("power", 0.0)
	levels[AUX_TANK] = maxf(0.0, levels[AUX_TANK] - p_saucer / float(rt.tune("fuel", "aux_nominal_mw")) * _aux_total_m3() / float(rt.tune("fuel", "aux_endurance_ticks")))


func _generator() -> void:
	rt.set_demand(GEN, float(rt.tune("fuel", "generator_mw")) if generator_on else 0.0)
	generator_rate_m3h = 0.0
	generator_state = "off"
	if not generator_on:
		return
	if pods_ejected:
		generator_state = "ejected"
		return
	if rt.pf(GEN) < float(rt.tune("fuel", "containment_ok_pf")):
		generator_state = "no_power"
		return
	var per_tick := float(rt.tune("fuel", "generator_m3_per_h")) / float(rt.tune("fuel", "ticks_per_hour"))
	var cost := per_tick * float(rt.tune("fuel", "generator_ratio"))
	if levels[MAIN] < cost:
		generator_state = "no_deuterium"
		return
	generator_state = "pods_full"
	for id: String in PODS:
		if levels[id] + per_tick <= float(rt.tune("fuel", "pod_m3")):
			levels[id] += per_tick
			levels[MAIN] -= cost
			generator_rate_m3h = float(rt.tune("fuel", "generator_m3_per_h"))
			generator_state = "producing"
			return


## Ramscoop (estimate rows, D-BUSS-007): the collection rate grows with the speed (warp factor, or half the impulse
## fraction at sublight; the coils reverse at warp, D-BUSS-004) and with the collectors' delivered power.
func _bussard() -> void:
	var mw := float(rt.tune("bussard", "collector_mw")) if bussard_on else 0.0
	for id: String in COLLECTORS:
		rt.set_demand(id, mw)
	bussard_rate_m3h = 0.0
	bussard_state = "off"
	if bussard_on:
		if rt.deflector.gens_eff() < 1:
			bussard_on = false
			rt.event("bussard_off", {"reason": "navigational deflector off"})
		else:
			var pf_c := 0.0
			for id: String in COLLECTORS:
				pf_c += rt.pf(id) if rt.alive(id) else 0.0
			pf_c /= float(COLLECTORS.size())
			var sf: float = rt.propulsion.warp if rt.propulsion.warp > 0.0 else rt.propulsion.impulse * float(rt.tune("bussard", "impulse_speed_factor"))
			var per_tick := float(rt.tune("bussard", "rate_per_warp")) * sf * pf_c
			var cap := float(rt.tune("bussard", "tank_m3"))
			var add := minf(per_tick, cap - bussard_tank)
			bussard_state = "collecting" if add > 0.0 else ("no_speed" if sf <= 0.0 else "no_power")
			bussard_tank += add
			bussard_rate_m3h = add * float(rt.tune("fuel", "ticks_per_hour"))
			if bussard_tank >= cap - 1e-9:
				bussard_on = false
				bussard_state = "full"
				rt.event("bussard_off", {"reason": "holding tank full"})
	var xfer := minf(bussard_tank, float(rt.tune("bussard", "transfer_per_tick")))
	var room: float = float(rt.tune("fuel", "deuterium_main_m3")) - levels[MAIN]
	xfer = minf(xfer, maxf(0.0, room))
	bussard_tank -= xfer
	levels[MAIN] += xfer
	bussard_transfer_m3h = xfer * float(rt.tune("fuel", "ticks_per_hour"))


func section() -> Dictionary:
	return {
		"antimatter_m3": antimatter_total(), "deuterium_main_m3": levels[MAIN], "deuterium_aux_m3": levels[AUX_TANK],
		"containment": containment, "pods_ejected": pods_ejected, "generator_on": generator_on,
		"bussard_on": bussard_on, "bussard_rate_m3h": bussard_rate_m3h, "bussard_tank_m3": bussard_tank,
		"generator_rate_m3h": generator_rate_m3h, "burn_m3h": burn_m3h,
		"generator_state": generator_state, "bussard_state": bussard_state, "bussard_transfer_m3h": bussard_transfer_m3h,
		"antimatter_max_m3": float(rt.tune("fuel", "pod_m3")) * PODS.size(), "deuterium_main_max_m3": float(rt.tune("fuel", "deuterium_main_m3")),
		"deuterium_aux_max_m3": _aux_total_m3(), "bussard_tank_max_m3": float(rt.tune("bussard", "tank_m3")),
	}


func id_detail() -> Dictionary:
	var out := {}
	for id: String in levels:
		out[id] = {"level": levels[id]}
	return out

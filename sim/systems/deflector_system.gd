class_name DeflectorSystem
extends ShipSystem
## Navigational deflector, its sensor blind zone, the tractor emitters and the RCS (ADR 0003, sections deflector,
## tractor and rcs).
## Deflector: 3 generators of 6 sources x 128 MW (D-NAVD-001..003); the demand follows the speed: 27 MW at impulse
## (D-NAVD-006), then a monotonic curve (propulsion.nav_curve, estimate points) up to 80 percent of normal output at
## Warp 8 (D-NAVD-008), 2 generators above warp 8 and 3 above warp 9.2 (D-NAVD-011). `gens_cmd` is the player's wish
## (deflector_set); the speed sets the minimum. Output percent = delivered power over the rating of the running generators;
## above 55 percent the subspace and gravimetric sensors stop giving usable data (D-NAVD-010), wide mode; narrow mode shifts
## the limit up (estimate, D-NAVD-015). The long-range array sees through the field mesh and is never blind (5.x, D-MODE-018).
## The saucer has 4 fixed-focus units (D-NAVD-014).
## Tractor: 3 main emitters on 2 sources of 16 MW (D-TRAC-001, D-TRAC-002, D-TRAC-004); capacity falls with range from
## 7.5 million t under 1 km to about 1 t at 20,000 km (D-TRAC-007, log interpolation estimate D-TRAC-009); tied to the SIF
## (D-TRAC-008), sublight only (estimate, D-TRAC-009).
## RCS: 6 thruster quads (D-RCS-003), sublight only (D-RCS-008); thrust per quad from D-RCS-004, power and fuel use
## estimate (D-RCS-009).
## Commands: deflector_set {gens 0..3}, sensor_mode_set {value narrow|wide}, tractor_engage {emitter, range_km, mass_t},
## tractor_release {emitter}, rcs_set {value bool}.

const GENS := ["navdef_gen_1", "navdef_gen_2", "navdef_gen_3"]
const SABER := ["navdef_saucer_1", "navdef_saucer_2", "navdef_saucer_3", "navdef_saucer_4"]
const SENSORS := ["sensor_subspace", "sensor_gravimetric", "sensor_longrange"]
const EMITTERS := ["tractor_fore", "tractor_aft", "tractor_dorsal"]
const QUADS := ["rcs_quad_p1", "rcs_quad_p2", "rcs_quad_p3", "rcs_quad_p4", "rcs_quad_e1", "rcs_quad_e2"]
const NAV := "nav_deflector"

var gens_cmd: int = 1
var sensor_mode: String = "wide"
var output_pct: float = 0.0
var sensors: Dictionary = {}
var blind: bool = false
var tractor: Dictionary = {}
var rcs_active: bool = false
var rcs_quads_on: int = 0
var rcs_fuel: float = 0.0


func setup(runtime: Variant) -> void:
	super.setup(runtime)
	for id: String in EMITTERS:
		tractor[id] = {"on": false, "range_km": 0.0, "mass_t": 0.0, "mw": 0.0}
	for id: String in SENSORS:
		sensors[id] = {"usable": true, "quality": 1.0}
	rcs_fuel = float(rt.tune("rcs", "tank_m3"))


## Generators needed by the warp factor `wd` (D-NAVD-011).
func required_gens(wd: float) -> int:
	if wd <= 0.0:
		return 0
	var g := 1
	if wd > float(rt.tune("propulsion", "nav_gens_2_above")):
		g = 2
	if wd > float(rt.tune("propulsion", "nav_gens_3_above")):
		g = 3
	return g


## Share of the deflection the ship needs at its speed that the deflector delivers. At warp the need is what the generators
## the speed requires would draw (D-NAVD-011), whatever the player ordered and however many generators survive, so losing them
## all gives 0 and losing some gives a share; at rest it is the demand (0 when the deflector is switched off). Low allocation or
## a starved grid lower it; at warp that builds warp stress (PropulsionSystem, D-OVRD-003).
func protection() -> float:
	var c: Dictionary = rt.comp(NAV)
	if c.is_empty():
		return 0.0
	var wd: float = maxf(rt.propulsion.warp, rt.propulsion.warp_target)
	if wd <= 0.0:
		return rt.delivered(NAV)
	var need := float(required_gens(wd)) * float(rt.tune("propulsion", "nav_gen_mw")) * curve(wd)
	return clampf(float(c["power"]) / need, 0.0, 1.0)


func gens_alive() -> int:
	var n := 0
	for id: String in GENS:
		if rt.alive(id):
			n += 1
	return n


## Running generators: the wish, raised to the minimum of the speed, limited to the working ones.
func gens_eff() -> int:
	var wd: float = maxf(rt.propulsion.warp, rt.propulsion.warp_target)
	return mini(maxi(gens_cmd, required_gens(wd)), gens_alive())


func nav_mw(wd: float) -> float:
	var g := gens_eff()
	if g <= 0:
		return 0.0
	if wd <= 0.0:
		return float(rt.tune("propulsion", "nav_impulse_mw"))
	return float(g) * float(rt.tune("propulsion", "nav_gen_mw")) * curve(wd)


## Share of the rating of a running generator needed at warp factor `w`: linear between the points of the ship file
## curve, [warp, share], rising from the 27 MW of impulse (D-NAVD-006) to 0.80 at Warp 8 (D-NAVD-008).
func curve(w: float) -> float:
	var pts: Array = rt.tune("propulsion", "nav_curve")
	if w <= float(pts[0][0]):
		return float(pts[0][1])
	for i in range(1, pts.size()):
		if w <= float(pts[i][0]):
			var a: Array = pts[i - 1]
			var b: Array = pts[i]
			return lerpf(float(a[1]), float(b[1]), (w - float(a[0])) / (float(b[0]) - float(a[0])))
	return float(pts[pts.size() - 1][1])


func capacity_t(range_km: float) -> float:
	var near := float(rt.tune("tractor", "near_km"))
	var far := float(rt.tune("tractor", "far_km"))
	var r := clampf(range_km, near, far)
	var t := log(r / near) / log(far / near)
	return pow(10.0, lerpf(log(float(rt.tune("tractor", "near_t"))) / log(10.0), log(float(rt.tune("tractor", "far_t"))) / log(10.0), t))


func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	match type:
		"deflector_set":
			var eg := chk_int(cmd, "gens", 0, 3)
			if eg != "":
				return no(eg)
			var g: Variant = cmd["gens"]
			var wd: float = maxf(rt.propulsion.warp, rt.propulsion.warp_target)
			if int(g) < required_gens(wd):
				return no("at warp %.1f the deflector needs at least %d generator(s) (D-NAVD-011)" % [wd, required_gens(wd)])
			gens_cmd = int(g)
			return ok()
		"sensor_mode_set":
			var es := chk_str(cmd, "value", ["narrow", "wide"])
			if es != "":
				return no(es)
			sensor_mode = cmd["value"]
			return ok()
		"rcs_set":
			var er := chk_bool(cmd)
			if er != "":
				return no(er)
			var on: bool = cmd["value"]
			if on and (rt.propulsion.warp > 0.0 or rt.propulsion.warp_target > 0.0):
				return no("RCS is for sublight manoeuvring only (D-RCS-008)")
			rcs_active = on
			return ok()
		"tractor_engage":
			return _engage(cmd)
		"tractor_release":
			var ee := chk_str(cmd, "emitter", EMITTERS)
			if ee != "":
				return no(ee)
			var e: String = cmd["emitter"]
			if not tractor[e]["on"]:
				return no("that emitter holds nothing")
			_release(e, "released")
			return ok()
	return null


func _engage(cmd: Dictionary) -> Dictionary:
	var ee := chk_str(cmd, "emitter", EMITTERS)
	if ee == "":
		ee = chk_num(cmd, "range_km", 1e-9, 1e12)
	if ee == "":
		ee = chk_num(cmd, "mass_t", 1e-12, 1e15)
	if ee != "":
		return no(ee)
	var e: String = cmd["emitter"]
	var r: Variant = cmd["range_km"]
	var m: Variant = cmd["mass_t"]
	if not rt.alive(e):
		return no("the emitter is lost")
	if tractor[e]["on"]:
		return no("that emitter already holds a target")
	if rt.propulsion.warp > 0.0 or rt.propulsion.warp_target > 0.0:
		return no("tractor beams work at sublight only (estimate, D-TRAC-009)")
	if rt.sif_idf.sif_strength < float(rt.tune("tractor", "sif_min")):
		return no("the structural integrity field is too weak to take the load (D-TRAC-008)")
	if float(r) > float(rt.tune("tractor", "far_km")):
		return no("target out of range")
	if float(m) > capacity_t(float(r)):
		return no("mass above the emitter capacity at that range (D-TRAC-007)")
	tractor[e] = {"on": true, "range_km": float(r), "mass_t": float(m), "mw": 0.0}
	rt.event("tractor_engaged", {"emitter": e})
	return ok()


func _release(e: String, why: String) -> void:
	tractor[e] = {"on": false, "range_km": 0.0, "mass_t": 0.0, "mw": 0.0}
	rt.event("tractor_released", {"emitter": e, "reason": why})


func update(_snap: Dictionary) -> void:
	_deflector()
	_tractor()
	_rcs()


func _deflector() -> void:
	var g := gens_eff()
	var power: float = float(rt.comp(NAV).get("power", 0.0))
	output_pct = 0.0 if g <= 0 else clampf(100.0 * power / (float(g) * float(rt.tune("propulsion", "nav_gen_mw"))), 0.0, 100.0)
	var limit := float(rt.tune("deflector", "blind_pct"))
	if sensor_mode == "narrow":
		limit += float(rt.tune("deflector", "narrow_bonus_pct"))
	blind = output_pct > limit
	for id: String in SENSORS:
		var lim := limit
		var q := 1.0
		if id != "sensor_longrange" and output_pct > lim:  # the long-range array is never blinded by the mesh
			q = maxf(0.0, 1.0 - (output_pct - lim) / float(rt.tune("deflector", "blind_span_pct")))
		var up: bool = rt.alive(id) and (id == "sensor_longrange" or output_pct <= lim)
		sensors[id] = {"usable": up, "quality": q if rt.alive(id) else 0.0}


func _tractor() -> void:
	var src_mw := float(rt.tune("tractor", "sources")) * float(rt.tune("tractor", "source_mw"))
	for id: String in EMITTERS:
		var t: Dictionary = tractor[id]
		if t["on"]:
			if rt.propulsion.warp > 0.0 or rt.propulsion.warp_target > 0.0:
				_release(id, "warp engaged")
				t = tractor[id]
			elif not rt.alive(id):
				_release(id, "emitter lost")
				t = tractor[id]
			elif float(t["mass_t"]) > capacity_t(float(t["range_km"])):
				_release(id, "load above capacity")
				t = tractor[id]
		var mw := 0.0
		if t["on"]:
			var load_f := clampf(float(t["mass_t"]) / capacity_t(float(t["range_km"])), 0.0, 1.0)
			mw = src_mw * (float(rt.tune("tractor", "draw_base")) + (1.0 - float(rt.tune("tractor", "draw_base"))) * load_f)
		rt.set_demand(id, mw)
		tractor[id]["mw"] = float(rt.comp(id).get("power", 0.0))


func _rcs() -> void:
	if rcs_active and (rt.propulsion.warp > 0.0 or rt.propulsion.warp_target > 0.0):
		rcs_active = false
		rt.event("rcs_off", {"reason": "warp engaged"})
	var on := 0
	for id: String in QUADS:
		rt.set_demand(id, float(rt.tune("rcs", "quad_mw")) if rcs_active and rt.alive(id) else 0.0)
		if rcs_active and rt.alive(id) and rt.pf(id) >= float(rt.tune("rcs", "quad_pf_min")):
			on += 1
	rcs_quads_on = on
	var cap := float(rt.tune("rcs", "tank_m3"))
	if rcs_active and on > 0 and rcs_fuel > 0.0:
		rcs_fuel = maxf(0.0, rcs_fuel - float(on) * float(rt.tune("rcs", "fuel_per_quad_tick")))
	elif rcs_fuel < cap:
		# replenished from the main tank by 3 pump sets (D-RCS-007); the fuel system hands out only what the tank holds
		rcs_fuel += rt.fuel.draw_main(minf(cap - rcs_fuel, float(rt.tune("rcs", "refill_per_tick"))))
	if rcs_fuel <= 0.0:
		rcs_quads_on = 0


func sections() -> Dictionary:
	var held := false
	var rng_km := 0.0
	var mass := 0.0
	var draw := 0.0
	var em := {}
	for id: String in EMITTERS:
		var t: Dictionary = tractor[id]
		em[id.trim_prefix("tractor_")] = {"on": t["on"], "mw": t["mw"]}
		if t["on"]:
			held = true
			if rng_km == 0.0:
				rng_km = t["range_km"]
			mass += t["mass_t"]
			draw += t["mw"]
	return {
		"deflector": {
			"gens_on": gens_eff(), "output_pct": output_pct, "mw": float(rt.comp(NAV).get("power", 0.0)),
			"steer_deg": 0.0, "saucer_units_on": SABER.size() if rt.separation.state == "separated" else 0,
			"sensor_mode": sensor_mode, "blind": blind, "protection": protection(), "sensors": sensors.duplicate(true),
		},
		"tractor": {
			"emitters": em, "held": held, "range_km": rng_km, "mass_t": mass,
			"capacity_t": capacity_t(rng_km) if held else 0.0, "draw_mw": draw,
		},
		"rcs": {
			"quads_on": rcs_quads_on, "thrust_n": float(rcs_quads_on) * float(rt.tune("rcs", "thrust_per_quad_n")),
			"fuel_m3": rcs_fuel, "active": rcs_active,
		},
	}

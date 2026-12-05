class_name PropulsionSystem
extends ShipSystem
## Warp and impulse propulsion, nacelles and the navigational deflector.
## Warp: factor up to 9.6 (D-DESIGN-003), 9.2 sustainable (D-DESIGN-002); above 9.2 for at most 12 hours
## (D-DESIGN-004). Needs the core online in warp mode, both nacelles, fuel, and a SIF ladder below 2 (D-SIF-017).
## Nacelle power grows with the cube of the warp factor (game-sized, estimate). The shield coupling loss (up to 32% at
## maximum shield output, D-SHLD-020) is compensated by software (D3, ShieldSystem.compensation_ok) and applies only
## while compensation is off or failing. Warp collapses when the nacelles get less than half their
## power, when the core leaves warp mode or goes down, or when the SIF ladder demands it.
## Navigational deflector demand comes from DeflectorSystem.nav_mw (27 MW at impulse, D-NAVD-006; 80% of each running
## generator at warp, D-NAVD-008, 2 generators above warp 8 and 3 above 9.2, D-NAVD-011).
## D4: while the core carries the load at warp (core online in warp mode, warp above 0, and its setpoint times the capacity
## factors covers every consumer demand) the main impulse engine sits at hot standby (D-MODE-016); it takes over again on core loss or ejection (D-SAFE-002, event impulse_takeover).
## Impulse: fraction 0..1 of normal impulse, which is limited to 0.25 c (D-IMP-006). The SIF and IDF fields limit its
## ACCELERATION (slew rate), see SifIdfSystem.accel_ratio; only the failure ladder sets a speed limit.
## The impulse drive is a sublight drive only: set_impulse is refused while warp is set or running, engaging warp
## drops the thrust to zero, and at warp the impulse reactors can at most feed the EPS grid (hot standby above).
## Commands: set_warp {value}, set_impulse {value}.

const NAC := ["warp_nacelle_port", "warp_nacelle_stbd"]

var warp: float = 0.0
var warp_target: float = 0.0
var impulse: float = 0.0
var impulse_target: float = 0.0
var nac_pf: float = 1.0
var high_warp_left: float = 0.0
var impulse_main_state: String = "active"
var coupling_loss_pct: float = 0.0


func setup(runtime: Variant) -> void:
	super.setup(runtime)
	high_warp_left = float(rt.tune("propulsion", "high_warp_ticks"))


func nacelles_ok() -> bool:
	for id: String in NAC:
		if not rt.alive(id):
			return false
	return rt.nacelles.usable()


func speed_c() -> float:
	return impulse * float(rt.tune("propulsion", "impulse_speed_c"))


func force_downwarp(reason: String) -> void:
	if warp > 0.0 or warp_target > 0.0:
		warp = 0.0
		warp_target = 0.0
		rt.event("downwarp", {"reason": reason})


func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	var v: Variant = cmd.get("value", null)
	if type == "set_warp":
		if not finite(v) or float(v) < 0.0 or float(v) > float(rt.tune("propulsion", "warp_max")):
			return no("warp factor must be within 0..%s" % str(rt.tune("propulsion", "warp_max")))
		var w := float(v)
		if rt.nacelles.retune == "retuning":
			return no("the nacelle controller is retuning the field to the changed ship shape (D-NAC-014)")
		if rt.modes.mode == "reduced_power" and absf(w - roundf(w)) > 1e-9:
			return no("Reduced Power allows integral warp factors only (D-MODE-026)")
		if w > 0.0:
			if not rt.warp.can_warp():
				return no("warp core must be online in warp mode")
			if rt.sif_idf.ladder >= 2:
				return no("SIF failure ladder forbids warp (D-SIF-017)")
			if not nacelles_ok():
				return no("a warp nacelle is lost")
			if rt.fuel.warp_fuel_factor() <= 0.0:
				return no("no antimatter or deuterium for warp")
			if w > float(rt.tune("propulsion", "warp_sustained")) and high_warp_left <= 0.0:
				return no("time at high warp used up (D-DESIGN-004)")
		rt.warp.alignment = maxf(0.0, rt.warp.alignment - float(rt.tune("warp", "align_loss_per_warp")) * absf(w - warp_target))
		warp_target = w
		return ok()
	if type == "set_impulse":
		if not finite(v) or float(v) < 0.0 or float(v) > 1.0:
			return no("impulse must be within 0..1")
		if float(v) > 0.0 and (warp > 0.0 or warp_target > 0.0):
			return no("the impulse drive is for sublight only; at warp the impulse reactors only feed the EPS grid")
		if float(v) > rt.sif_idf.speed_limit():
			return no("SIF failure ladder: impulse limited to the inertially safe speed %s (D-SIF-017)" % str(rt.sif_idf.speed_limit()))
		if float(v) > 0.0 and not rt.fuel.impulse_fuel_ok():
			return no("no deuterium for the main impulse engine")
		impulse_target = float(v)
		return ok()
	return null


func update(_snap: Dictionary) -> void:
	var sustained := float(rt.tune("propulsion", "warp_sustained"))
	if warp > 0.0 or warp_target > 0.0:
		if not rt.warp.can_warp():
			force_downwarp("warp core not online in warp mode")
		elif not nacelles_ok():
			force_downwarp("warp nacelle lost")
		elif rt.fuel.warp_fuel_factor() <= 0.0:
			force_downwarp("warp fuel exhausted")
		elif rt.sim.tick >= 3 and nac_pf < float(rt.tune("propulsion", "nac_collapse_pf")):  # no delivered power is known in the first ticks
			force_downwarp("nacelles below half power")
	if warp > sustained:
		high_warp_left -= 1.0
		if high_warp_left <= 0.0:
			warp_target = minf(warp_target, sustained)
			rt.event("high_warp_limit", {})
	warp = move_toward(warp, warp_target, float(rt.tune("propulsion", "warp_slew")))
	impulse_target = minf(impulse_target, rt.sif_idf.speed_limit())
	if not rt.fuel.impulse_fuel_ok() or warp > 0.0 or warp_target > 0.0:
		impulse_target = 0.0  # sublight drive only: no thrust while warp is set
	if warp > 0.0:
		impulse = 0.0
	# the fields limit the acceleration (D-SIF-014, D-SIF-015), not the speed: with a weak field the speed changes
	# only at a share of the normal slew rate and with none it holds (D-SIF-026)
	impulse = move_toward(impulse, impulse_target, float(rt.tune("propulsion", "impulse_slew")) * rt.sif_idf.accel_ratio())
	# demands
	var wd := maxf(warp, warp_target)
	var raw_loss: float = float(rt.tune("shields", "warp_coupling_loss")) * rt.shields.output_level
	var coupling: float = 1.0 if rt.shields.compensation_ok() else 1.0 - raw_loss
	coupling_loss_pct = 0.0 if rt.shields.compensation_ok() else 100.0 * raw_loss
	var nac_mw := float(rt.tune("propulsion", "nac_idle_mw"))
	if wd > 0.0:
		nac_mw += float(rt.tune("propulsion", "nac_mw_max")) * pow(wd / float(rt.tune("propulsion", "warp_max")), float(rt.tune("propulsion", "nac_exponent"))) / coupling
	var pf_sum := 0.0
	for id: String in NAC:
		rt.set_demand(id, nac_mw)
		pf_sum += rt.pf(id)
	nac_pf = pf_sum / float(NAC.size())
	var nav_mw: float = rt.deflector.nav_mw(wd)
	rt.set_demand("nav_deflector", nav_mw)
	rt.set_demand("impulse_drive", float(rt.tune("propulsion", "impulse_idle_mw")) + impulse * float(rt.tune("propulsion", "impulse_max_mw")))
	_impulse_standby()  # last: it needs the demands of this tick


func _impulse_standby() -> void:
	# the core carries the load when its delivered capacity (setpoint x capacity factors) covers every demand (D4)
	var want := 0.0
	for id: String in rt.components():
		var c: Dictionary = rt.components()[id]
		if c["kind"] == "consumer":
			want += rt.demand_now(id) * float(c["allocation"])
	var margin := 1.0 if impulse_main_state == "hot_standby" else 1.05  # enter standby only with some headroom
	var carry: bool = warp > 0.0 and rt.warp.can_warp() and float(rt.setpoints["warp_core"]) * rt.warp.cap_frac >= want * margin
	var prev := impulse_main_state
	impulse_main_state = "hot_standby" if carry else "active"
	rt.set_scale("impulse_main", "standby", 0.0 if carry else 1.0)
	if prev == "hot_standby" and not carry and not rt.warp.is_online():
		rt.event("impulse_takeover", {"reason": "core lost or ejected (D-SAFE-002)"})


func section() -> Dictionary:
	return {
		"impulse_main_state": impulse_main_state, "coupling_loss_pct": coupling_loss_pct,
		"warp": warp, "warp_target": warp_target, "impulse": impulse, "impulse_target": impulse_target,
		"speed_c": speed_c(), "nacelle_power": nac_pf, "high_warp_left": high_warp_left,
		"nav_deflector_mw": rt.comp("nav_deflector").get("demand", 0.0),
	}

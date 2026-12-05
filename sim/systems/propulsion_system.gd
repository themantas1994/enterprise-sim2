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
## Overdrive (D-OVRD-001..006): above the rated maximum 9.6 up to 9.975 only while armed (`warp_overdrive_set`). Warp stress
## (0..1) rises with the square of the way up the overdrive range and with a deflector that gets less than its demand at warp
## (the allocation slider), and cools only while nothing adds to it. From 60% a coil can fail at random; at 100% the field
## fails: warp drops, both nacelles lose 40 to 60 integrity (never destroyed: that is fatal at warp), coils are lost, and warp is
## refused until the crews bring the nacelles back above `nac_warp_min_integrity`.
## Commands: set_warp {value}, set_impulse {value}, warp_overdrive_set {value bool}.

const NAC := ["warp_nacelle_port", "warp_nacelle_stbd"]

var warp: float = 0.0
var warp_target: float = 0.0
var impulse: float = 0.0
var impulse_target: float = 0.0
var nac_pf: float = 1.0
var high_warp_left: float = 0.0
var impulse_main_state: String = "active"
var coupling_loss_pct: float = 0.0
var overdrive: bool = false
var stress: float = 0.0
var stress_warned: bool = false
var stress_cause: String = "none"  # what adds stress now: none | overdrive | deflector | both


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
		if not finite(v) or float(v) < 0.0 or float(v) > float(rt.tune("propulsion", "warp_overdrive_max")):
			return no("warp factor must be within 0..%s" % str(rt.tune("propulsion", "warp_overdrive_max")))
		var w := float(v)
		if w > float(rt.tune("propulsion", "warp_max")) and not overdrive:
			return no("above warp %s needs the overdrive armed (D-OVRD-001)" % str(rt.tune("propulsion", "warp_max")))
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
			for id: String in NAC:
				if float(rt.comp(id).get("integrity", 0.0)) < float(rt.tune("propulsion", "nac_warp_min_integrity")):
					return no("a warp nacelle is damaged below %d%%: the crews must repair it first (D-OVRD-006)" % int(float(rt.tune("propulsion", "nac_warp_min_integrity"))))
			if w > float(rt.tune("propulsion", "warp_sustained")) and high_warp_left <= 0.0:
				return no("time at high warp used up (D-DESIGN-004)")
		rt.warp.alignment = maxf(0.0, rt.warp.alignment - float(rt.tune("warp", "align_loss_per_warp")) * absf(w - warp_target))
		warp_target = w
		return ok()
	if type == "warp_overdrive_set":
		var eb := chk_bool(cmd)
		if eb != "":
			return no(eb)
		overdrive = bool(v)
		var rated := float(rt.tune("propulsion", "warp_max"))
		if not overdrive and warp_target > rated:
			warp_target = rated
		rt.event("overdrive_armed" if overdrive else "overdrive_safed", {})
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
	_stress()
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


## Warp stress (D-OVRD-002..006): see the header. Runs once per tick after the warp factor moved.
func _stress() -> void:
	var rated := float(rt.tune("propulsion", "warp_max"))
	var od := 0.0
	if warp > rated:
		od = clampf((warp - rated) / maxf(0.001, float(rt.tune("propulsion", "warp_overdrive_max")) - rated), 0.0, 1.0)
	var od_gain := od * od * float(rt.tune("propulsion", "stress_overdrive_gain"))
	var db_gain := 0.0
	if warp > 0.0:
		db_gain = (1.0 - rt.deflector.protection()) * pow(warp / rated, 2.0) * float(rt.tune("propulsion", "stress_debris_gain"))
	if od_gain > 0.0 and db_gain > 1e-9:
		stress_cause = "both"
	elif od_gain > 0.0:
		stress_cause = "overdrive"
	elif db_gain > 1e-9:
		stress_cause = "deflector"
	else:
		stress_cause = "none"
	var gain := od_gain + db_gain
	if gain > 1e-9:
		stress = minf(1.0, stress + gain)
	else:
		stress = maxf(0.0, stress - float(rt.tune("propulsion", "stress_cool")))
	var warn := float(rt.tune("propulsion", "stress_warn"))
	if not stress_warned and stress >= warn:
		stress_warned = true
		rt.event("warp_stress_high", {"cause": stress_cause})
	elif stress_warned and stress < warn * 0.5:
		stress_warned = false
	if warp > 0.0 and stress >= 1.0:
		_field_failure()
		return
	var onset := float(rt.tune("propulsion", "stress_coil_onset"))
	if warp > 0.0 and stress > onset and rt.rng.randf() < float(rt.tune("propulsion", "stress_coil_p")) * (stress - onset) / (1.0 - onset):
		_lose_coil()


func _live_coils(side: String) -> Array:
	var out: Array = []
	for i in range(1, 19):
		var id: String = rt.nacelles.coil_id(side, i)
		if rt.alive(id):
			out.append(id)
	return out


func _lose_coil() -> void:
	var side: String = NacelleSystem.SIDES[rt.rng.randi_range(0, 1)]
	var live := _live_coils(side)
	if live.is_empty():
		return
	var id: String = live[rt.rng.randi_range(0, live.size() - 1)]
	rt.cmd({"type": "damage", "target": id, "amount": 100.0})
	rt.event("nacelle_coil_failed", {"target": id, "reason": "warp stress"})


func _field_failure() -> void:
	rt.event("warp_field_failure", {"cause": stress_cause, "reason": "the warp field failed under stress; the nacelles are damaged"})
	force_downwarp("warp field failure under stress")
	var lo := float(rt.tune("propulsion", "stress_fail_nacelle_min"))
	var hi := float(rt.tune("propulsion", "stress_fail_nacelle_max"))
	for side: String in NacelleSystem.SIDES:
		rt.cmd({"type": "damage", "target": "warp_nacelle_" + side, "amount": rt.rng.randf_range(lo, hi)})
		for _i in int(rt.tune("propulsion", "stress_fail_coils")):
			var live := _live_coils(side)
			if live.is_empty():
				break
			var id: String = live[rt.rng.randi_range(0, live.size() - 1)]
			live.erase(id)
			rt.cmd({"type": "damage", "target": id, "amount": 100.0})
	stress = float(rt.tune("propulsion", "stress_after_failure"))
	stress_warned = stress >= float(rt.tune("propulsion", "stress_warn"))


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
		"overdrive": overdrive, "warp_stress": stress, "stress_cause": stress_cause,
		"warp_rated": float(rt.tune("propulsion", "warp_max")), "warp_overdrive_max": float(rt.tune("propulsion", "warp_overdrive_max")),
	}

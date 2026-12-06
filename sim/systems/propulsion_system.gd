class_name PropulsionSystem
extends ShipSystem
## Warp and impulse propulsion, nacelles and the navigational deflector.
## Warp: factor up to 9.6 (D-DESIGN-003), 9.2 sustainable (D-DESIGN-002); above 9.2 for at most 12 hours
## (D-DESIGN-004). Needs the core online in warp mode, both nacelles, fuel, and a SIF ladder below 2 (D-SIF-017).
## Nacelle power grows with the cube of the warp factor (game-sized, estimate). The shield coupling loss (up to 32% at
## maximum shield output, D-SHLD-020) is compensated by software (D3, ShieldSystem.compensation_ok) and applies only
## while compensation is off or failing. Warp collapses when the nacelles get less than half their
## power (measured against what each needs, so a zero allocation counts) or one gets next to none, when the core leaves warp mode or goes down, or when the SIF ladder demands it.
## Navigational deflector demand comes from DeflectorSystem.nav_mw (27 MW at impulse, D-NAVD-006; 80% of each running
## generator at warp, D-NAVD-008, 2 generators above warp 8 and 3 above 9.2, D-NAVD-011).
## D4: while the core carries the load at warp (core online in warp mode, warp above 0, and its setpoint times the capacity
## factors covers every consumer demand) the main impulse engine sits at hot standby (D-MODE-016); it takes over again on core loss or ejection (D-SAFE-002, event impulse_takeover).
## Impulse: fraction 0..1 of normal impulse, which is limited to 0.25 c (D-IMP-006). The SIF and IDF fields limit its
## ACCELERATION (slew rate), see SifIdfSystem.accel_ratio; only the failure ladder sets a speed limit.
## The impulse drive is a sublight drive only: set_impulse is refused while warp is set or running, engaging warp
## drops the thrust to zero, and at warp the impulse reactors can at most feed the EPS grid (hot standby above).
## Overdrive (D-OVRD-001..010, after the supplied overview of TNG Technical Manual 5.9 and 5.10): above the rated maximum 9.6 up to
## 9.975 only while armed (`warp_overdrive_set`). Warp stress (0..1) rises with the square of the way up the overdrive range
## (three times steeper above the Farpoint speed 9.8) and with a deflector that gets less than its demand at warp, and cools
## only while nothing adds to it. The computer protects the ship in steps: a warning at 50 percent, random part faults from 60
## (a coil, an injector or a plasma conduit, or a field alignment slip), a throttleback to the sustainable maximum at 80, an
## emergency shutdown at 95 (warp isolated, plasma purged for 30 s, nothing damaged). The command override (`warp_override_set`)
## switches the throttleback and shutdown off, multiplies the stress gain by 1.5 and heats the core: at 100 percent the field
## fails with one of four modes (injector timing, plasma conduit, coil instability, field control) that damages that part chain,
## never destroying a nacelle (fatal at warp); with some chance the core is stressed as well. Containment has priority over
## propulsion: a hot or failing core isolates warp whatever the override says, and core ejection stays the last resort.
## Warp is refused while a part of the chain is at or below `nac_warp_min_integrity`, so the crews must repair it.
## Commands: set_warp {value}, set_impulse {value}, warp_overdrive_set {value bool}, warp_override_set {value bool}.

const NAC := ["warp_nacelle_port", "warp_nacelle_stbd"]
const NAC_DEAD := 0.05   # shortcut: a fixed share, not a ship-file tuning value (it would change every save signature); move it there with the next ship data change

var warp: float = 0.0
var warp_target: float = 0.0
var impulse: float = 0.0
var impulse_target: float = 0.0
var nac_pf: float = 1.0   # mean delivered share of the nacelles, against what each needs
var high_warp_left: float = 0.0
var impulse_main_state: String = "active"
var coupling_loss_pct: float = 0.0
var overdrive: bool = false
var stress: float = 0.0
var stress_warned: bool = false
var stress_cause: String = "none"  # what adds stress now: none | overdrive | deflector | both
var override: bool = false  # command override: no throttleback, no shutdown, more stress (D-OVRD-008)
var throttled: bool = false  # the computer holds warp at the sustainable maximum
var shutdown_left: int = 0  # ticks of plasma purge after an emergency shutdown or a containment guard
var eject_advised: bool = false
var last_failure: Dictionary = {}  # {mode, parts, tick, core} of the latest field failure
const FAIL_MODES := ["injector_timing", "conduit_damage", "coil_instability", "field_control"]
const INJECTORS := ["warp_injector_matter_1", "warp_injector_matter_2", "warp_injector_matter_3", "warp_injector_matter_4", "warp_injector_matter_5", "warp_injector_matter_6", "warp_injector_antimatter_1", "warp_injector_antimatter_2", "warp_injector_antimatter_3"]
const CONDUITS := ["ld_warp_nacelle_port", "ld_warp_nacelle_stbd"]
const FRAME := ["warp_dilithium_frame", "warp_constrictor_upper", "warp_constrictor_lower"]


func setup(runtime: Variant) -> void:
	super.setup(runtime)
	high_warp_left = float(rt.tune("propulsion", "high_warp_ticks"))


func nacelles_ok() -> bool:
	for id: String in NAC:
		if not rt.alive(id):
			return false
	return rt.nacelles.usable()


## A nacelle that gets next to nothing of what it needs (no allocation, a cut feed) ends warp even when the other one is
## fed: the mean alone would let half the field through.
func _nacelle_dead() -> bool:
	for id: String in NAC:
		if rt.delivered(id) < NAC_DEAD:
			return true
	return false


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
			if shutdown_left > 0:
				return no("warp propulsion is isolated and the plasma is being purged: %d s left (D-OVRD-007)" % ceili(float(shutdown_left) * 0.1))
			var weak := weakest_part()
			if weak != "":
				return no("%s is damaged below %d%%: the crews must repair it first (D-OVRD-006)" % [weak, int(float(rt.tune("propulsion", "nac_warp_min_integrity")))])
			if not override and stress >= float(rt.tune("propulsion", "stress_throttle_at")) and w > float(rt.tune("propulsion", "warp_sustained")):
				return no("the computer limits warp to %s while the stress is above %d%% (override to bypass, D-OVRD-007)" % [str(rt.tune("propulsion", "warp_sustained")), int(100.0 * float(rt.tune("propulsion", "stress_throttle_at")))])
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
	if type == "warp_override_set":
		var eo := chk_bool(cmd)
		if eo != "":
			return no(eo)
		if bool(v) and not (warp > 0.0 or warp_target > 0.0):
			return no("the override only applies while warp is set")
		override = bool(v)
		rt.event("warp_override_on" if override else "warp_override_off", {})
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
		elif rt.sim.tick >= 3 and (nac_pf < float(rt.tune("propulsion", "nac_collapse_pf")) or _nacelle_dead()):  # no delivered power is known in the first ticks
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
	# and so does the power the drive gets: without it there is no thrust and the speed holds (inertia), as with no field
	var drive: float = rt.delivered("impulse_drive") if rt.sim.tick >= 3 else 1.0   # no delivered power is known in the first ticks
	impulse = move_toward(impulse, impulse_target, float(rt.tune("propulsion", "impulse_slew")) * rt.sif_idf.accel_ratio() * drive)
	# demands
	var wd := maxf(warp, warp_target)
	var raw_loss: float = float(rt.tune("shields", "warp_coupling_loss")) * rt.shields.output_level
	var coupling: float = 1.0 if rt.shields.compensation_ok() else 1.0 - raw_loss
	coupling_loss_pct = 0.0 if rt.shields.compensation_ok() else 100.0 * raw_loss
	var nac_mw := float(rt.tune("propulsion", "nac_idle_mw"))
	if wd > 0.0:
		nac_mw += float(rt.tune("propulsion", "nac_mw_max")) * pow(wd / float(rt.tune("propulsion", "warp_max")), float(rt.tune("propulsion", "nac_exponent"))) / coupling
	var pf_sum := 0.0   # each nacelle against its own requirement: a zero allocation or a severed feed counts as no power
	for id: String in NAC:
		rt.set_demand(id, nac_mw)
		pf_sum += rt.delivered(id)
	nac_pf = pf_sum / float(NAC.size())
	var nav_mw: float = rt.deflector.nav_mw(wd)
	rt.set_demand("nav_deflector", nav_mw)
	rt.set_demand("impulse_drive", float(rt.tune("propulsion", "impulse_idle_mw")) + impulse * float(rt.tune("propulsion", "impulse_max_mw")))
	_impulse_standby()  # last: it needs the demands of this tick


## Stress gained per tick at warp factor `w` from the overdrive alone: zero up to the rated maximum, quadratic above it and
## steeper above the Farpoint speed (D-OVRD-002, D-OVRD-009).
func overdrive_gain(w: float) -> float:
	var rated := float(rt.tune("propulsion", "warp_max"))
	var top := float(rt.tune("propulsion", "warp_overdrive_max"))
	if w <= rated:
		return 0.0
	var od := clampf((w - rated) / maxf(0.001, top - rated), 0.0, 1.0)
	var g := od * od * float(rt.tune("propulsion", "stress_overdrive_gain"))
	var knee := float(rt.tune("propulsion", "knee_warp"))
	if w > knee:
		g *= 1.0 + (float(rt.tune("propulsion", "knee_gain_mult")) - 1.0) * clampf((w - knee) / maxf(0.001, top - knee), 0.0, 1.0)
	return g


## The first part of the warp chain at or below the lockout integrity ("" when all are fine).
func weakest_part() -> String:
	var lim := float(rt.tune("propulsion", "nac_warp_min_integrity"))
	for group: Array in [NAC, CONDUITS, INJECTORS, FRAME]:
		for id: String in group:
			if float(rt.comp(id).get("integrity", 100.0)) <= lim:
				return id
	return ""


## Warp stress, the computer's protection steps and the containment guard: see the header. Once per tick after the warp moved.
func _stress() -> void:
	var rated := float(rt.tune("propulsion", "warp_max"))
	if shutdown_left > 0:
		shutdown_left -= 1
	var core_state: String = str(rt.comp("warp_core").get("state", ""))
	var failing := core_state == "containment_failing" or core_state == "breach"
	if failing and not eject_advised:
		eject_advised = true
		rt.event("core_eject_advised", {"reason": "containment is failing: ejecting the core is the last resort (D-SAFE-002)"})
	elif not failing:
		eject_advised = false
	if warp <= 0.0 and warp_target <= 0.0 and override:
		override = false
		rt.event("warp_override_off", {"reason": "warp ended"})
	var od_gain := overdrive_gain(warp)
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
	if override and warp > 0.0:
		gain *= float(rt.tune("propulsion", "override_gain_mult"))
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
	var throttle_at := float(rt.tune("propulsion", "stress_throttle_at"))
	if throttled and stress < throttle_at * 0.75:
		throttled = false
	if warp <= 0.0 and warp_target <= 0.0:
		return
	# containment has priority over propulsion, override or not (D-OVRD-010)
	if override and warp > rated and stress > 0.0:
		rt.cmd({"type": "add_heat", "target": "warp_core", "amount": float(rt.tune("propulsion", "override_core_heat")) * stress})
	_containment_guard()
	if warp <= 0.0 and warp_target <= 0.0:
		return
	if not override:
		if stress >= float(rt.tune("propulsion", "stress_shutdown_at")):
			rt.event("warp_emergency_shutdown", {"cause": stress_cause, "reason": "the computer isolated warp propulsion, closed the injectors and vented the plasma"})
			force_downwarp("emergency shutdown: stress at the limit")
			shutdown_left = int(rt.tune("propulsion", "shutdown_ticks"))
			stress = throttle_at
			stress_warned = true
			throttled = false
			return
		var cap := float(rt.tune("propulsion", "warp_sustained"))
		if stress >= throttle_at:
			throttled = true
			if warp_target > cap:
				warp_target = cap
				rt.event("warp_throttleback", {"to": cap, "cause": stress_cause})
	if warp > 0.0 and stress >= 1.0:
		field_failure()
		return
	var onset := float(rt.tune("propulsion", "stress_coil_onset"))
	if warp > 0.0 and stress > onset and rt.rng.randf() < float(rt.tune("propulsion", "stress_coil_p")) * (stress - onset) / (1.0 - onset):
		_minor_fault()


## The computer isolates warp when the core is too hot or failing, whatever the override says; ejection is then the last resort.
func _containment_guard() -> void:
	var c: Dictionary = rt.comp("warp_core")
	var st: String = str(c.get("state", ""))
	var failing := st == "containment_failing" or st == "breach"
	var hot := float(c.get("temp", 0.0)) >= float(rt.tune("propulsion", "containment_guard_temp"))
	if (failing or hot) and (warp > 0.0 or warp_target > 0.0):
		rt.event("containment_guard", {"reason": "the core is %s: warp propulsion isolated" % ("failing" if failing else "too hot")})
		force_downwarp("containment unsafe: warp isolated")
		shutdown_left = int(rt.tune("propulsion", "shutdown_ticks"))
		override = false


func _live_coils(side: String) -> Array:
	var out: Array = []
	for i in range(1, 19):
		var id: String = rt.nacelles.coil_id(side, i)
		if rt.alive(id):
			out.append(id)
	return out


func _hit(id: String, amount: float) -> void:
	rt.cmd({"type": "damage", "target": id, "amount": amount})


func _kill_coil(side: String) -> String:
	var live := _live_coils(side)
	if live.is_empty():
		return ""
	var id: String = live[rt.rng.randi_range(0, live.size() - 1)]
	_hit(id, 100.0)
	return id


## A random fault above the coil onset: a coil, an injector, a plasma conduit or a field alignment slip (D-OVRD-005).
func _minor_fault() -> void:
	var mode: String = FAIL_MODES[rt.rng.randi_range(0, FAIL_MODES.size() - 1)]
	var lo := float(rt.tune("propulsion", "fault_minor_min"))
	var hi := float(rt.tune("propulsion", "fault_minor_max"))
	var target := ""
	match mode:
		"coil_instability":
			target = _kill_coil(NacelleSystem.SIDES[rt.rng.randi_range(0, 1)])
		"injector_timing":
			target = INJECTORS[rt.rng.randi_range(0, INJECTORS.size() - 1)]
			_hit(target, rt.rng.randf_range(lo, hi))
		"conduit_damage":
			target = CONDUITS[rt.rng.randi_range(0, 1)]
			_hit(target, rt.rng.randf_range(lo, hi))
		_:
			target = "warp_dilithium_frame"
			rt.warp.alignment = maxf(0.0, rt.warp.alignment - 0.15)
	rt.event("warp_fault", {"mode": mode, "target": target, "reason": "warp stress"})


## The field fails (D-OVRD-006): warp drops and one failure mode damages its part chain. `mode` "" picks one at random; tests pass one.
## With the override on, the core is stressed as well with some chance (D-OVRD-010).
func field_failure(mode: String = "") -> void:
	if mode == "":
		mode = FAIL_MODES[rt.rng.randi_range(0, FAIL_MODES.size() - 1)]
	var lo := float(rt.tune("propulsion", "stress_fail_part_min"))
	var hi := float(rt.tune("propulsion", "stress_fail_part_max"))
	var parts: Array = []
	match mode:
		"injector_timing":
			var pool: Array = INJECTORS.duplicate()
			for _i in 3:
				var id: String = pool.pop_at(rt.rng.randi_range(0, pool.size() - 1))
				_hit(id, rt.rng.randf_range(lo, hi))
				parts.append(id)
		"conduit_damage":
			var id: String = CONDUITS[rt.rng.randi_range(0, 1)]
			_hit(id, rt.rng.randf_range(lo, hi))
			parts.append(id)
		"coil_instability":
			for side: String in NacelleSystem.SIDES:
				_hit("warp_nacelle_" + side, rt.rng.randf_range(float(rt.tune("propulsion", "stress_fail_nacelle_min")), float(rt.tune("propulsion", "stress_fail_nacelle_max"))))
				parts.append("warp_nacelle_" + side)
				for _i in int(rt.tune("propulsion", "stress_fail_coils")):
					var cid := _kill_coil(side)
					if cid != "":
						parts.append(cid)
		_:
			mode = "field_control"
			for id: String in FRAME:
				_hit(id, rt.rng.randf_range(lo, hi))
				parts.append(id)
	var core_hit := false
	if override and rt.rng.randf() < float(rt.tune("propulsion", "core_stress_chance")):
		core_hit = true
		_hit("warp_core", rt.rng.randf_range(float(rt.tune("propulsion", "core_stress_damage_min")), float(rt.tune("propulsion", "core_stress_damage_max"))))
		rt.cmd({"type": "add_heat", "target": "warp_core", "amount": float(rt.tune("propulsion", "core_stress_heat"))})
		parts.append("warp_core")
	last_failure = {"mode": mode, "parts": parts, "tick": rt.sim.tick, "core": core_hit}
	rt.event("warp_field_failure", {"mode": mode, "cause": stress_cause, "core": core_hit, "reason": "the warp field failed under stress (%s)" % mode})
	force_downwarp("warp field failure under stress")
	override = false
	stress = float(rt.tune("propulsion", "stress_after_failure"))
	stress_warned = stress >= float(rt.tune("propulsion", "stress_warn"))
	throttled = false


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
		"overdrive": overdrive, "warp_stress": stress, "stress_cause": stress_cause, "override": override, "throttled": throttled,
		"shutdown_left": shutdown_left, "eject_advised": eject_advised, "last_failure": last_failure.duplicate(true),
		"warp_sustained": float(rt.tune("propulsion", "warp_sustained")),
		"warp_rated": float(rt.tune("propulsion", "warp_max")), "warp_overdrive_max": float(rt.tune("propulsion", "warp_overdrive_max")),
	}

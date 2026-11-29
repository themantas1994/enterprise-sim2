class_name EnvironmentSystem
extends ShipSystem
## Environment and fire suppression (ADR 0003, 12.2 to 12.4 and 16.2).
## Life support: two parallel primary systems on a 96 hour duty cycle (D-ENVS-001, D-ENVS-003), a reserve set that carries
## up to 50 percent for up to 24 hours (D-ENVS-004), Class M atmosphere of 26 C and 101 kPa (D-ENVS-005). The supply is the
## delivered share of the life_support consumer times the supply limit (Reduced Power: at most 50 percent, D-MODE-025).
## Atmosphere quality follows the supply; reserve and shelter times beyond the quoted ones are game-sized (D-ENVS-012).
## Gravity: 4 generator networks (D-ENVS-007); when the EPS fails the stator holds about 0.8 g for 240 minutes, then falls
## (D-ENVS-008). Shelters supply 36 hours (D-ENVS-006, D-ENVS-010).
## Fire: a containment forcefield seals a fire from oxygen (D-FIRE-001), isolation doors and forcefields hold a larger fire
## (D-FIRE-002, closed automatically in Red Alert, D-MODE-021), venting to vacuum only after evacuation unless the captain
## orders it (D-FIRE-003). Growth, spread and suppression rates are game-sized (D-FIRE-005).
## Commands: env_system_set {value a|b}, env_reserve_set {value bool}, env_limit_set {value 0.5..1}, shelter_order {value bool},
## fire_contain {zone}, fire_isolate {zone, value bool}, fire_vent {zone, co_order?}. Hook: fire_ignite(zone, level).

const ZONES := ["saucer", "engineering", "nacelles"]
const SYSTEMS := {"a": "env_primary_a", "b": "env_primary_b"}
const LS := "life_support"

var active_system: String = "a"
var cycle_left: int = 0
var reserve_on: bool = false
var reserve_left: int = 0
var quality: float = 1.0
var support: float = 1.0
var gravity_sync: bool = true
var gravity_left: int = 0
var evacuated: bool = false
var shelter_ordered: bool = false
var shelter_left: int = 0
var _evac_left: int = 0
var fire: Dictionary = {}
var vent_loss: float = 0.0


func setup(runtime: Variant) -> void:
	super.setup(runtime)
	cycle_left = int(float(rt.tune("environment", "cycle_h")) * float(rt.tune("fuel", "ticks_per_hour")))
	reserve_left = int(float(rt.tune("environment", "reserve_h")) * float(rt.tune("fuel", "ticks_per_hour")))
	gravity_left = int(float(rt.tune("environment", "gravity_h")) * float(rt.tune("fuel", "ticks_per_hour")))
	shelter_left = int(float(rt.tune("environment", "shelter_h")) * float(rt.tune("fuel", "ticks_per_hour")))
	for z: String in ZONES:
		fire[z] = {"level": 0.0, "contained": false, "isolated": false, "vented": false}


func fire_ignite(zone: String, level: float) -> void:
	if fire.has(zone):
		fire[zone]["level"] = clampf(level, 0.0, 1.0)
		rt.event("fire", {"zone": zone, "level": level})


func _sys_ok(key: String) -> bool:
	return rt.alive(SYSTEMS[key])


func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	var v: Variant = cmd.get("value", null)
	match type:
		"env_system_set":
			var e1 := chk_str(cmd, "value", SYSTEMS.keys())
			if e1 != "":
				return no(e1)
			if not _sys_ok(v):
				return no("primary system %s has failed (D-ENVS-001)" % v)
			if v != active_system:
				active_system = v
				cycle_left = int(float(rt.tune("environment", "cycle_h")) * float(rt.tune("fuel", "ticks_per_hour")))
				rt.event("env_switch", {"system": v})
			return ok()
		"env_reserve_set":
			var e2 := chk_bool(cmd)
			if e2 != "":
				return no(e2)
			var want: bool = v
			if want and reserve_left <= 0:
				return no("the reserve system is spent (D-ENVS-004)")
			if want and not rt.alive("env_reserve"):
				return no("the reserve system has failed")
			reserve_on = want
			return ok()
		"env_limit_set":
			var e3 := chk_num(cmd, "value", 0.5, 1.0)
			if e3 != "":
				return no(e3 + " (D-MODE-025)")
			if rt.modes.mode == "reduced_power" and float(v) > 0.5:
				return no("Reduced Power caps the environment at 50% (D-MODE-025)")
			rt.modes.env_limit = float(v)
			return ok()
		"shelter_order":
			var e4 := chk_bool(cmd)
			if e4 != "":
				return no(e4)
			var on: bool = v
			shelter_ordered = on
			_evac_left = int(rt.tune("environment", "evac_ticks")) if on else 0
			if not on:
				evacuated = false
			rt.event("shelter_order", {"value": on})
			return ok()
		"fire_contain", "fire_isolate", "fire_vent":
			return _fire_cmd(type, cmd)
	return null


func _fire_cmd(type: String, cmd: Dictionary) -> Dictionary:
	var ez := chk_str(cmd, "zone", ZONES)
	if ez == "" and type == "fire_isolate":
		ez = chk_bool(cmd)
	if ez == "" and type == "fire_vent":
		ez = chk_bool(cmd, "co_order", false)
	if ez != "":
		return no(ez)
	var z: String = cmd["zone"]
	var f: Dictionary = fire[z]
	match type:
		"fire_contain":
			if float(f["level"]) <= 0.0:
				return no("no fire in that zone")
			f["contained"] = true
			return ok()
		"fire_isolate":
			f["isolated"] = cmd["value"]
			return ok()
	if not evacuated and not bool(cmd.get("co_order", false)):
		return no("venting needs a finished evacuation or the captain's order (D-FIRE-003)")
	f["vented"] = true
	f["level"] = 0.0
	vent_loss += float(rt.tune("environment", "vent_kpa_loss"))
	rt.event("fire_vented", {"zone": z})
	return ok()


func update(_snap: Dictionary) -> void:
	_life_support()
	_gravity()
	_shelters()
	_fires()


func _life_support() -> void:
	var limit: float = rt.modes.effective_env_limit()
	if absf(float(rt.comp(LS).get("allocation", 1.0)) - limit) > 1e-9:
		rt.cmd({"type": "set_allocation", "target": LS, "value": limit})
	cycle_left -= 1
	if not _sys_ok(active_system) or cycle_left <= 0:
		var other := "b" if active_system == "a" else "a"
		if _sys_ok(other):
			active_system = other
			cycle_left = int(float(rt.tune("environment", "cycle_h")) * float(rt.tune("fuel", "ticks_per_hour")))
			rt.event("env_switch", {"system": other, "reason": "duty cycle or failure (D-ENVS-003)"})
		elif cycle_left <= 0:
			cycle_left = 0
	var base: float = rt.pf(LS) * limit if _sys_ok(active_system) else 0.0
	if reserve_on and reserve_left > 0 and rt.alive("env_reserve"):
		reserve_left -= 1
		base = maxf(base, float(rt.tune("environment", "reserve_capacity")))
		if reserve_left <= 0:
			reserve_on = false
			rt.event("reserve_spent", {})
	support = clampf(base, 0.0, 1.0)
	var need := float(rt.tune("environment", "need_share"))
	var fire_load := 0.0
	for z: String in ZONES:
		fire_load += float(fire[z]["level"])
	var target := clampf(support / need, 0.0, 1.0) * (1.0 - float(rt.tune("environment", "fire_air_cost")) * minf(1.0, fire_load))
	if target < quality:
		quality = maxf(target, quality - float(rt.tune("environment", "quality_fall")))
	else:
		quality = minf(target, quality + float(rt.tune("environment", "quality_rise")))


func _gravity() -> void:
	gravity_sync = rt.pf(LS) >= float(rt.tune("environment", "gravity_pf"))
	if gravity_sync:
		gravity_left = int(float(rt.tune("environment", "gravity_h")) * float(rt.tune("fuel", "ticks_per_hour")))
	elif gravity_left > 0:
		gravity_left -= 1


func _shelters() -> void:
	if shelter_ordered and not evacuated:
		_evac_left -= 1
		if _evac_left <= 0:
			evacuated = true
			rt.event("evacuated", {})
	elif evacuated and shelter_left > 0:
		shelter_left -= 1


func _fires() -> void:
	var red: bool = rt.modes.eff_mode() == "red_alert"
	for z: String in ZONES:
		var f: Dictionary = fire[z]
		if red and not f["isolated"]:
			f["isolated"] = true  # Red Alert closes isolation doors and forcefields (D-MODE-021)
		var lv := float(f["level"])
		if lv <= 0.0:
			f["contained"] = false
			continue
		var growth := float(rt.tune("environment", "fire_growth"))
		if f["contained"]:
			lv -= float(rt.tune("environment", "fire_cool"))  # sealed from oxygen, cools until below ignition (D-FIRE-001)
		elif f["isolated"]:
			lv += growth * float(rt.tune("environment", "isolated_growth_share")) - float(rt.tune("environment", "fire_burnout"))
		else:
			lv += growth
		f["level"] = clampf(lv, 0.0, 1.0)
		if f["level"] > float(rt.tune("environment", "damage_level")):
			rt.cmd({"type": "damage", "target": "fire_zone_" + z, "amount": float(rt.tune("environment", "fire_damage"))})


func section() -> Dictionary:
	var g_ok := 1.0 if rt.pf(LS) >= float(rt.tune("environment", "gravity_pf")) else (float(rt.tune("environment", "gravity_residual_g")) if gravity_left > 0 else 0.0)
	var gs := 0.0
	var gb := 0.0
	for id: String in ["gravity_saucer_1", "gravity_saucer_2"]:
		gs += 0.5 if rt.alive(id) else 0.0
	for id: String in ["gravity_battle_1", "gravity_battle_2"]:
		gb += 0.5 if rt.alive(id) else 0.0
	var tph := float(rt.tune("fuel", "ticks_per_hour"))
	var fz := {}
	for z: String in ZONES:
		fz[z] = fire[z].duplicate()
	var kpa := maxf(0.0, float(rt.tune("environment", "kpa")) * (0.5 + 0.5 * quality) - vent_loss)
	return {
		"class": "M", "kpa": kpa, "temp_c": float(rt.tune("environment", "temp_c")),
		"o2_pct": float(rt.tune("environment", "o2_pct")) * quality, "quality": quality, "support_pct": support * 100.0,
		"active_system": active_system, "cycle_h_left": float(cycle_left) / tph, "reserve_on": reserve_on,
		"reserve_h_left": float(reserve_left) / tph, "gravity_g": {"saucer": gs * g_ok, "battle": gb * g_ok},
		"gravity_sync": gravity_sync, "gravity_h_left": float(gravity_left) / tph, "evacuated": evacuated, "evacuating": shelter_ordered and not evacuated,
		"shelter_h_left": float(shelter_left) / tph, "fire": fz,
	}


func sections() -> Dictionary:
	return {"environment": section()}

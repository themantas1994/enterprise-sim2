class_name DeflectorBeamModel
extends RefCounted
## Phase 9 A7: the pure model of the navigational deflector beam strip. `view(snap, prev, opts)` turns `ship.deflector`, `ship.propulsion`,
## `ship.fuel` (Bussard), `ship.tractor` and the deflector components into what DeflectorView draws. No nodes, never throws, the empty
## snapshot gives a valid idle still picture. `opts` {reduced, degraded, hidden} are the view's switches: reduced motion keeps every shape
## but takes away flicker, particles and the moving chevrons; degraded (PerfGuard latched) takes away flicker and particles; hidden takes
## away particles. Values from the manual: 3 generators (D-NAVD-008), steering up to 7.2 degrees (D-NAVD-012), blind line about 55 percent
## of output (D-NAVD-010) and its narrow-mode shift to 70 percent (D-NAVD-015, estimate). Tuning constants: ledger rows D-ANIM-060 to D-ANIM-064.

const GENS := 3
const GEN_IDS := ["navdef_gen_1", "navdef_gen_2", "navdef_gen_3"]
const SENSOR_IDS := ["sensor_subspace", "sensor_gravimetric", "sensor_longrange"]
const STEER_MAX_DEG := 7.2                 # D-NAVD-012
const BLIND_WIDE_PCT := 55.0               # D-NAVD-010
const BLIND_NARROW_PCT := 70.0             # D-NAVD-015 (wide limit plus the 15 point narrow bonus of the ship file)
const STRESS_MARGIN_PCT := 10.0            # D-ANIM-060: output within this many points below the blind line shows as stressed
const BEAM_LEN_MIN := 0.25                 # D-ANIM-061: beam length and width at 0 percent output (fractions of the maximum)
const BEAM_W_MIN := 0.12
const NARROW_WIDTH_K := 0.6                # D-ANIM-061: narrow sensor mode narrows the drawn beam
const TILT_GAIN := 2.5                     # D-ANIM-062: drawn tilt is the steering angle times this (7.2 degrees would barely show)
const BUSSARD_PARTICLES := 8               # D-ANIM-063 (the compact strip allows 10)
const BUSSARD_CHEVRONS := 3                # D-ANIM-063
const TREND_EPS := 0.5                     # D-ANIM-064: output change in points that counts as rising or falling


static func view(snap: Dictionary, prev: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var d := StripUtil.section(snap, "deflector")
	var empty := d.is_empty()
	var gens_on := clampi(int(StripUtil.num(d.get("gens_on", 0))), 0, GENS)
	var out := clampf(StripUtil.num(d.get("output_pct", 0.0)), 0.0, 100.0)
	var mode := "narrow" if StripUtil.text(d.get("sensor_mode", "wide")) == "narrow" else "wide"
	var limit := BLIND_NARROW_PCT if mode == "narrow" else BLIND_WIDE_PCT
	var steer := clampf(StripUtil.num(d.get("steer_deg", 0.0)), -STEER_MAX_DEG, STEER_MAX_DEG)
	var blind := StripUtil.flag(d.get("blind", false))

	var gens: Array = []
	var lost_gens := 0
	for i in GENS:
		var st := "off"
		if StripUtil.dead(StripUtil.comp(snap, GEN_IDS[i])):
			st = "lost"
			lost_gens += 1
		elif i < gens_on:
			st = "on"
		gens.append({"i": i, "state": st})

	var sens_in := StripUtil.dict(d.get("sensors", {}))
	var sensors: Array = []
	var blind_count := 0
	for id: String in SENSOR_IDS:
		var e := StripUtil.dict(sens_in.get(id, {}))
		var status := "unknown"
		var usable := false
		if not e.is_empty():
			usable = StripUtil.flag(e.get("usable", false))
			if usable:
				status = "ok" if StripUtil.num(e.get("quality", 1.0), 1.0) >= 0.999 else "degraded"
			elif out > limit and id != "sensor_longrange":
				status = "blind"
				blind_count += 1
			else:
				status = "lost"
		sensors.append({"id": id, "status": status, "quality": clampf(StripUtil.num(e.get("quality", 0.0)), 0.0, 1.0), "hollow": not usable})

	var nav_dead := StripUtil.dead(StripUtil.comp(snap, "nav_deflector"))
	var state := "normal"
	if nav_dead or lost_gens >= GENS:
		state = "lost"
	elif blind or lost_gens > 0 or blind_count > 0:
		state = "failed"
	elif gens_on > 0 and out >= limit - STRESS_MARGIN_PCT:
		state = "stressed"
	elif gens_on == 0:
		state = "idle"

	var f := StripUtil.section(snap, "fuel")
	var bussard_on := StripUtil.flag(f.get("bussard_on", false))
	var reduced := StripUtil.flag(opts.get("reduced", false))
	var degraded := StripUtil.flag(opts.get("degraded", false))
	var hidden := StripUtil.flag(opts.get("hidden", false))
	var calm := reduced or degraded
	var frac := out / 100.0
	var beam_on := gens_on > 0 and state != "lost"
	var width_k := NARROW_WIDTH_K if mode == "narrow" else 1.0
	var prev_out := StripUtil.num(StripUtil.section(prev, "deflector").get("output_pct", out), out)
	var trend := 0
	if not StripUtil.section(prev, "deflector").is_empty():
		if out - prev_out > TREND_EPS:
			trend = 1
		elif prev_out - out > TREND_EPS:
			trend = -1
	return {
		"empty": empty, "state": state, "gens_on": gens_on, "gens": gens, "lost_gens": lost_gens,
		"out": out, "limit": limit, "mode": mode, "blind": blind, "blind_count": blind_count, "sensors": sensors,
		"beam_len": lerpf(BEAM_LEN_MIN, 1.0, frac) if beam_on else 0.0,
		"beam_w": lerpf(BEAM_W_MIN, 1.0, frac) * width_k if beam_on else 0.0,
		"steer": steer, "steer_frac": steer / STEER_MAX_DEG, "tilt_deg": steer * TILT_GAIN, "trend": trend,
		"warp": StripUtil.num(StripUtil.section(snap, "propulsion").get("warp", 0.0)),
		"bussard": {"on": bussard_on, "rate": StripUtil.num(f.get("bussard_rate_m3h", 0.0)), "tank": StripUtil.num(f.get("bussard_tank_m3", 0.0)), "chevrons": BUSSARD_CHEVRONS},
		"tractor_held": StripUtil.flag(StripUtil.section(snap, "tractor").get("held", false)),
		"motion": not reduced,
		"flicker": not calm and not hidden and (state == "stressed" or state == "failed"),
		"particles": BUSSARD_PARTICLES if bussard_on and not calm and not hidden else 0,
	}

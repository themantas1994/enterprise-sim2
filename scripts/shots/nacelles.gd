extends RefCounted
## Phase 9 A6 shots (scripts/shoot_phase9.gd contract): the nacelle, injector and warp field strip. Patches use ship.nacelles and
## ship.propulsion.warp field names.


static func _side(over: Dictionary = {}) -> Dictionary:
	var s := {"attached": true, "coils_ok": 18, "inj_hz": 50.0, "inj_open_ns": 40.0, "inj_alarm": false, "injectors_closed": false, "plasma_flow": 0.8, "coil_heat": 0.2, "wear": 0.0}
	s.merge(over, true)
	return s


static func _n(port: Dictionary, stbd: Dictionary, warp: float, top: Dictionary = {}) -> Dictionary:
	var nac := {"shape": "intact", "retune": "none", "port": _side(port), "stbd": _side(stbd)}
	nac.merge(top, true)
	return {"ship": {"nacelles": nac, "propulsion": {"warp": warp}}}


static func entries() -> Array:
	var out: Array = []
	var still := {"inj_hz": 0.0, "inj_open_ns": 0.0, "plasma_flow": 0.0, "coil_heat": 0.0}
	var states := {
		"idle": _n(still, still, 0.0),
		"normal": _n({}, {}, 7.0),
		"stressed": _n({"coils_ok": 14, "coil_heat": 0.7, "inj_alarm": true, "inj_open_ns": 56.0}, {"coil_heat": 0.65}, 8.0),
		"failed": _n({"coils_ok": 6, "coil_heat": 0.95, "inj_alarm": true, "inj_open_ns": 60.0}, {"coils_ok": 12}, 5.0),
		"lost": _n({"attached": false, "coils_ok": 0, "plasma_flow": 0.0, "inj_hz": 0.0, "inj_open_ns": 0.0}, {}, 0.0, {"shape": "altered"}),
		"torn": _n({"attached": false, "coils_ok": 0, "plasma_flow": 0.0, "inj_hz": 0.0, "inj_open_ns": 0.0}, {}, 6.0, {"shape": "torn"}),
		"warp_9": _n({"inj_hz": 50.0, "inj_open_ns": 53.0}, {"inj_hz": 50.0, "inj_open_ns": 53.0, "plasma_flow": 1.0}, 9.5),
		"warp_2": _n({"inj_hz": 30.0, "inj_open_ns": 25.0, "plasma_flow": 0.3}, {"inj_hz": 30.0, "inj_open_ns": 25.0, "plasma_flow": 0.3}, 2.0),
		"injectors_closed": _n({"injectors_closed": true, "inj_hz": 0.0, "inj_open_ns": 0.0, "plasma_flow": 0.0}, {}, 0.0),
		"retuning": _n({}, {}, 0.0, {"shape": "altered", "retune": "retuning"}),
	}
	for n: String in states:
		out.append({"panel": "nacelles", "name": n, "patch": states[n]})
	out.append({"panel": "nacelles", "name": "reduced_motion", "patch": states["stressed"], "reduced_motion": true})
	out.append({"panel": "nacelles", "name": "degraded", "patch": states["stressed"], "degraded": true})
	return out

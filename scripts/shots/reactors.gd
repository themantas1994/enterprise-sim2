extends RefCounted
## Phase 9 A3 shots: the fusion reactor strip of the Impulse panel.


static func _group(prefix: String, n: int, state: String, out_mw: float, rated: float, failed: Array = []) -> Dictionary:
	var engines: Array = []
	var work := 0
	for i in range(1, n + 1):
		var bad := failed.has(i)
		var names := {"startup": "starting", "online": "online", "overload": "overload", "standby": "standby"}
		var st: String = "failed" if bad else str(names.get(state, "cold"))
		if state == "online" and out_mw > rated * float(n - failed.size()) / float(n) and not bad:
			st = "overload"
		engines.append({"id": "%s_eng_%d" % [prefix, i], "state": st, "integrity": 0.0 if bad else 100.0, "ok": not bad})
		if not bad:
			work += 1
	return {"engines": engines, "working": work, "total": n, "scale": float(work) / float(n), "state": state, "output_mw": out_mw, "rated_mw": rated * float(work) / float(n)}


static func _reactors(main: Dictionary, s1: Dictionary, s2: Dictionary, spares: String, aux1: String, aux2: String = "off") -> Dictionary:
	var sp: Array = []
	for i in range(1, 5):
		sp.append({"id": "spare_chamber_%d" % i, "state": spares, "integrity": 100.0})
	return {"ship": {"reactors": {"impulse_main": main, "impulse_saucer_1": s1, "impulse_saucer_2": s2, "spares": sp,
		"aux": {"aux_fusion_1": {"state": aux1, "output_mw": 120.0 if aux1 == "online" else 0.0, "rated_mw": 150.0},
			"aux_fusion_2": {"state": aux2, "output_mw": 0.0, "rated_mw": 150.0}}}}}


static func entries() -> Array:
	var cold1 := _group("impulse_saucer_1", 2, "cold", 0.0, 800.0)
	var cold2 := _group("impulse_saucer_2", 2, "cold", 0.0, 800.0)
	var stby1 := _group("impulse_saucer_1", 2, "standby", 0.0, 800.0)
	var stby2 := _group("impulse_saucer_2", 2, "standby", 0.0, 800.0)
	var on1 := _group("impulse_saucer_1", 2, "online", 700.0, 800.0)
	var on2 := _group("impulse_saucer_2", 2, "online", 700.0, 800.0)
	var normal := _reactors(_group("impulse_main", 4, "online", 900.0, 1200.0), stby1, stby2, "hot_standby", "online")
	var over := _reactors(_group("impulse_main", 4, "online", 1450.0, 1200.0), stby1, stby2, "hot_standby", "online")
	return [
		{"panel": "impulse", "name": "idle", "patch": _reactors(_group("impulse_main", 4, "cold", 0.0, 1200.0), cold1, cold2, "standby", "off")},
		{"panel": "impulse", "name": "starting", "patch": _reactors(_group("impulse_main", 4, "startup", 0.0, 1200.0), cold1, cold2, "standby", "off")},
		{"panel": "impulse", "name": "normal", "patch": normal},
		{"panel": "impulse", "name": "red_alert_all_running", "patch": _reactors(_group("impulse_main", 4, "online", 1100.0, 1200.0), on1, on2, "hot_standby", "online", "online")},
		{"panel": "impulse", "name": "engine_lost", "prev": normal, "patch": _reactors(_group("impulse_main", 4, "online", 800.0, 1200.0, [3]), stby1, stby2, "hot_standby", "online")},
		{"panel": "impulse", "name": "overload", "patch": over},
		{"panel": "impulse", "name": "overload_reduced_motion", "patch": over, "reduced_motion": true},
		{"panel": "impulse", "name": "overload_degraded", "patch": over, "degraded": true},
		{"panel": "impulse", "name": "group_failed", "patch": _reactors(_group("impulse_main", 4, "online", 0.0, 1200.0, [1, 2, 3, 4]), stby1, stby2, "standby", "failed")},
		{"panel": "impulse", "name": "group_lost_breach", "patch": _reactors(_group("impulse_main", 4, "breach", 0.0, 1200.0), stby1, stby2, "failed", "off")},
	]

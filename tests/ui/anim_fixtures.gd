extends RefCounted
## Phase 8 fixtures: a minimal valid snapshot (healthy running core at Warp 9.0) in the shape of SimHost.snapshot, with the
## ids the animation tests use. PLACEHOLDER values for tests; not ship data.


static func comp(kind: String, state: String = "ok", over: Dictionary = {}) -> Dictionary:
	var c := {"kind": kind, "state": state, "power": 0.0, "temp": 35.0, "integrity": 100.0, "efficiency": 1.0, "load": 0.0}
	c.merge(over, true)
	return c


static func warp(over: Dictionary = {}) -> Dictionary:
	var w := {
		"stage": "online", "stalled": "", "chamber_k": 3.0e6, "pressure_kpa": 72000.0, "ratio": 2.2, "ratio_target": 2.2,
		"ratio_auto": true, "alignment": 0.99, "mode": "power", "setpoint": 1.0, "cap": 0.9, "matter_usable": 6,
		"antimatter_usable": 3, "field_pct": 98.0, "fault_active": false, "forcefield_on": true, "forcefield": 1.0,
		"eject_ready": true, "breach": "", "step": 3, "auto_eject": false,
	}
	w.merge(over, true)
	return w


static func loop(over: Dictionary = {}) -> Dictionary:
	var l := {"level": 96.0, "flow": 1.0, "leak_rate": 0.0, "isolated": false, "refilling": false}
	l.merge(over, true)
	return l


static func _deep(a: Dictionary, b: Dictionary) -> Dictionary:
	for k: Variant in b:
		if a.has(k) and typeof(a[k]) == TYPE_DICTIONARY and typeof(b[k]) == TYPE_DICTIONARY:
			a[k] = _deep(a[k], b[k])
		else:
			a[k] = b[k]
	return a


## A snapshot; `over` is merged into it per key, nested dictionaries merged key by key (so a test names only the field it changes).
static func snap(over: Dictionary = {}) -> Dictionary:
	var s := {
		"tick": 100, "alert": "green", "events": [],
		"components": {
			"warp_core": comp("producer", "online", {"power": 4000.0, "load": 0.9}),
			"eps_trunk_a": comp("conduit", "ok", {"power": 2000.0, "load": 0.5}),
			"eps_trunk_b": comp("conduit", "ok", {"power": 1900.0, "load": 0.47}),
			"eps_sub_nacelle": comp("conduit", "ok", {"power": 1800.0, "load": 0.8}),
			"ld_bussard_collector_stbd": comp("conduit", "ok", {"power": 100.0, "load": 0.3}),
			"coolant_core": comp("store", "ok", {"charge": 96.0}),
			"coolant_eps": comp("store", "ok", {"charge": 96.0}),
		},
		"ship": {
			"warp": warp(),
			"coolant": {"reserve": 150.0, "coolant_core": loop(), "coolant_eps": loop()},
			"nacelles": {
				"shape": "stable", "retune": 0.0,
				"port": {"attached": true, "coils_ok": 4, "inj_hz": 20.0, "inj_open_ns": 1.0, "inj_alarm": false, "injectors_closed": false, "plasma_flow": 0.7, "coil_heat": 0.2, "wear": 0.0},
				"stbd": {"attached": true, "coils_ok": 4, "inj_hz": 20.0, "inj_open_ns": 1.0, "inj_alarm": false, "injectors_closed": false, "plasma_flow": 0.7, "coil_heat": 0.2, "wear": 0.0},
			},
			"propulsion": {"warp": 9.0, "warp_target": 9.0, "impulse": 0.0, "impulse_target": 0.0},
		},
	}
	return _deep(s, over)

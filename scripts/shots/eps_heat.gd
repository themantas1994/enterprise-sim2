extends RefCounted
## Phase 9 A4 shots: EPS conduit heat and overload sparks on the flow map. The conduits used here (the two trunks) are in the upper half of the map, which is
## what the desktop and phone pictures show; flows are given so the lines are alive, as in a running ship.


static func _flows(extra: Dictionary = {}) -> Dictionary:
	var comps := {"eps_trunk_a": {"load": 0.6, "temp": 25.0, "power": 2200.0, "state": "ok"}, "eps_trunk_b": {"load": 0.55, "temp": 25.0, "power": 2000.0, "state": "ok"},
		"eps_sub_saucer": {"load": 0.5, "temp": 25.0, "power": 1500.0, "state": "ok"}}
	for k: String in extra:
		(comps[k] as Dictionary).merge(extra[k], true)
	return {"components": comps}


static func entries() -> Array:
	var hot := _flows({"eps_trunk_a": {"load": 1.4, "temp": 92.0, "power": 5200.0}, "eps_sub_saucer": {"load": 1.1, "temp": 70.0}})
	return [
		{"panel": "flow_map", "name": "eps_normal", "patch": _flows()},
		{"panel": "flow_map", "name": "eps_overload_sparks", "patch": hot},
		{"panel": "flow_map", "name": "eps_overload_sparks_reduced_motion", "patch": hot, "reduced_motion": true},
		{"panel": "flow_map", "name": "eps_nearly_overheated", "patch": _flows({"eps_trunk_a": {"load": 0.9, "temp": 96.0, "power": 3400.0}})},
		{"panel": "flow_map", "name": "eps_cut_no_sparks", "patch": _flows({"eps_trunk_a": {"state": "cut", "load": 0.0, "temp": 200.0, "power": 0.0}})},
	]

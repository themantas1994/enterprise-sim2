extends RefCounted
## Phase 9 A4 shots: EPS conduit heat and overload sparks on the flow map.


static func entries() -> Array:
	var hot := {"components": {"eps_sub_nacelle": {"load": 1.4, "temp": 92.0, "power": 4500.0}, "eps_trunk_a": {"load": 1.1, "temp": 70.0}}}
	return [
		{"panel": "flow_map", "name": "eps_normal", "patch": {"components": {"eps_sub_nacelle": {"load": 0.6, "temp": 25.0}}}},
		{"panel": "flow_map", "name": "eps_overload_sparks", "patch": hot},
		{"panel": "flow_map", "name": "eps_overload_sparks_reduced_motion", "patch": hot, "reduced_motion": true},
		{"panel": "flow_map", "name": "eps_nearly_overheated", "patch": {"components": {"eps_sub_nacelle": {"load": 0.9, "temp": 96.0}}}},
		{"panel": "flow_map", "name": "eps_cut_no_sparks", "patch": {"components": {"eps_sub_nacelle": {"state": "cut", "load": 0.0, "temp": 200.0}}}},
	]

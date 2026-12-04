extends RefCounted
## Phase 9 A2 shots: core heating on the core cutaway, the Warp core strip and the flow map's coolant layer.


static func _core(temp: float, load_value: float, state: String, warp: Dictionary = {}, extra: Dictionary = {}) -> Dictionary:
	var core := {"temp": temp, "load": load_value, "state": state}
	core.merge(extra, true)
	return {"components": {"warp_core": core}, "ship": {"warp": warp}}


static func entries() -> Array:
	var out: Array = []
	for panel: String in ["core_cutaway", "warp_core"]:
		out.append({"panel": panel, "name": "heat_cool", "patch": _core(60.0, 0.4, "online")})
		out.append({"panel": panel, "name": "containment_fault", "patch": _core(70.0, 0.9, "online", {"fault_active": true})})
		out.append({"panel": panel, "name": "heat_warm", "patch": _core(120.0, 0.8, "online")})
		out.append({"panel": panel, "name": "heat_hot_overload", "patch": _core(175.0, 1.2, "overload")})
		out.append({"panel": panel, "name": "heat_overload_reduced_motion", "patch": _core(175.0, 1.2, "overload"), "reduced_motion": true})
		out.append({"panel": panel, "name": "heat_overload_degraded", "patch": _core(175.0, 1.2, "overload"), "degraded": true})
		out.append({"panel": panel, "name": "breach_countdown", "patch": _core(212.0, 0.9, "containment_failing", {"stage": "containment_failing", "field_pct": 28.0}, {"countdown": 420.0})})
		out.append({"panel": panel, "name": "breach_lost", "patch": _core(300.0, 1.0, "breach", {"stage": "breach", "breach": "uncontained"})})
	out.append({"panel": "core_cutaway", "name": "coolant_low_leak", "patch": {
		"components": {"coolant_core": {"temp": 175.0}},
		"ship": {"coolant": {"coolant_core": {"level": 38.0, "flow": 0.6, "leak_rate": 0.4}}}}})
	out.append({"panel": "core_cutaway", "name": "coolant_isolated", "patch": {"ship": {"coolant": {"coolant_core": {"isolated": true, "level": 80.0}}}}})
	return out

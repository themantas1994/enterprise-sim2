extends RefCounted
## Phase 9 A9 shot entries (contract: scripts/shoot_phase9.gd): the antimatter pod containment strip in every state, patches built from
## the real snapshot field names (ship.fuel, components.antimatter_pod_NN, components.antimatter_containment).


static func _f(containment: float, antimatter: float = 3000.0, over: Dictionary = {}) -> Dictionary:
	var f := {"containment": containment, "antimatter_m3": antimatter, "pods_ejected": false, "generator_on": true}
	f.merge(over, true)
	return {"ship": {"fuel": f}, "components": {"antimatter_containment": {"state": "ok", "power": 2.0}}}


static func _with(p: Dictionary, comps: Dictionary) -> Dictionary:
	(p["components"] as Dictionary).merge(comps, true)
	return p


static func entries() -> Array:
	var dead := {"state": "destroyed", "integrity": 0.0}
	var weak := {}
	for i in [4, 5, 6, 14, 15, 16]:
		weak["antimatter_pod_%02d" % i] = {"integrity": 45.0}
	var lost_pods := {"antimatter_pod_08": dead, "antimatter_pod_09": dead, "antimatter_pod_21": dead}
	return [
		{"panel": "fuel", "name": "pods_idle", "patch": _f(1.0, 0.0, {"generator_on": false})},
		{"panel": "fuel", "name": "pods_normal", "patch": _f(1.0)},
		{"panel": "fuel", "name": "pods_stressed", "patch": _with(_f(0.6), weak)},
		{"panel": "fuel", "name": "pods_failed", "patch": _with(_f(0.9), lost_pods)},
		{"panel": "fuel", "name": "pods_lost", "patch": _f(0.0, 0.0, {"pods_ejected": true})},
		{"panel": "fuel", "name": "pods_reduced_motion", "patch": _with(_f(0.6), weak), "reduced_motion": true},
		{"panel": "fuel", "name": "pods_degraded", "patch": _with(_f(0.6), weak), "degraded": true},
		{"panel": "fuel", "name": "pods_ejected", "patch": _f(0.0, 0.0, {"pods_ejected": true}), "prev": _f(0.2, 3000.0)},
		{"panel": "fuel", "name": "pods_containment_falling", "patch": _f(0.55), "prev": _f(0.7)},
		{"panel": "fuel", "name": "pods_feed_lost", "patch": _with(_f(0.8), {"antimatter_containment": dead})},
	]

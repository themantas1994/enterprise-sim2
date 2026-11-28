class_name ScenarioPodContainmentLoss
extends ScenarioBase
## Antimatter pod containment is failing (D-FUEL-005, D-SAFE-005, D-SAFE-010, D-CORE-003). The pod power is cut and the
## containment level falls. The player ejects the pod assembly (pods_eject) or restores the containment power
## (set_allocation antimatter_containment 1) before it collapses. D1: the pods are also ejected automatically at the
## collapse level when the ejection system is powered; with it unpowered nothing fires and the containment falls to zero:
## the ship is lost (antimatter_breach). Won when the pods are ejected with the ship intact, or the containment is back
## above the ok level for hold_ticks. Lost on destruction or when the time runs out.

var _rt: Variant = null
var _stable: int = 0


func setup(runtime: Variant) -> void:
	_rt = runtime
	id = "pod_containment_loss"
	title = "Antimatter pod containment loss"
	brief = "Magnetic containment of the antimatter pods is failing. Restore its power or eject the pod assembly before it collapses, and keep the ejection system powered."
	runtime.fuel.containment = float(runtime.tune("pod_containment_loss", "start_containment"))
	runtime.cmd({"type": "set_allocation", "target": "antimatter_containment", "value": 0.0})
	runtime.event("containment_loss", {})


func time_left() -> int:
	return maxi(0, int(_rt.tune("pod_containment_loss", "time_limit")) - tick) if _rt != null else -1


func facts() -> Dictionary:
	if _rt == null:
		return {}
	return {
		"containment": _rt.fuel.containment, "pods_ejected": _rt.fuel.pods_ejected,
		"eject_ready": _rt.warp.eject_ready(), "antimatter_m3": _rt.fuel.antimatter_total(),
	}


func objectives() -> Array:
	return [
		{"id": "eject_or_restore", "text": "Eject the pods or restore containment power", "done": status == WON},
		{"id": "eject_power", "text": "Keep the ejection system powered", "done": _rt != null and _rt.warp.eject_ready()},
	]


func update(runtime: Variant) -> void:
	if runtime.destroyed:
		lose("ship destroyed: " + runtime.destroyed_reason)
		return
	if runtime.fuel.pods_ejected:
		win("pod assembly ejected, the ship is intact (D-SAFE-005)")
		return
	var ok_level := float(runtime.tune("pod_containment_loss", "ok_level"))
	_stable = _stable + 1 if runtime.fuel.containment >= ok_level else 0
	if _stable >= int(runtime.tune("pod_containment_loss", "hold_ticks")):
		win("pod containment restored")
		return
	if tick >= int(runtime.tune("pod_containment_loss", "time_limit")):
		lose("time ran out with the containment still failing")

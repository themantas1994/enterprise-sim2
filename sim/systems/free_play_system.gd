class_name FreePlaySystem
extends ShipSystem
## Free play (ADR 0004 section 2): seeded random faults of the five D8 families. Inactive until
## ShipRuntime.start_free_play. Rates and times are `estimate` rows (D-FREE-001..008, ship file systems.free_play).

var active: bool = false
var seed_in: int = 0
var faults_raised: int = 0
var next_fault_ticks: int = -1
var faults: Array = []  # {id, family, target, raised_tick, warned_tick, resolved, ...}
var elapsed: int = 0
var resolved_n: int = 0
var last_warning: String = ""


func start(seed_value: int) -> void:
	active = true
	seed_in = seed_value
	faults_raised = 0
	faults = []
	elapsed = 0
	resolved_n = 0
	last_warning = ""
	next_fault_ticks = int(rt.tune("free_play", "grace_ticks"))


func sections() -> Dictionary:
	var out: Array = []
	for f: Dictionary in faults:
		out.append({
			"id": f["id"], "family": f["family"], "target": f["target"], "raised_tick": f["raised_tick"],
			"warned_tick": f["warned_tick"], "resolved": f["resolved"],
		})
	while out.size() > 20:
		out.pop_front()
	return {"freeplay": {
		"active": active, "seed": seed_in, "faults_raised": faults_raised, "active_faults": out,
		"next_fault_ticks": next_fault_ticks if active and not _busy() else -1,
		"facts": {"elapsed_ticks": elapsed, "resolved": resolved_n, "last_warning": last_warning},
	}}


func _busy() -> bool:
	for f: Dictionary in faults:
		if not f["resolved"]:
			return true
	return false

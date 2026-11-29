class_name ComputerSystem
extends ShipSystem
## Computer cores and diagnostics (4.1, 4.x, ADR 0003).
## Three cores: two in the primary hull and one in the engineering hull (D-COMP-001..003). The two primary cores
## are 100 percent redundant: when one fails the other takes the whole primary load with no interruption and the
## secondary and recreational functions are suspended (D-COMP-006). Only when both primary cores are gone does the
## engineering core take over, after a failover delay (D-COMP-014, estimate). The engineering core backs them up
## and serves the Battle Section while the ship is separated (D-COMP-007). Each bridge has local subprocessors that
## work without the cores (D-COMP-011).
## Compensation of the shield/warp coupling (D3, D-SHLD-020) is a software function: it is unavailable during the
## failover to the engineering core and when no core works.
## Diagnostics Levels 1 to 5 (D-DIAG-001..005): durations are game-scaled and keep the order of the manual; a faster
## level finds fewer of the latent faults (D-DIAG-008, D-DIAG-009, estimate). Level 1, the most thorough check, takes a
## consumer target out of service while it runs (D-DIAG-001, "system often must go off-line"). A found fault is cleared before it breaks the component; one not
## found becomes damage when its time comes (hook add_latent_fault).
## Commands: computer_core_set {target p1|p2|e1, value bool}, diag_run {level 1..5, target}, diag_cancel {}.

const CORES := {"p1": "computer_core_p1", "p2": "computer_core_p2", "e1": "computer_core_e1"}

var offline: Dictionary = {"p1": false, "p2": false, "e1": false}
var failover_left: int = 0
var _prev_primary_ok: int = 2
var running: Dictionary = {}
var last: Dictionary = {}
var latent: Array = []  # {id, amount, at (tick)}
var _held_alloc: float = 1.0


func core_ok(key: String) -> bool:
	var id: String = CORES[key]
	return not offline[key] and rt.alive(id) and (rt.sim.tick < 2 or rt.pf(id) >= float(rt.tune("computer", "ok_pf")))  # no delivered power is known before tick 2


func primary_ok() -> int:
	return (1 if core_ok("p1") else 0) + (1 if core_ok("p2") else 0)


func compensation_available() -> bool:
	return failover_left <= 0 and (primary_ok() > 0 or core_ok("e1"))


func add_latent_fault(id: String, amount: float, at_tick: int) -> void:
	latent.append({"id": id, "amount": amount, "at": at_tick})


func group_of(id: String) -> String:
	for pre: Array in [["sif_", "sif_grid"], ["idf_", "idf_grid"], ["shield_", "shield_grid"], ["warp_", "warp_core"], ["nacelle_", "warp_nacelle"]]:
		if id.begins_with(pre[0]):
			return pre[1]
	return id


func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	match type:
		"computer_core_set":
			var e0 := chk_str(cmd, "target", CORES.keys())
			if e0 == "":
				e0 = chk_bool(cmd)
			if e0 != "":
				return no(e0)
			var t: String = cmd["target"]
			offline[t] = not cmd["value"]
			rt.cmd({"type": "set_allocation", "target": CORES[t], "value": 0.0 if offline[t] else 1.0})
			rt.event("computer_core", {"target": t, "online": not offline[t]})
			return ok()
		"diag_run":
			var e1 := chk_int(cmd, "level", 1, 5)
			if e1 == "":
				e1 = chk_str(cmd, "target")
			if e1 != "":
				return no(e1)
			var lv: Variant = cmd["level"]
			var tg: String = cmd["target"]
			if not rt.components().has(tg):
				return no("target must be an existing component")
			if not running.is_empty():
				return no("a diagnostic is already running")
			if primary_ok() == 0 and not core_ok("e1"):
				return no("no computer core is available")
			var ticks := int(rt.tune("computer", "diag_ticks")[int(lv) - 1])
			running = {"level": int(lv), "target": tg, "left_s": float(ticks) * Sim.DT, "_left": ticks}
			if int(lv) <= 1 and rt.components()[tg]["kind"] == "consumer":
				_held_alloc = float(rt.comp(tg).get("allocation", 1.0))
				rt.cmd({"type": "set_allocation", "target": tg, "value": 0.0})
				running["_out"] = true
			rt.event("diag_started", {"level": int(lv), "target": tg})
			return ok()
		"diag_cancel":
			if running.is_empty():
				return no("no diagnostic is running")
			_end_diag(false)
			return ok()
	return null


func _end_diag(finished: bool) -> void:
	var found: Array = []
	if finished:
		var chance := float(rt.tune("computer", "find_chance")[int(running["level"]) - 1])
		var keep: Array = []
		for f: Dictionary in latent:
			if (f["id"] == running["target"] or group_of(f["id"]) == running["target"]) and rt.rng.randf() < chance:
				found.append(f["id"])
			else:
				keep.append(f)
		latent = keep
	if running.get("_out", false):
		rt.cmd({"type": "set_allocation", "target": running["target"], "value": _held_alloc})
	last = {"level": running["level"], "target": running["target"], "found": found, "at_tick": rt.sim.tick, "finished": finished}
	for id: String in found:
		rt.event("fault_found", {"id": id, "level": running["level"]})
	running = {}


func update(_snap: Dictionary) -> void:
	var p := primary_ok()
	if rt.sim.tick < 2:
		_prev_primary_ok = p
	if p < _prev_primary_ok:
		# one primary core failing is covered by the other with no interruption (D-COMP-006); a delay applies only when
		# the engineering core has to take over (D-COMP-014)
		if p == 0:
			failover_left = int(rt.tune("computer", "failover_ticks"))
		rt.event("computer_failover", {"primary_ok": p})
	_prev_primary_ok = p
	if failover_left > 0:
		failover_left -= 1
	for i in range(latent.size() - 1, -1, -1):
		var f: Dictionary = latent[i]
		if rt.sim.tick >= int(f["at"]):
			rt.cmd({"type": "damage", "target": f["id"], "amount": f["amount"]})
			rt.event("latent_fault", {"id": f["id"]})
			latent.remove_at(i)
	if not running.is_empty():
		running["_left"] = int(running["_left"]) - 1
		running["left_s"] = float(running["_left"]) * Sim.DT
		if int(running["_left"]) <= 0:
			_end_diag(true)


func section() -> Dictionary:
	var cores := {}
	var sep: bool = rt.separation.state == "separated"
	for key: String in CORES:
		var st := "ok"
		if offline[key]:
			st = "offline"
		elif not core_ok(key):
			st = "failed"
		var serving := "primary"
		if key == "e1":
			serving = "battle" if sep else "backup"
		cores[key] = {"state": st, "load_pct": _load_pct(key), "serving": serving}
	var diag := {"running": {}, "last": last.duplicate(true), "queue_ids": last.get("found", []).duplicate()}
	if not running.is_empty():
		diag["running"] = {"level": running["level"], "target": running["target"], "left_s": running["left_s"]}
	return {
		"cores": cores, "failover_s": float(failover_left) * Sim.DT, "secondary_shed": primary_ok() < 2,
		"bridge_main_ok": rt.alive("computer_bridge_main"), "bridge_battle_ok": rt.alive("computer_bridge_battle"),
		"diag": diag,
	}


func sections() -> Dictionary:
	return {"computer": section()}


## Share of the work the core carries (D-COMP-014, estimate): 100 percent alone, 50 percent each when both primary cores run.
func _load_pct(key: String) -> float:
	if not core_ok(key):
		return 0.0
	if key == "e1":
		return float(rt.tune("computer", "e1_load_pct")) if rt.separation.state == "separated" or primary_ok() == 0 else 0.0
	var n := primary_ok()
	return 100.0 / float(maxi(1, n))


func validate_state(d: Dictionary) -> bool:
	var run: Dictionary = d["running"]
	if not run.is_empty():
		if not dict_of(run, {"level": TYPE_INT, "target": TYPE_STRING, "left_s": TYPE_FLOAT, "_left": TYPE_INT}) and not dict_of(run, {"level": TYPE_INT, "target": TYPE_STRING, "left_s": TYPE_FLOAT, "_left": TYPE_INT, "_out": TYPE_BOOL}):
			return false
		if int(run["level"]) < 1 or int(run["level"]) > 5 or not rt.components().has(run["target"]):
			return false
	var lst: Dictionary = d["last"]
	if not lst.is_empty():
		if not dict_of(lst, {"level": TYPE_INT, "target": TYPE_STRING, "found": TYPE_ARRAY, "at_tick": TYPE_INT, "finished": TYPE_BOOL}):
			return false
		for id: Variant in lst["found"]:
			if typeof(id) != TYPE_STRING:
				return false
	for f: Variant in d["latent"]:
		if not dict_of(f, {"id": TYPE_STRING, "amount": TYPE_FLOAT, "at": TYPE_INT}) or not rt.components().has(f["id"]):
			return false
	return true

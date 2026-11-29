extends RefCounted
## Stand-in for the ship runtime: the same call surface (step, snapshot, send, scenario_ids, start_scenario),
## with a fixed fixture grid. Records every command it receives.

var commands: Array = []
var tick := 0
var comps: Dictionary = {}
var alert := "green"
var scenario: Dictionary = {}
var started: Array = []
var events: Array = []
var valid := true
var disposed := false
var ship_extra: Dictionary = {}     # merged into the snapshot's `ship` entry
var reject_types: Dictionary = {}   # command type -> reason, rejected at once
var queue_reject: Dictionary = {}   # command type -> reason, rejected by an event on the next tick
var _next_events: Array = []
## Phase 6 scenario stand-in (ADR 0003 section 5): the six ids and a rule table per scenario id,
## {steps: [{cmd: {...}, wait: ticks since the previous step}], lose: [{cmd: {...}, unless_seen: type}], ticks: n}.
## Accepted commands are matched against the steps in order; a lose command or a timeout ends the scenario.
var scenario_list: Array = ["core_breach", "borg_drain", "coolant_leak"]
var rules: Dictionary = {}
var _seen: Array = []
var _next_step := 0
var _step_tick := 0


func _init(components: Dictionary = {}) -> void:
	comps = components.duplicate(true)


func step() -> void:
	tick += 1
	events = _next_events
	_next_events = []
	if str(scenario.get("status", "")) == "running" and rules.has(str(scenario.get("id", ""))):
		scenario["tick"] = int(scenario["tick"]) + 1
		scenario["time_left"] = int(scenario["time_left"]) - 1
		if int(scenario["time_left"]) <= 0:
			_finish("lost", "time ended")


func snapshot() -> Dictionary:
	var ship := {"alert": alert, "mode": "cruise", "scenario": scenario.duplicate(true)}
	ship.merge(ship_extra.duplicate(true), true)
	return {
		"tick": tick, "alert": alert, "mode": "normal", "valid": true,
		"components": comps.duplicate(true), "events": events.duplicate(true), "rng_state": 0,
		"ship": ship,
	}


func send(cmd: Dictionary) -> Dictionary:
	commands.append(cmd.duplicate(true))
	if reject_types.has(str(cmd.get("type", ""))):
		return {"accepted": false, "reason": reject_types[str(cmd.get("type", ""))]}
	if queue_reject.has(str(cmd.get("type", ""))):
		_next_events.append({"type": "rejected", "cmd": cmd.duplicate(true), "reason": queue_reject[str(cmd.get("type", ""))], "tick": tick})
		return {"accepted": true, "queued": true}
	if str(cmd.get("target", "")) == "reject_me":
		return {"accepted": false, "reason": "no such target"}
	_track(cmd)
	return {"accepted": true}


func _match(cmd: Dictionary, want: Dictionary) -> bool:
	for k: String in want:
		if not cmd.has(k) or cmd[k] != want[k]:
			return false
	return true


func _finish(status: String, why: String) -> void:
	scenario["status"] = status
	scenario["reason"] = why


func _track(cmd: Dictionary) -> void:
	var id := str(scenario.get("id", ""))
	if str(scenario.get("status", "")) != "running" or not rules.has(id):
		return
	var rule: Dictionary = rules[id]
	for l: Dictionary in rule.get("lose", []):
		if _match(cmd, l["cmd"]) and not _seen.any(func(c: Dictionary) -> bool: return str(c.get("type", "")) == str(l.get("unless_seen", "-"))):
			_finish("lost", "lost by " + str(cmd.get("type", "")))
			return
	_seen.append(cmd.duplicate(true))
	var steps: Array = rule.get("steps", [])
	if _next_step < steps.size():
		var st: Dictionary = steps[_next_step]
		if _match(cmd, st["cmd"]) and tick - _step_tick >= int(st.get("wait", 0)):
			_next_step += 1
			_step_tick = tick
			if _next_step == steps.size():
				_finish("won", "sequence done")


func scenario_ids() -> Array:
	return scenario_list


func start_scenario(id: String) -> void:
	started.append(id)
	_seen.clear()
	_next_step = 0
	_step_tick = tick
	scenario = {"id": id, "title": id.replace("_", " "), "status": "running", "reason": "", "tick": 0, "time_left": int(rules.get(id, {}).get("ticks", 600))}


func dispose() -> void:
	disposed = true

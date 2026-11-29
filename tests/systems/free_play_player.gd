extends RefCounted
## Scripted free-play player (ADR 0004 section 2): reads only the snapshot and answers with player commands.
## Each fault gets its documented response `delay` ticks after the effect; between faults it flies at warp.

var delay: int = 100
var isolate_first: bool = false  # the trap: isolating the core loop stops its cooling flow
var warp_factor: float = 5.0
var sent: int = 0
var rejected: int = 0
var warp_seen: bool = false
var _answered: Dictionary = {}  # fault id -> true once its repair team is sent
var _refill: bool = false
var _closed: Dictionary = {}  # nacelle side -> true while this player has the injectors closed


func _send(rt: ShipRuntime, c: Dictionary) -> bool:
	var r := rt.send(c)
	sent += 1
	if not r.get("accepted", false):
		rejected += 1
	return r.get("accepted", false)


## Call every few ticks with the current runtime; reads rt.snapshot().
func act(rt: ShipRuntime) -> void:
	var s := rt.snapshot()
	var ship: Dictionary = s["ship"]
	var now: int = s["tick"]
	var busy := false
	for f: Dictionary in ship["freeplay"]["active_faults"]:
		if f["resolved"]:
			continue
		busy = true
		if f["raised_tick"] < 0 or now < int(f["raised_tick"]) + delay:
			continue
		var t: String = f["target"]
		var first: bool = not _answered.has(f["id"])
		_answered[f["id"]] = true
		match f["family"]:
			"coolant_leak":
				if first and isolate_first:
					_send(rt, {"type": "coolant_isolate", "target": "coolant_core", "value": true})
				if first:
					_send(rt, {"type": "assign_team", "team": "dc_team_1", "target": "coolant_core"})
					_send(rt, {"type": "coolant_refill", "target": "coolant_core", "value": true})
					_refill = true
			"sif_idf_loss":
				if first:
					_send(rt, {"type": "assign_team", "team": "dc_team_2", "target": t})
			"computer_core_loss":
				if first:
					_send(rt, {"type": "assign_team", "team": "dc_team_3", "target": t})
			"fire":
				_send(rt, {"type": "fire_contain", "zone": t})
			"nacelle_injector":
				_send(rt, {"type": "set_warp", "value": 0.0})
				if float(ship["propulsion"]["warp"]) <= 0.0:
					if _send(rt, {"type": "nacelle_injector_set", "target": t, "value": false}):
						_closed[t] = true
	if busy:
		return
	# between faults: tidy up and keep flying
	if _refill:
		_send(rt, {"type": "coolant_refill", "target": "coolant_core", "value": false})
		_refill = false
	for side: String in _closed.keys():
		if _closed[side]:
			_send(rt, {"type": "nacelle_injector_set", "target": side, "value": true})
			_closed.erase(side)
	if float(ship["propulsion"]["warp"]) < warp_factor and _closed.is_empty():
		_send(rt, {"type": "core_set_mode", "value": "warp"})
		if _send(rt, {"type": "set_warp", "value": warp_factor}):
			warp_seen = true



## Runs a free-play game with this player for `ticks`. Returns {destroyed, reason, faults [{id, family, warned, raised,
## escalated, resolved}], rejected_warp}. `tweak` adjusts the ship data (pacing for short runs).
static func play(seed_value: int, ticks: int, tweak: Callable = Callable(), player_delay: int = 100) -> Dictionary:
	var raw := ShipData.read_file("res://ships/1701d.json")
	if tweak.is_valid():
		tweak.call(raw)
	var rt := ShipRuntime.create_from_data(raw, seed_value)
	rt.start_free_play(seed_value)
	var pl := new()
	pl.delay = player_delay
	var by_id := {}
	var res := {"destroyed": false, "reason": "", "faults": [], "warp_seen": false, "ticks": 0}
	for i in ticks:
		if i % 5 == 0:
			pl.act(rt)
		rt.step()
		for e: Dictionary in rt.ship_events:
			var kind: String = e["type"]
			if not kind.begins_with("free_play_"):
				continue
			var id: String = e["id"]
			if kind == "free_play_warning":
				by_id[id] = {"id": id, "family": e["family"], "target": e["target"], "lead": e["lead_ticks"], "warned": e["tick"], "raised": -1, "escalated": -1, "resolved": -1}
				res["faults"].append(by_id[id])
			elif kind == "free_play_fault":
				by_id[id]["raised"] = e["tick"]
			elif kind == "free_play_escalation":
				by_id[id]["escalated"] = e["tick"]
			elif kind == "free_play_resolved":
				by_id[id]["resolved"] = e["tick"]
		if rt.destroyed:
			res["destroyed"] = true
			res["reason"] = rt.destroyed_reason
			break
	res["ticks"] = rt.tick
	res["warp_seen"] = pl.warp_seen
	res["json"] = JSON.stringify(rt.save())
	rt.dispose()
	return res

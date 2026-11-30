extends SceneTree
## Phase 9 power report (run by scripts/power_report.sh, headless). A measurement, not an opinion: for each operating mode at Warp 1, 6 and 9 it
## settles a fresh ship and prints supply capacity, total demand, delivered power, utilisation, shed consumers and headroom; for each of the nine
## scenarios it prints the worst point (least headroom) of an idle run and of a scripted winning run. Reads the runtime only (snapshot, the
## solver's own capacity function); changes nothing. All values are in the ship's power unit (MW).
## Definitions: capacity = sum over producers of PowerSolver.producer_capacity (setpoint x scale x efficiency, only while the producer is
## present); demand = sum of demand x allocation over consumers; delivered = sum of consumer power; utilisation = delivered / capacity;
## wanted = demand / capacity; headroom = capacity - delivered; shed = consumers that want power and receive less than they want.
## Capacity counts producers only: stores are not counted (a discharging store makes a scenario's headroom negative), and a main impulse group at
## hot standby supplies 0 (the core carries the load), so headroom can look smaller than with the group counted.

const SHIP := "res://ships/1701d.json"
const MODES := ["cruise", "yellow_alert", "red_alert", "reduced_power", "separated_flight"]
const WARPS := [1.0, 6.0, 9.0]
const SETTLE_TICKS := 1200
const ALERT_SETTLE_TICKS := 600   # the alert profile and the cold-start automation finish before the warp order
const CORE_SETPOINTS := [-1.0, 4000.0, 5000.0]   # preset, rated (sustainable), maximum (overload)
const SCENARIO_MAX_TICKS := 3200

# Scripted winning plays: [tick or {until: key}, command]. "idle" runs send nothing.
const WIN := {
	"core_breach": [[50, {"type": "reactor_shutdown", "target": "warp_core"}]],
	"borg_drain": [],
	"coolant_leak": [[2, {"type": "set_alert", "value": "green"}], [2, {"type": "assign_team", "team": "dc_team_1", "target": "coolant_core"}],
		[{"until": "coolant_repaired"}, {"type": "coolant_refill", "target": "coolant_core", "value": true}]],
	"pod_containment_loss": [[20, {"type": "pods_eject"}]],
	"sif_idf_cascade": [[0, {"type": "diag_run", "level": 1, "target": "sif_grid"}]],
	"saucer_separation_warp": [[5, {"type": "sep_crew_battle_bridge", "value": true}], [5, {"type": "sep_start"}]],
	"cold_start_aux": [[5, {"type": "reactor_start", "target": "warp_core"}], [{"until": "heated"}, {"type": "core_inject"}],
		[{"until": "idle"}, {"type": "core_pressurize"}], [{"until": "standby"}, {"type": "reactor_online", "target": "warp_core"}],
		[{"until": "online20"}, {"type": "core_set_mode", "value": "warp"}], [{"until": "online20"}, {"type": "set_warp", "value": 1.0}]],
	"bussard_refuel": [[5, {"type": "set_warp", "value": 4.0}], [5, {"type": "bussard_set", "value": true}]],
	"reduced_power_survival": [[10, {"type": "set_mode", "value": "reduced_power"}], [10, {"type": "phaser_standby_set", "value": "cold"}],
		[10, {"type": "env_limit_set", "value": 0.5}]],
}

var _lines: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func _out(s: String) -> void:
	_lines.append(s)
	print(s)


func _make(seed_value: int) -> ShipRuntime:
	return ShipRuntime.create_from_data(ShipData.read_file(SHIP), seed_value)


func _measure(rt: ShipRuntime) -> Dictionary:
	var comps: Dictionary = rt.snapshot()["components"]
	var sim_comps: Dictionary = rt.sim._comps
	var cap := 0.0
	var by_prod := {}
	for id: String in sim_comps:
		var c: Dictionary = sim_comps[id]
		if c["kind"] == "producer":
			var cp: float = PowerSolver.producer_capacity(c)
			cap += cp
			by_prod[id] = cp
	var demand := 0.0
	var delivered := 0.0
	var shed: Array[String] = []
	var by_cons := {}
	for id: String in comps:
		var c: Dictionary = comps[id]
		if c["kind"] != "consumer":
			continue
		var want: float = float(c["demand"]) * float(c["allocation"])
		demand += want
		delivered += float(c["power"])
		by_cons[id] = want
		if want > 1e-6 and float(c["power"]) < want - 1e-6:
			shed.append(id)
	return {"cap": cap, "demand": demand, "delivered": delivered, "shed": shed, "by_prod": by_prod, "by_cons": by_cons,
		"util": delivered / cap * 100.0 if cap > 0.0 else 0.0, "wanted": demand / cap * 100.0 if cap > 0.0 else 0.0, "head": cap - delivered}


func _fmt(m: Dictionary) -> String:
	return "cap %8.1f | demand %8.1f | delivered %8.1f | wanted %6.1f%% | util %6.1f%% | headroom %8.1f (%5.1f%%) | shed %d %s" % [
		m["cap"], m["demand"], m["delivered"], m["wanted"], m["util"], m["head"], (m["head"] / m["cap"] * 100.0) if m["cap"] > 0.0 else 0.0,
		m["shed"].size(), str(m["shed"]) if m["shed"].size() <= 6 else str(m["shed"].slice(0, 6)) + "..."]


func _step(rt: ShipRuntime, n: int) -> void:
	for i in n:
		rt.step()


func _prod_text(m: Dictionary) -> String:
	var bp: Dictionary = m["by_prod"]
	return "core %.0f main %.0f saucer %.0f aux %.0f" % [float(bp.get("warp_core", 0.0)), float(bp.get("impulse_main", 0.0)),
		float(bp.get("impulse_saucer_1", 0.0)) + float(bp.get("impulse_saucer_2", 0.0)), float(bp.get("aux_fusion_1", 0.0)) + float(bp.get("aux_fusion_2", 0.0))]


## One case: set the mode, the core mode and the warp factor (with the core setpoint at its preset or at its maximum, as a player raises it for high
## warp), settle, and sample every 10 ticks. Prints the final state and, when the ship was at the target warp at some sample, the sample of that
## time with the least headroom.
func _mode_case(mode: String, warp: float, core_mw: float) -> void:
	var rt := _make(1)
	var label := "%-17s warp %.0f core %-6s" % [mode, warp, "preset" if core_mw < 0.0 else str(int(core_mw))]
	if mode == "separated_flight":
		rt.send({"type": "sep_crew_battle_bridge", "value": true})
		rt.send({"type": "sep_start"})
		_step(rt, 1700)  # the sequence at sublight and the saucer's warp decay
	else:
		rt.send({"type": "set_mode", "value": mode})
		_step(rt, ALERT_SETTLE_TICKS)
	rt.send({"type": "core_set_mode", "value": "warp"})
	if core_mw > 0.0:
		rt.send({"type": "set_output", "target": "warp_core", "value": core_mw})
	_step(rt, 300)   # a player switches the core and raises its setpoint first; the warp order in the same tick can starve the nacelles
	rt.send({"type": "set_warp", "value": warp})
	var worst_at_warp: Dictionary = {}
	var worst_tick := 0
	var first_warp := -1
	var max_warp := 0.0
	var seen := {}
	for t in SETTLE_TICKS / 10:
		for k in 10:
			rt.step()
			for e: Dictionary in rt.snapshot()["ship"].get("events", []):
				var key := "%s %s" % [e.get("type", ""), e.get("reason", e.get("text", ""))]
				if not seen.has(key) and seen.size() < 8 and not ["tick"].has(key):
					seen[key] = int(e.get("tick", 0))
		var w: float = float(rt.snapshot()["ship"]["propulsion"]["warp"])
		max_warp = maxf(max_warp, w)
		if absf(w - warp) < 0.05:
			if first_warp < 0:
				first_warp = t * 10
			var ms := _measure(rt)
			if worst_at_warp.is_empty() or float(ms["head"]) < float(worst_at_warp["head"]):
				worst_at_warp = ms
				worst_tick = (t + 1) * 10
	var snap: Dictionary = rt.snapshot()
	var reached: float = float(snap["ship"]["propulsion"]["warp"])
	var m := _measure(rt)
	_out("%s | final: %s | %s" % [label, _fmt(m), _prod_text(m)])
	_out("    warp: final %.1f, highest %.1f, at target from t=%d; mode %s" % [reached, max_warp, first_warp, snap["ship"]["modes"]["mode"]])
	var evs: Array = []
	for k: String in seen:
		if not k.begins_with("shed") and not k.begins_with("restored") and not k.begins_with("partial") and not k.begins_with("unpowered"):
			evs.append("t%d %s" % [seen[k], k.strip_edges()])
	if not evs.is_empty():
		_out("    events: " + "; ".join(evs))
	if not worst_at_warp.is_empty():
		_out("    least headroom while at warp (t=%d): %s" % [worst_tick, _fmt(worst_at_warp)])
	if mode == "separated_flight":
		var sides: Dictionary = snap["ship"]["separation"]["sides"]
		for k: String in ["saucer", "battle"]:
			_out("    side %-6s supply %8.1f load %8.1f ratio %.2f" % [k, float(sides[k]["supply_mw"]), float(sides[k]["load_mw"]), float(sides[k]["ratio"])])
	if mode == "cruise" and warp == 6.0 and core_mw < 0.0:
		var top: Array = []
		for k: String in m["by_cons"]:
			if float(m["by_cons"][k]) > 0.5:
				top.append([k, snappedf(float(m["by_cons"][k]), 0.1)])
		top.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
		_out("    consumers over 0.5: " + str(top))
	rt.dispose()


## An alert declared while the ship already flies at Warp 6 (the core keeps its warp preset instead of the Cruise one).
func _alert_at_warp_case(mode: String) -> void:
	var rt := _make(1)
	rt.send({"type": "core_set_mode", "value": "warp"})
	_step(rt, 300)
	rt.send({"type": "set_warp", "value": 6.0})
	_step(rt, 600)
	rt.send({"type": "set_mode", "value": mode})
	_step(rt, SETTLE_TICKS)
	var snap: Dictionary = rt.snapshot()
	var m := _measure(rt)
	_out("%-17s declared at Warp 6 | final: %s | %s" % [mode, _fmt(m), _prod_text(m)])
	_out("    warp: final %.1f; mode %s" % [float(snap["ship"]["propulsion"]["warp"]), snap["ship"]["modes"]["mode"]])
	rt.dispose()


func _round_dict(d: Dictionary) -> Dictionary:
	var o := {}
	for k: String in d:
		o[k] = snappedf(float(d[k]), 0.1)
	return o


func _cond(rt: ShipRuntime, key: String) -> bool:
	match key:
		"coolant_repaired":
			return float(rt.snapshot()["components"]["coolant_core"]["integrity"]) >= 100.0
		"heated":
			return rt.warp.stage == "heated"
		"idle":
			return rt.warp.stage == "idle"
		"standby":
			return rt.snapshot()["components"]["warp_core"]["state"] == "standby"
		"online20":
			return rt.snapshot()["components"]["warp_core"]["state"] == "online" and rt.warp.step_number() >= 3
	return false


func _scenario(id: String, play: String) -> void:
	var rt := _make(11)
	rt.start_scenario(id)
	var steps: Array = WIN[id] if play == "win" else []
	var idx := 0
	var worst: Dictionary = {}
	var worst_tick := 0
	var max_shed := 0
	var max_shed_tick := 0
	var tick := 0
	var status := "running"
	while tick < SCENARIO_MAX_TICKS:
		while idx < steps.size():
			var st: Array = steps[idx]
			var when: Variant = st[0]
			var ready: bool = (tick >= int(when)) if typeof(when) == TYPE_INT else _cond(rt, str((when as Dictionary)["until"]))
			if not ready:
				break
			rt.send(st[1])
			idx += 1
		rt.step()
		tick += 1
		var m := _measure(rt)
		if worst.is_empty() or float(m["head"]) < float(worst["head"]):
			worst = m
			worst_tick = tick
		if m["shed"].size() > max_shed:
			max_shed = m["shed"].size()
			max_shed_tick = tick
		status = str(rt.snapshot()["ship"]["scenario"].get("status", "running"))
		if status != "running":
			break
	_out("%-24s %-5s ends %-8s t=%4d | least headroom at t=%4d: %s | most shed %d at t=%d" % [id, play, status, tick, worst_tick, _fmt(worst), max_shed, max_shed_tick])
	rt.dispose()


func _run() -> void:
	_out("# power report: ship %s, unit MW, seed 1 (modes) and 11 (scenarios); settle %d ticks" % [SHIP, SETTLE_TICKS])
	_out("## modes and warp factors (steady state after the settle time)")
	for mode: String in MODES:
		for w: float in WARPS:
			for c: float in CORE_SETPOINTS:
				_mode_case(mode, w, c)
	_out("## an alert declared at Warp 6")
	for mode: String in ["yellow_alert", "red_alert"]:
		_alert_at_warp_case(mode)
	_out("## scenarios, worst point (least headroom) per run; 'idle' sends no command, 'win' follows the scripted winning play")
	for id: String in ScenarioRegistry.ids():
		_scenario(id, "idle")
		if not (WIN[id] as Array).is_empty():
			_scenario(id, "win")
	_out("power_report: done")
	var f := FileAccess.open("res://build/power_report.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	quit(0)

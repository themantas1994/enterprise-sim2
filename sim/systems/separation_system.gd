class_name SeparationSystem
extends ShipSystem
## Saucer separation (5.x, ADR 0003): 18 docking latches modelled as 9 pairs (D-SEP-001, D-SEP-014), quick-disconnect
## umbilicals (D-SEP-006), the separation sequence (D-SEP-010) after a confirmed signal and an assigned Battle Bridge crew
## (D-SEP-008), and the power graph that splits in two ships: the saucer EPS link eps_sub_saucer is cut and the saucer lives on
## its impulse reactors and auxiliary fusion generators. SIF, IDF and shields have one grid consumer per hull (D-SEP-015), so
## each ship keeps its own fields (D-MODE-010, D-SEP-012).
## Separation at warp: the latches retract at once (D-SEP-011: the sequence is short, prep_warp_ticks); the saucer needs about
## 2 minutes to decay its warp field and return to sublight (D-SEP-012, `warp_decay_s`). A saucer whose essential supply
## stays below the breakup limit for the hold time breaks up (reason saucer_breakup, D-SEP-016). The nacelle controller
## retunes the field to the altered shape (D-NAC-014); the Battle Section keeps its warp and a nacelle lost at warp is fatal
## also after separation (D2). The mode becomes separated_flight (D-MODE-024).
## Rejoin (sublight, decay finished): latches seat pair by pair with a small random failure share (D-SEP-004); a failed
## pair shares its load; the manual latching option (D-SEP-005) seats every working pair, slower.
## Commands: sep_crew_battle_bridge {value}, sep_start {}, sep_abort {}, sep_rejoin {manual?}.

const LINKS := ["eps_sub_saucer"]
const SAUCER_PRODUCERS := ["impulse_saucer_1", "impulse_saucer_2", "aux_fusion_1", "aux_fusion_2"]
const BATTLE_PRODUCERS := ["warp_core", "impulse_main"]
const SAUCER_ESSENTIAL := ["life_support", "computer_core_p1", "computer_core_p2", "sif_grid", "idf_grid", "shield_grid"]
const BATTLE_ESSENTIAL := ["sif_grid_battle", "idf_grid_battle", "shield_grid_battle", "computer_core_e1", "warp_core_aux", "antimatter_containment"]

var state: String = "docked"
var started_at_warp: bool = false
var battle_crewed: bool = false
var decay_left: int = 0
var seat_failed: Array = []
var _prep_left: int = 0
var _rejoin_left: int = 0
var _manual: bool = false
var _online_sent: Dictionary = {}
var _weak: int = 0


func setup(runtime: Variant) -> void:
	super.setup(runtime)
	seat_failed = []
	for i in 9:
		seat_failed.append(false)


func latch_id(n: int) -> String:
	return "latch_%02d" % n


func pair_failed(p: int) -> bool:
	return seat_failed[p] or not rt.alive(latch_id(p * 2 + 1)) or not rt.alive(latch_id(p * 2 + 2))


func failed_pairs() -> int:
	var n := 0
	for p in 9:
		if pair_failed(p):
			n += 1
	return n


func umbilicals_safe() -> bool:
	return rt.alive("sep_umbilicals")


func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	match type:
		"sep_crew_battle_bridge":
			var e1 := chk_bool(cmd)
			if e1 != "":
				return no(e1)
			if state != "docked" and state != "preparing":
				return no("the ship is already separated")
			battle_crewed = cmd["value"]
			return ok()
		"sep_start":
			if state != "docked":
				return no("separation needs a docked ship (state is %s)" % state)
			if not battle_crewed:
				return no("a crew must occupy the Battle Bridge first (D-SEP-008)")
			if not umbilicals_safe():
				return no("the umbilicals cannot be safed; the computer holds the interface closed (D-SEP-009)")
			state = "preparing"
			started_at_warp = rt.propulsion.warp > 0.0
			_prep_left = int(rt.tune("separation", "prep_warp_ticks" if started_at_warp else "prep_ticks"))
			# the saucer reactors start while the sequence runs, the aux generators go to full
			for id: String in ["impulse_saucer_1", "impulse_saucer_2"]:
				if rt.comp(id).get("state", "") == "cold":
					rt.cmd({"type": "reactor_start", "target": id})
			for id: String in ["impulse_saucer_1", "impulse_saucer_2", "aux_fusion_1", "aux_fusion_2"]:
				rt.setpoints[id] = float(rt.def(id)["max_output"])
			rt.event("separation_started", {"warp": rt.propulsion.warp})
			return ok()
		"sep_abort":
			if state != "preparing":
				return no("only a running sequence can be aborted")
			if rt.propulsion.warp > 0.0:
				return no("at warp the latches must retract; the sequence cannot be cancelled (D-SEP-011)")
			state = "docked"
			rt.event("separation_aborted", {})
			return ok()
		"sep_rejoin":
			var e2 := chk_bool(cmd, "manual", false)
			if e2 != "":
				return no(e2)
			if state != "separated":
				return no("the ship is not separated")
			if rt.propulsion.warp > 0.0 or decay_left > 0:
				return no("the saucer must be at sublight with the warp field gone first (D-SEP-012)")
			if rt.propulsion.impulse > float(rt.tune("separation", "dock_impulse")):
				return no("speed above the docking limit")
			state = "rejoining"
			_manual = bool(cmd.get("manual", false))
			_rejoin_left = int(rt.tune("separation", "manual_ticks" if _manual else "rejoin_ticks"))
			rt.event("rejoin_started", {"manual": _manual})
			return ok()
	return null


func _side(producers: Array, essential: Array) -> Dictionary:
	var supply := 0.0
	for id: String in producers:
		supply += float(rt.comp(id).get("power", 0.0))
	var want := 0.0
	var got := 0.0
	for id: String in essential:
		var c: Dictionary = rt.comp(id)
		if c.is_empty():
			continue
		want += float(c["demand"]) * float(c["allocation"])
		got += float(c["power"])
	var out := {"supply_mw": supply, "load_mw": want, "ratio": 1.0 if want <= 1e-9 else clampf(got / want, 0.0, 1.0)}
	# delivered share of each field grid of the hull (SIF, IDF, shields)
	for k: String in ["sif", "idf", "shield"]:
		var ids: Array = essential.filter(func(i: String) -> bool: return i.begins_with(k + "_grid"))
		out[k] = _delivered(ids)
	return out


func _delivered(ids: Array) -> float:
	var want := 0.0
	var got := 0.0
	for id: String in ids:
		var c: Dictionary = rt.comp(id)
		want += float(c.get("demand", 0.0)) * float(c.get("allocation", 1.0))
		got += float(c.get("power", 0.0))
	return 1.0 if want <= 1e-9 else clampf(got / want, 0.0, 1.0)


## Both ships hold their fields: SIF, IDF and shield power delivered on each side at or above `ratio`.
func fields_delivered(ratio: float) -> bool:
	for side: Dictionary in [_side(SAUCER_PRODUCERS, SAUCER_ESSENTIAL), _side(BATTLE_PRODUCERS, BATTLE_ESSENTIAL)]:
		for k: String in ["sif", "idf", "shield"]:
			if float(side[k]) < ratio:
				return false
	return true


func saucer_ratio() -> float:
	return _side(SAUCER_PRODUCERS, SAUCER_ESSENTIAL)["ratio"]


func update(_snap: Dictionary) -> void:
	_bring_saucer_reactors_online()
	match state:
		"preparing":
			_prep_left -= 1
			if _prep_left <= 0:
				_separate()
		"separated":
			if decay_left > 0:
				decay_left -= 1
				if saucer_ratio() < float(rt.tune("separation", "breakup_ratio")):
					_weak += 1
					if _weak >= int(rt.tune("separation", "breakup_hold")):
						rt.destroy_ship("saucer_breakup")
				else:
					_weak = 0
				if decay_left == 0:
					rt.event("warp_field_decayed", {})
		"rejoining":
			_rejoin_left -= 1
			if _rejoin_left <= 0:
				_join()


## The saucer reactors go online as soon as their start-up is done, from the moment the sequence runs (D-MODE-024).
func _bring_saucer_reactors_online() -> void:
	for id: String in ["impulse_saucer_1", "impulse_saucer_2"]:
		var st: String = rt.comp(id).get("state", "")
		if st != "standby":
			_online_sent[id] = false
		elif (state == "preparing" or state == "separated") and not _online_sent.get(id, false):
			_online_sent[id] = true
			rt.cmd({"type": "reactor_online", "target": id})


func _separate() -> void:
	for id: String in LINKS:
		rt.cmd({"type": "cut_conduit", "target": id})
	state = "separated"
	rt.modes.mode = "separated_flight"
	rt.modes.alert = "red"
	decay_left = int(rt.tune("separation", "decay_ticks")) if rt.propulsion.warp > 0.0 else 0
	_weak = 0
	rt.nacelles.on_separation()
	rt.event("separated", {"warp_decay_s": float(decay_left) * Sim.DT})


func _join() -> void:
	for p in 9:
		seat_failed[p] = false
		if not _manual and rt.rng.randf() < float(rt.tune("separation", "pair_fail_chance")):
			seat_failed[p] = true
	for id: String in LINKS:
		rt.cmd({"type": "restore_conduit", "target": id})
	state = "docked"
	rt.modes.mode = "cruise"
	rt.modes.alert = "green"
	rt.nacelles.on_rejoin()
	rt.event("rejoined", {"failed_pairs": failed_pairs()})


func section() -> Dictionary:
	var n := failed_pairs()
	return {
		"state": state, "latches": 0 if state == "separated" else 18 - 2 * n,
		"failed_pairs": n, "umbilicals_safe": umbilicals_safe(), "battle_crewed": battle_crewed,
		"warp_decay_s": float(decay_left) * Sim.DT,
		"sides": {"saucer": _side(SAUCER_PRODUCERS, SAUCER_ESSENTIAL), "battle": _side(BATTLE_PRODUCERS, BATTLE_ESSENTIAL)},
	}


func sections() -> Dictionary:
	return {"separation": section()}


func validate_state(d: Dictionary) -> bool:
	var sf: Array = d["seat_failed"]
	if sf.size() != seat_failed.size():
		return false
	for b: Variant in sf:
		if typeof(b) != TYPE_BOOL:
			return false
	return ["docked", "preparing", "separated", "rejoining"].has(d["state"])

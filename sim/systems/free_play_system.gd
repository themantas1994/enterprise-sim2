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
var fp_seed: int = 0  # free play draws from its own generator, so a diagnostic or Borg draw on rt.rng cannot shift the faults
var fp_state: int = 0
var fault_mode: String = "seeded"  # Phase 10: "seeded" random faults, "quiet" none at all, "manual" only the player's sandbox_fault
var start_config: String = "cruise"  # Phase 10: the starting configuration chosen for this run (kept so a reset can repeat it)
var _c_rng: Variant = null  # RandomNumberGenerator rebuilt from fp_seed and fp_state


func start(seed_value: int) -> void:
	active = true
	seed_in = seed_value
	faults_raised = 0
	faults = []
	elapsed = 0
	resolved_n = 0
	last_warning = ""
	next_fault_ticks = int(rt.tune("free_play", "grace_ticks"))
	fp_seed = seed_value ^ 0xF4EE
	_c_rng = null
	fp_state = 0
	_rng()  # sets fp_state from the fresh generator
	fp_state = _c_rng.state


## Phase 10 sandbox: starting configurations and fault modes (see ShipRuntime.start_free_play), and the fault families the
## player can inject. The random draw keeps FAMILIES alone, so the seeded sequences do not change.
const CONFIGS := ["cruise", "cold_aux", "warp_ready"]
const MODES := ["seeded", "quiet", "manual"]
const INJECTABLE := ["eps_conduit_cut", "coolant_leak", "nacelle_injector"]
const FAMILIES := ["coolant_leak", "sif_idf_loss", "computer_core_loss", "fire", "nacelle_injector"]
const GENERATORS := [
	"sif_gen_p1", "sif_gen_p2", "sif_gen_p3", "sif_gen_s1", "sif_gen_s2",
	"idf_gen_p1", "idf_gen_p2", "idf_gen_p3", "idf_gen_p4", "idf_gen_e1", "idf_gen_e2",
]
const CORES := ["computer_core_p1", "computer_core_p2", "computer_core_e1"]
const LEAD_KEY := {
	"coolant_leak": "leak_lead", "sif_idf_loss": "gen_lead", "computer_core_loss": "comp_lead", "fire": "fire_lead",
	"nacelle_injector": "inj_lead",
}


func _t(key: String) -> float:
	return float(rt.tune("free_play", key))


func update(_snap: Dictionary) -> void:
	if not active or rt.destroyed:
		return
	elapsed += 1
	for f: Dictionary in faults:
		if not f["resolved"]:
			_advance(f)
	if fault_mode != "seeded" or _busy():
		return
	if next_fault_ticks > 0:
		next_fault_ticks -= 1
	if next_fault_ticks == 0:
		_decide()


## Sandbox commands (Phase 10): sandbox_fault_mode {value}, sandbox_fault {kind, target}. An injected fault is a normal
## free-play fault record without the warning lead: the same effects as the seeded ones, the same resolution tracking.
func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	if type == "sandbox_fault_mode":
		var e := chk_str(cmd, "value", MODES)
		if e != "":
			return no(e)
		if not active:
			return no("free play is not running")
		fault_mode = cmd["value"]
		return ok()
	if type != "sandbox_fault":
		return null
	var e2 := chk_str(cmd, "kind", INJECTABLE)
	if e2 == "":
		e2 = chk_str(cmd, "target")
	if e2 != "":
		return no(e2)
	if not active:
		return no("free play is not running")
	if fault_mode == "quiet":
		return no("quiet operation: switch the fault mode to manual or seeded to inject faults")
	var kind: String = cmd["kind"]
	var target: String = cmd["target"]
	for f: Dictionary in faults:
		if f["family"] == kind and f["target"] == target and not f["resolved"]:
			return no("%s on %s is already raised and not yet resolved" % [kind, target])
	if not _candidates(kind).has(target):
		return no(_why_not(kind, target))
	faults_raised += 1
	var f := {
		"id": "fp_%03d" % faults_raised, "family": kind, "target": target, "raised_tick": -1,
		"warned_tick": rt.sim.tick, "resolved": false, "applied": false, "escalated": false, "due": rt.sim.tick,
	}
	faults.append(f)   # applied by the next update, like a seeded fault whose lead has ended
	return ok()


## Why `target` cannot take a fault of `kind` right now (the same preconditions as the seeded faults).
func _why_not(kind: String, target: String) -> String:
	match kind:
		"eps_conduit_cut":
			return "%s is not an intact EPS conduit" % target
		"coolant_leak":
			return "a coolant leak needs the warp core online and the core loop undamaged (target coolant_core)"
		_:
			return "the %s nacelle cannot take an injector fault now (detached, injectors closed or already faulty)" % target


func load_state(d: Dictionary) -> bool:
	var d2 := d.duplicate()
	for k: String in ["fault_mode", "start_config"]:   # saves from before Phase 10 lack them
		if not d2.has(k):
			d2[k] = get(k)
	return super.load_state(d2)


func _rng() -> RandomNumberGenerator:
	if _c_rng == null:
		_c_rng = RandomNumberGenerator.new()
		_c_rng.seed = fp_seed
		if fp_state != 0:
			_c_rng.state = fp_state
	return _c_rng


func after_load(_snap: Dictionary) -> void:
	_c_rng = null


## One decision: always three draws from the free-play generator (family, target, gap), whether or not a fault can be
## raised.
func _decide() -> void:
	var g := _rng()
	var u_family: float = g.randf()
	var u_target: float = g.randf()
	var u_gap: float = g.randf()
	fp_state = g.state
	var fam: String = FAMILIES[mini(int(u_family * FAMILIES.size()), FAMILIES.size() - 1)]
	next_fault_ticks = int(_t("min_gap")) + int(-log(1.0 - u_gap) * _t("mean_gap"))
	var cands := _candidates(fam)
	if cands.is_empty():
		next_fault_ticks = int(_t("retry_ticks"))
		return
	raise_fault(fam, cands[mini(int(u_target * cands.size()), cands.size() - 1)])


## Starts a fault: the warning now, the effect after the family's lead. Internal call of the draw above; the
## survivability tests use it to probe one family at a time.
func raise_fault(fam: String, target: String) -> void:
	faults_raised += 1
	var lead := int(_t(LEAD_KEY[fam]))
	var f := {
		"id": "fp_%03d" % faults_raised, "family": fam, "target": target, "raised_tick": -1,
		"warned_tick": rt.sim.tick, "resolved": false, "applied": false, "escalated": false, "due": rt.sim.tick + lead,
	}
	faults.append(f)
	last_warning = _text(fam, target)
	rt.event("free_play_warning", {"id": f["id"], "family": fam, "target": target, "lead_ticks": lead, "text": last_warning})


func _text(fam: String, target: String) -> String:
	match fam:
		"coolant_leak":
			return "Warning: coolant pressure falling in the warp core loop."
		"sif_idf_loss":
			return "Warning: %s is reporting a failing field coil." % target
		"computer_core_loss":
			return "Warning: %s is reporting a hardware fault." % target
		"fire":
			return "Warning: smoke detected in %s." % target
	return "Warning: plasma injector timing drift on the %s nacelle." % target


## Targets a fault of the family may use right now (its precondition, ADR 0004 section 2).
func _candidates(fam: String) -> Array:
	var out: Array = []
	match fam:
		"eps_conduit_cut":
			for id: String in rt.components():
				var c: Dictionary = rt.comp(id)
				if c.get("kind", "") == "conduit" and float(c.get("integrity", 0.0)) >= 100.0:
					out.append(id)
		"coolant_leak":
			if rt.comp("warp_core").get("state", "") == "online" and float(rt.comp("coolant_core").get("integrity", 0.0)) >= 100.0:
				out.append("coolant_core")
		"sif_idf_loss":
			var healthy := {"sif": [], "idf": []}
			for id: String in GENERATORS:
				if float(rt.comp(id).get("integrity", 0.0)) >= 100.0:
					healthy[id.left(3)].append(id)
			for k: String in healthy:
				if healthy[k].size() >= 2:
					out.append_array(healthy[k])
		"computer_core_loss":
			# all three cores healthy and online; the engineering core is spared while the ship is separated (D-COMP-007)
			var okc: Array = []
			for id: String in CORES:
				if float(rt.comp(id).get("integrity", 0.0)) >= 100.0 and not rt.computer.offline[id.right(2)]:
					okc.append(id)
			if okc.size() == 3:
				for id: String in okc:
					if id != "computer_core_e1" or rt.separation.state != "separated":
						out.append(id)
		"fire":
			for z: String in EnvironmentSystem.ZONES:
				var fz: Dictionary = rt.environment.fire[z]
				if float(fz["level"]) <= 0.0 and not fz["vented"]:
					out.append(z)
		"nacelle_injector":
			for side: String in NacelleSystem.SIDES:
				if rt.nacelles.attached[side] and not rt.nacelles.closed[side] and rt.nacelles.fault_rate[side] <= 0.0:
					out.append(side)
	return out


func _advance(f: Dictionary) -> void:
	var now: int = rt.sim.tick
	if not f["applied"]:
		if now >= int(f["due"]):
			if _candidates(f["family"]).has(f["target"]):
				_apply(f)
			else:
				_cancel(f)  # the player changed the situation during the lead (vented the zone, closed the injectors, ...)
		return
	var fam: String = f["family"]
	var esc := false
	var res := false
	match fam:
		"coolant_leak":
			res = float(rt.comp("coolant_core")["integrity"]) >= 100.0 and rt.coolant.level["coolant_core"] >= _t("ok_level") \
				and not rt.coolant.isolated["coolant_core"]
			esc = float(rt.comp("warp_core")["temp"]) >= _t("esc_core_temp")
		"sif_idf_loss", "computer_core_loss", "eps_conduit_cut":
			res = float(rt.comp(f["target"])["integrity"]) >= 100.0
			esc = now - int(f["raised_tick"]) >= int(_t("slow_esc_ticks"))  # still down: nothing destructive, but a reminder
		"fire":
			res = float(rt.environment.fire[f["target"]]["level"]) <= 0.0
			esc = float(rt.environment.fire[f["target"]]["level"]) >= _t("esc_fire")
		"nacelle_injector":
			var side: String = f["target"]
			if rt.nacelles.closed[side] and rt.nacelles.fault_rate[side] > 0.0:
				rt.nacelles.inject_fault(side, 0.0)  # closing the injectors stops the fault (D-NAC-016)
			res = rt.nacelles.fault_rate[side] <= 0.0
			esc = float(rt.nacelles.heat[side]) >= _t("esc_coil_heat")
	if res:
		f["resolved"] = true
		resolved_n += 1
		rt.event("free_play_resolved", {"id": f["id"], "family": fam, "target": f["target"], "text": "%s resolved" % f["id"]})
		return
	if esc and not f["escalated"]:
		f["escalated"] = true
		last_warning = "Second warning: %s is getting worse (%s)." % [f["id"], fam]
		rt.event("free_play_escalation", {"id": f["id"], "family": fam, "target": f["target"], "text": last_warning})


func _cancel(f: Dictionary) -> void:
	f["applied"] = true
	f["resolved"] = true
	rt.event("free_play_resolved", {"id": f["id"], "family": f["family"], "target": f["target"], "text": "%s cancelled: the situation changed" % f["id"]})


func _apply(f: Dictionary) -> void:
	f["applied"] = true
	f["raised_tick"] = rt.sim.tick
	match f["family"]:
		"coolant_leak":
			rt.coolant.reserve = maxf(rt.coolant.reserve, _t("reserve_min"))  # resupply, so the loop can always be refilled
			rt.cmd({"type": "damage", "target": "coolant_core", "amount": _t("leak_damage")})
		"sif_idf_loss", "computer_core_loss", "eps_conduit_cut":
			rt.cmd({"type": "damage", "target": f["target"], "amount": 100.0})
		"fire":
			rt.environment.fire_ignite(f["target"], _t("fire_level"))
		"nacelle_injector":
			rt.nacelles.inject_fault(f["target"], _t("inj_rate"))
	rt.event("free_play_fault", {"id": f["id"], "family": f["family"], "target": f["target"], "text": "fault %s raised on %s" % [f["id"], f["target"]]})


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
		"active": active, "seed": seed_in, "mode": fault_mode, "config": start_config, "faults_raised": faults_raised, "active_faults": out,
		"next_fault_ticks": next_fault_ticks if active and not _busy() else -1,
		"facts": {"elapsed_ticks": elapsed, "resolved": resolved_n, "last_warning": last_warning},
	}}


func _busy() -> bool:
	for f: Dictionary in faults:
		if not f["resolved"]:
			return true
	return false


func validate_state(d: Dictionary) -> bool:
	if not MODES.has(d["fault_mode"]) or not CONFIGS.has(d["start_config"]):
		return false
	for f: Variant in d["faults"]:
		if not dict_of(f, {
			"id": TYPE_STRING, "family": TYPE_STRING, "target": TYPE_STRING, "raised_tick": TYPE_INT, "warned_tick": TYPE_INT,
			"resolved": TYPE_BOOL, "applied": TYPE_BOOL, "escalated": TYPE_BOOL, "due": TYPE_INT,
		}):
			return false
		if not (FAMILIES.has(f["family"]) or f["family"] == "eps_conduit_cut"):
			return false
		var t: String = f["target"]
		if not (rt.components().has(t) or EnvironmentSystem.ZONES.has(t) or NacelleSystem.SIDES.has(t)):
			return false
	return true

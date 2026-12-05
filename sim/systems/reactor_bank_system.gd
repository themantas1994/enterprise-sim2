class_name ReactorBankSystem
extends ShipSystem
## Per-engine reactor state (Phase 9 K1): the four main impulse engines, the two saucer groups of two engines, the four
## spare reaction chamber modules and the two auxiliary fusion generators get a state of their own. Engines and spares
## are junction components of the ship file with integrity (like the nacelle coils, ADR 0003 section 1): damage, repair
## and the damage-control teams use the existing component commands on their ids.
##
## Output (D-REACT-001): per group, working = engines with integrity above 0; each tick
## rt.set_scale(group, "engines", working / total). A group with no working engine delivers nothing; at full strength the
## scale is 1 and the power budget does not change. The three reaction chambers of an engine are not tracked one by one
## (D-IMP-013): they share the engine's state.
## Engine state (D-REACT-002), from the group's reactor state and the engine's integrity:
##   integrity 0 -> failed; group cold -> cold; startup -> starting; standby -> standby; online -> online, or overload while
##   the group delivers more than its rated output (rated x scale); overload -> overload; containment_failing, breach,
##   ejected -> failed.
## Spare modules (D-REACT-003, D-REACT-004): state only, they supply nothing. failed at integrity 0; hot_standby while the
## backup rule keeps the saucer groups at hot standby (mode yellow_alert: spares 1 and 2; red_alert: all four, mirroring
## ModeSystem and the simplification backup_reactor_naming); else standby.
## Auxiliary fusion generators (D-REACT-005): failed at integrity 0; off at 0 MW; overload above the rated output; else online.
## Snapshot ship.reactors: {impulse_main, impulse_saucer_1, impulse_saucer_2: {engines [{id, state, integrity, ok}], working,
## total, scale, state, output_mw, rated_mw}, spares [{id, state, integrity}], aux {aux_fusion_1, aux_fusion_2: {state,
## output_mw, rated_mw}}}.
##
## Phase 9 additions: no new command and no random fault; the state is derived each tick, so the system keeps no variables
## and the generic save and load needs nothing beyond the scales the runtime already stores.

const GROUPS := {
	"impulse_main": ["impulse_main_eng_1", "impulse_main_eng_2", "impulse_main_eng_3", "impulse_main_eng_4"],
	"impulse_saucer_1": ["impulse_saucer_1_eng_1", "impulse_saucer_1_eng_2"],
	"impulse_saucer_2": ["impulse_saucer_2_eng_1", "impulse_saucer_2_eng_2"],
}
const SPARES := ["spare_chamber_1", "spare_chamber_2", "spare_chamber_3", "spare_chamber_4"]
const AUX := ["aux_fusion_1", "aux_fusion_2"]
const ENGINE_STATES := ["cold", "starting", "online", "standby", "overload", "failed"]
const FSM_TO_ENGINE := {
	"cold": "cold", "startup": "starting", "standby": "standby", "online": "online", "overload": "overload",
	"containment_failing": "failed", "breach": "failed", "ejected": "failed",
}


func working(group: String) -> int:
	var n := 0
	for id: String in GROUPS[group]:
		if rt.alive(id):
			n += 1
	return n


func scale(group: String) -> float:
	return float(working(group)) / float((GROUPS[group] as Array).size())


func update(_snap: Dictionary) -> void:
	for group: String in GROUPS:
		rt.set_scale(group, "engines", scale(group))


func _rated(id: String) -> float:
	return float(rt.def(id).get("rated", 0.0))


func _group(group: String) -> Dictionary:
	var c: Dictionary = rt.comp(group)
	var w := working(group)
	var total: int = (GROUPS[group] as Array).size()
	var sc := float(w) / float(total)
	var out_mw := float(c.get("power", 0.0))
	var rated := _rated(group) * sc
	var fsm: String = str(c.get("state", "cold"))
	var engines: Array = []
	for id: String in GROUPS[group]:
		var integ := float(rt.comp(id).get("integrity", 0.0))
		var st := "failed"
		if integ > 0.0:
			st = str(FSM_TO_ENGINE.get(fsm, "cold"))
			if st == "online" and out_mw > rated + 1e-6:
				st = "overload"
		engines.append({"id": id, "state": st, "integrity": integ, "ok": integ > 0.0})
	return {
		"engines": engines, "working": w, "total": total, "scale": sc,
		"state": fsm, "output_mw": out_mw, "rated_mw": rated,
	}


func _spare_state(n: int) -> String:
	var id: String = SPARES[n]
	if not rt.alive(id):
		return "failed"
	var mode: String = str(rt.modes.mode) if rt.modes != null else "cruise"
	var hot := 0
	if mode == "yellow_alert":
		hot = 2
	elif mode == "red_alert":
		hot = 4
	return "hot_standby" if n < hot else "standby"


func _aux(id: String) -> Dictionary:
	var c: Dictionary = rt.comp(id)
	var out_mw := float(c.get("power", 0.0))
	var rated := _rated(id)
	var st := "online"
	if not rt.alive(id):
		st = "failed"
	elif out_mw <= 0.01:
		st = "off"
	elif out_mw > rated + 1e-6:
		st = "overload"
	return {"state": st, "output_mw": out_mw, "rated_mw": rated}


func section() -> Dictionary:
	var out := {}
	for group: String in GROUPS:
		out[group] = _group(group)
	var spares: Array = []
	for n in SPARES.size():
		var id: String = SPARES[n]
		spares.append({"id": id, "state": _spare_state(n), "integrity": float(rt.comp(id).get("integrity", 0.0))})
	out["spares"] = spares
	var aux := {}
	for id: String in AUX:
		aux[id] = _aux(id)
	out["aux"] = aux
	return out


func sections() -> Dictionary:
	return {"reactors": section()}

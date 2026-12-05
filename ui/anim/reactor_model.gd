class_name ReactorModel
extends RefCounted
## Phase 9 A3, fusion reactors: a pure model from a snapshot (and the previous one) to what the reactor strip shows. Reads `ship.reactors` (ADR 0003 and the
## Phase 9 design: per engine state, spare chamber modules, auxiliary fusion generators; the group's reactor state, output and rated MW) only.
## Per impulse group: 4 main engines, 2 saucer groups of 2 engines, 3 reaction chambers each (D-IMP-009, D-IMP-013); the chambers share their engine's state,
## so each engine carries `chambers` = 3 copies of it. Spare modules: 4 (D-IMP-014), state only. Auxiliary fusion generators: 2 (D-IMP-010).
## Result: {groups: Array of {id, label, level, state, glow 0..1.25, overload, working, total, scale, output_mw, rated_mw, engines: [{id, state, ok, chambers}]},
## spares: [{id, state}], aux: [{id, label, level, state, glow}], events: {engine_lost: [ids], engine_restored: [ids]}, total_mw}.
## level (the one word of the picture): idle (cold or standby, nothing delivered), normal, stressed (overload, or engines lost but some working), failed (no working
## engine, or the reactor failing), lost (breach or ejected). Tuning: ledger rows D-ANIM-110 to D-ANIM-114.

const GROUP_IDS := ["impulse_main", "impulse_saucer_1", "impulse_saucer_2"]
const GROUP_LABELS := {"impulse_main": "MAIN IMPULSE", "impulse_saucer_1": "SAUCER IMPULSE 1", "impulse_saucer_2": "SAUCER IMPULSE 2"}
const AUX_IDS := ["aux_fusion_1", "aux_fusion_2"]
const CHAMBERS := 3
const GLOW_MAX := 1.25                    # a group at 125 percent of its rating shows a full overload glow
const STARTING_GLOW := 0.3
const STANDBY_GLOW := 0.15
const LOST_STATES := ["breach", "ejected"]
const FAILED_STATES := ["containment_failing"]


static func _dict(v: Variant) -> Dictionary:
	return v as Dictionary if typeof(v) == TYPE_DICTIONARY else {}


static func _arr(v: Variant) -> Array:
	return v as Array if typeof(v) == TYPE_ARRAY else []


static func _reactors(snap: Dictionary) -> Dictionary:
	return _dict(_dict(snap.get("ship", {})).get("reactors", {}))


static func _group_glow(state: String, out_mw: float, rated_mw: float) -> float:
	match state:
		"startup":
			return STARTING_GLOW
		"standby":
			return STANDBY_GLOW
		"online", "overload":
			return clampf(out_mw / maxf(rated_mw, 1.0), 0.0, GLOW_MAX) if rated_mw > 0.0 else 0.0
	return 0.0


static func group(r: Dictionary, id: String) -> Dictionary:
	var g := _dict(r.get(id, {}))
	var state := str(g.get("state", "cold"))
	var out_mw := float(g.get("output_mw", 0.0))
	var rated := float(g.get("rated_mw", 0.0))
	var engines: Array = []
	var failed_eng := 0
	for e: Variant in _arr(g.get("engines", [])):
		var ed := _dict(e)
		var est := str(ed.get("state", "cold"))
		if est == "failed":
			failed_eng += 1
		var ch: Array = []
		for i in CHAMBERS:
			ch.append(est)
		engines.append({"id": str(ed.get("id", "")), "state": est, "ok": bool(ed.get("ok", true)), "chambers": ch})
	var total := int(g.get("total", engines.size()))
	var working := int(g.get("working", total - failed_eng))
	var glow := _group_glow(state, out_mw, rated)
	var level := "normal"
	if LOST_STATES.has(state):
		level = "lost"
	elif FAILED_STATES.has(state) or (total > 0 and working <= 0 and not g.is_empty()):
		level = "failed"
	elif state == "cold" or state == "startup" or state == "standby":
		level = "idle"
	elif state == "overload" or (state == "online" and out_mw > rated + 1e-6 and rated > 0.0) or (total > 0 and working < total):
		level = "stressed"
	if level == "failed" or level == "lost":
		glow = 0.0
	return {
		"id": id, "label": str(GROUP_LABELS.get(id, id)), "level": level, "state": state, "glow": glow,
		"overload": level == "stressed" and glow > 1.0, "working": working, "total": total, "scale": float(g.get("scale", 1.0)),
		"output_mw": out_mw, "rated_mw": rated, "engines": engines,
	}


static func view(snap: Dictionary, prev: Dictionary = {}) -> Dictionary:
	var r := _reactors(snap)
	var groups: Array = []
	var total_mw := 0.0
	for id: String in GROUP_IDS:
		var g := group(r, id)
		groups.append(g)
		total_mw += float(g["output_mw"])
	var spares: Array = []
	for s: Variant in _arr(r.get("spares", [])):
		var sd := _dict(s)
		spares.append({"id": str(sd.get("id", "")), "state": str(sd.get("state", "standby"))})
	var aux: Array = []
	var ad := _dict(r.get("aux", {}))
	for id: String in AUX_IDS:
		var a := _dict(ad.get(id, {}))
		var st := str(a.get("state", "off"))
		var out_mw := float(a.get("output_mw", 0.0))
		var rated := float(a.get("rated_mw", 0.0))
		var level := "idle"
		if st == "failed":
			level = "failed"
		elif st == "overload":
			level = "stressed"
		elif st == "online":
			level = "normal"
		aux.append({"id": id, "label": "AUX FUSION " + id.trim_prefix("aux_fusion_"), "level": level, "state": st,
			"glow": clampf(out_mw / maxf(rated, 1.0), 0.0, GLOW_MAX) if st == "online" or st == "overload" else 0.0, "output_mw": out_mw})
		total_mw += out_mw
	var lost: Array = []
	var back: Array = []
	var before := _reactors(prev)
	if not before.is_empty():
		for id: String in GROUP_IDS:
			var was := {}
			for e: Variant in _arr(_dict(before.get(id, {})).get("engines", [])):
				was[str(_dict(e).get("id", ""))] = bool(_dict(e).get("ok", true))
			for e: Variant in _arr(_dict(r.get(id, {})).get("engines", [])):
				var ed := _dict(e)
				var eid := str(ed.get("id", ""))
				if was.has(eid):
					if was[eid] and not bool(ed.get("ok", true)):
						lost.append(eid)
					elif not was[eid] and bool(ed.get("ok", true)):
						back.append(eid)
	return {"groups": groups, "spares": spares, "aux": aux, "events": {"engine_lost": lost, "engine_restored": back}, "total_mw": total_mw}

class_name FieldModel
extends RefCounted
## Phase 9 A5: the pure model of the SIF and IDF field display. `view(snap, prev, opts)` reads `ship.sif_idf` (ADR 0003 section 2) and
## gives what FieldView draws; static, never throws, a valid still picture for `{}`. `opts` = {reduced, degraded}: reduced motion keeps
## the same outline weights and styles without the pulse, degraded (PerfGuard latched) drops the pulse too.
## The generator counts are the sim's (SifIdfSystem: 5 SIF generators, 3 + 2, D-SIF-002 to D-SIF-004; 6 IDF generators, 4 + 2,
## D-IDF-002 to D-IDF-004). Tuning constants are ledger rows D-ANIM-037 to D-ANIM-041 (docs/ledger_pending_lyra1.md).

const SIF_GENS := 5
const IDF_GENS := 6
const IDLE_STRENGTH := 0.02          # both fields below this: fields off
const STRONG := 0.75                 # at or above: solid outline
const WEAK := 0.25                   # at or above: dashed outline, below: dotted
const WEIGHT_MIN := 1.0              # outline weight in dp at strength 0 ...
const WEIGHT_SPAN := 5.0             # ... plus this at strength 1
const DEGRADED_FACTOR := 0.6         # a hull below the cruise rule (degraded_hulls) draws thinner and dashed
const LADDER_TEXT := ["NOMINAL", "YELLOW ALERT", "DROP FROM WARP, IMPULSE CAP", "RED ALERT"]   # D-SIF-016 to D-SIF-018

const ST_IDLE := "idle"
const ST_NORMAL := "normal"
const ST_STRESSED := "stressed"
const ST_FAILED := "failed"
const ST_LOST := "lost"


static func _dict(v: Variant) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _arr(v: Variant) -> Array:
	return v if typeof(v) == TYPE_ARRAY else []


static func _sec(snap: Dictionary) -> Dictionary:
	return _dict(_dict(snap.get("ship", {})).get("sif_idf", {}))


static func _left(v: Variant) -> int:
	var d := _dict(v)
	return maxi(0, int(d.get("primary", 0))) + maxi(0, int(d.get("secondary", 0)))


static func _style(strength: float) -> String:
	if strength >= STRONG:
		return "solid"
	return "dashed" if strength >= WEAK else "dotted"


static func view(snap: Dictionary, prev: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var s := _sec(snap)
	var ps := _sec(prev)
	var reduced := bool(opts.get("reduced", false))
	var degraded := bool(opts.get("degraded", false))
	var sif := clampf(float(s.get("sif_strength", 0.0)), 0.0, 1.0)
	var idf := clampf(float(s.get("idf_strength", 0.0)), 0.0, 1.0)
	var sif_lost := clampi(int(s.get("sif_lost", 0)), 0, SIF_GENS)
	var idf_lost := clampi(int(s.get("idf_lost", 0)), 0, IDF_GENS)
	var ladder := clampi(int(s.get("ladder", 0)), 0, 3)
	var deg := _dict(s.get("degraded_hulls", {}))
	var sif_left := _left(s.get("sif_backup_units_left", {}))
	var idf_left := _left(s.get("idf_backup_units_left", {}))
	var sif_backup := sif_lost > 0 and sif_left > 0         # a hull's backups cover its lost generators
	var idf_backup := idf_lost > 0 and idf_left > 0
	var weakest := minf(sif, idf)
	var hulls := {}
	var degraded_names: Array = []
	for h: String in ["primary", "secondary"]:
		var sd := _arr(deg.get("sif", [])).has(h)
		var idd := _arr(deg.get("idf", [])).has(h)
		var fs := sif * (DEGRADED_FACTOR if sd else 1.0)
		var fi := idf * (DEGRADED_FACTOR if idd else 1.0)
		hulls[h] = {
			"sif_degraded": sd, "idf_degraded": idd,
			"sif_weight": WEIGHT_MIN + WEIGHT_SPAN * fs, "idf_weight": WEIGHT_MIN + WEIGHT_SPAN * fi,
			"sif_style": "dashed" if sd and sif >= WEAK else _style(fs), "idf_style": "dashed" if idd and idf >= WEAK else _style(fi),
		}
		if sd:
			degraded_names.append("SIF " + h.to_upper())
		if idd:
			degraded_names.append("IDF " + h.to_upper())
	var state := ST_NORMAL
	if ladder >= 3 or (weakest < IDLE_STRENGTH and (sif_lost > 0 or idf_lost > 0)):
		state = ST_LOST
	elif sif < IDLE_STRENGTH and idf < IDLE_STRENGTH:
		state = ST_IDLE
	elif ladder == 2 or weakest < WEAK:
		state = ST_FAILED
	elif ladder == 1 or sif_lost > 0 or idf_lost > 0 or weakest < STRONG or not degraded_names.is_empty():
		state = ST_STRESSED
	var pulses := {ST_IDLE: 0, ST_NORMAL: 1, ST_STRESSED: 2, ST_FAILED: 3, ST_LOST: 0}[state] as int
	var newly := not ps.is_empty() and (sif_lost > int(ps.get("sif_lost", 0)) or idf_lost > int(ps.get("idf_lost", 0)))
	return {
		"state": state, "sif": sif, "idf": idf, "sif_lost": sif_lost, "idf_lost": idf_lost,
		"sif_marks": _marks(SIF_GENS, sif_lost), "idf_marks": _marks(IDF_GENS, idf_lost),
		"hulls": hulls, "degraded": degraded_names, "ladder": ladder, "ladder_text": LADDER_TEXT[ladder],
		"accel_ratio": clampf(float(s.get("accel_ratio", 1.0)), 0.0, 1.0), "speed_limit": clampf(float(s.get("speed_limit", 1.0)), 0.0, 1.0),
		"sif_backup": sif_backup, "idf_backup": idf_backup, "sif_backup_left": sif_left, "idf_backup_left": idf_left,
		"standby_mw": maxf(0.0, float(s.get("sif_standby_mw", 0.0))) + maxf(0.0, float(s.get("idf_standby_mw", 0.0))),
		"new_lost": newly, "pulses": pulses, "pulse": pulses > 0 and not reduced and not degraded,
		"motion": not reduced, "degraded_view": degraded,
	}


## One mark per generator: true = working (filled), false = lost (hollow, drawn from the end of the row).
static func _marks(total: int, lost: int) -> Array:
	var out: Array = []
	for i in range(total):
		out.append(i < total - lost)
	return out

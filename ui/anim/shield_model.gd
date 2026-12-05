class_name ShieldModel
extends RefCounted
## Phase 9 A1: the pure model of the shield display. `view(snap, prev, opts)` turns a snapshot (SimHost.snapshot shape) and the previous
## one into what ShieldView draws; static, no nodes, never throws, a valid still picture for `{}`. `opts` carries {reduced: bool,
## degraded: bool}: reduced motion gives the same facts without motion (a ripple becomes a fixed mark), degraded (PerfGuard latched)
## drops the flicker. Tuning constants are ledger rows D-ANIM-030 to D-ANIM-036.
## Values from the manual or the sim: backups run at 65 percent (D-SHLD-010), the warp coupling loses 32 percent without compensation
## (D-SHLD-020); the shields section is `ship.shields` (ADR 0003 section 2).

const FACINGS := ["fore", "aft", "port", "stbd"]
const RIPPLE_MIN := 0.02             # a facing level drop smaller than this (0..1) is regeneration noise, no ripple
const RIPPLE_GAIN := 6.0             # ripple strength = drop * gain, clamped to RIPPLE_FLOOR..1
const RIPPLE_FLOOR := 0.3
const IDLE_LEVEL := 0.02             # all facings below this: shields down
const COLLAPSE_LEVEL := 0.10         # a facing below this while the shields are up is collapsing
const COLLAPSE_FRAC := 0.5           # ... and below this share of the level the grid is commanded to hold (ship.shields.targets)
const CAPACITY_LOW := 0.5            # generator capacity (0..1) below this counts as low
const DENSITY_MIN := 3               # shimmer dashes on a facing at low level
const DENSITY_MAX := 12
const SPEED_MAX := 3                 # shimmer loops per animation loop at the top of the frequency range
const FREQ_RANGE := 999.0            # shield_set accepts 0..999 (panel_shields)
const BACKUP_PCT := 65               # D-SHLD-010
const COUPLING_PCT := 32             # D-SHLD-020, shown when the sim does not give a figure

const ST_IDLE := "idle"
const ST_NORMAL := "normal"
const ST_STRESSED := "stressed"
const ST_FAILED := "failed"
const ST_LOST := "lost"


static func _dict(v: Variant) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _ship(snap: Dictionary, section: String) -> Dictionary:
	return _dict(_dict(snap.get("ship", {})).get(section, {}))


static func view(snap: Dictionary, prev: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var sh := _ship(snap, "shields")
	var psh := _ship(prev, "shields")
	var reduced := bool(opts.get("reduced", false))
	var degraded := bool(opts.get("degraded", false))
	var motion := not reduced
	var lv := _dict(sh.get("levels", {}))
	var plv := _dict(psh.get("levels", {}))
	var freq := float(sh.get("frequency", 0.0))
	var weights := _dict(sh.get("weights", {}))
	var capacity := clampf(float(sh.get("capacity", 1.0)), 0.0, 1.0)
	var top := 0.0
	for f: String in FACINGS:
		top = maxf(top, clampf(float(lv.get(f, 0.0)), 0.0, 1.0))
	var raised := bool(sh.get("raised", true))
	var targets := _dict(sh.get("targets", {}))
	var up := raised and top >= IDLE_LEVEL
	var facings := {}
	var any_ripple := false
	var any_collapse := false
	for f: String in FACINGS:
		var level := clampf(float(lv.get(f, 0.0)), 0.0, 1.0)
		var drop := 0.0
		if plv.has(f):                                   # nothing to compare on the first snapshot: no ripple
			drop = clampf(float(plv[f]), 0.0, 1.0) - level
		var ripple := 0.0
		if drop >= RIPPLE_MIN:
			ripple = clampf(drop * RIPPLE_GAIN, RIPPLE_FLOOR, 1.0)
			any_ripple = true
		var collapse := up and level < COLLAPSE_LEVEL and (not targets.has(f) or level < float(targets[f]) * COLLAPSE_FRAC)
		any_collapse = any_collapse or collapse
		facings[f] = {
			"level": level, "weight": float(weights.get(f, 0.25)), "drop": maxf(drop, 0.0), "ripple": ripple,
			"density": 0 if level < IDLE_LEVEL else clampi(DENSITY_MIN + roundi(level * float(DENSITY_MAX - DENSITY_MIN)), DENSITY_MIN, DENSITY_MAX),
			"collapse": collapse,
			"style": "hollow" if level < IDLE_LEVEL else ("dashed" if collapse else "solid"),
		}
	var capacity_low := raised and capacity < CAPACITY_LOW
	var backup_units := int(sh.get("backup_units_used", 0))
	var failover_s := float(_ship(snap, "computer").get("failover_s", 0.0))
	var comp_on := bool(sh.get("compensation", true))
	var comp_ok := bool(sh.get("compensation_ok", true))
	var coupling_pct := float(_ship(snap, "propulsion").get("coupling_loss_pct", 0.0))
	var coupling := (not comp_on) or (not comp_ok) or coupling_pct > 0.0
	var borg := _dict(sh.get("borg", {}))
	var borg_on := bool(borg.get("active", false))
	var cues: Array = []                                   # most important first: a strip that is too short cuts the last ones
	if not raised:
		cues.append({"id": "down", "text": "SHIELDS DOWN"})
	if any_collapse or capacity_low:
		cues.append({"id": "collapse", "text": "COLLAPSE" if any_collapse else "CAPACITY %d%%" % roundi(capacity * 100.0)})
	if borg_on:
		cues.append({"id": "borg", "text": "BORG MATCH %d%%" % roundi(clampf(float(borg.get("match", 0.0)), 0.0, 1.0) * 100.0)})
	if coupling:
		var t := "COUPLING -%d%%" % roundi(coupling_pct if coupling_pct > 0.0 else float(COUPLING_PCT))
		if coupling_pct <= 0.0:
			t = "COMP OFF -%d%%" % COUPLING_PCT if not comp_on else "COMP FAILED -%d%%" % COUPLING_PCT
		cues.append({"id": "coupling", "text": t})
	if failover_s > 0.0:
		cues.append({"id": "failover", "text": "FAILOVER %.0f S" % ceilf(failover_s)})
	if backup_units > 0:
		cues.append({"id": "backup", "text": "BACKUP GEN x%d  %d%%" % [backup_units, BACKUP_PCT]})
	var state := ST_NORMAL
	if not up:
		state = ST_LOST if (raised and capacity < CAPACITY_LOW) else ST_IDLE   # shields wanted but gone, against shields simply down
	elif any_collapse:
		state = ST_FAILED
	elif capacity_low or backup_units > 0 or failover_s > 0.0 or coupling or any_ripple or borg_on or capacity < 1.0:
		state = ST_STRESSED
	return {
		"state": state, "facings": facings, "frequency": freq, "modulation": float(sh.get("modulation", 0.0)),
		"speed": 1 + mini(SPEED_MAX - 1, floori(clampf(freq, 0.0, FREQ_RANGE) / (FREQ_RANGE + 1.0) * float(SPEED_MAX))),
		"strength": clampf(float(sh.get("strength", 0.0)), 0.0, 1.0), "capacity": capacity,
		"backup": backup_units > 0, "backup_units": backup_units, "backup_pct": BACKUP_PCT,
		"failover": failover_s > 0.0, "failover_s": failover_s,
		"coupling": coupling, "coupling_pct": coupling_pct,
		"collapse": any_collapse or capacity_low, "flicker": (any_collapse or capacity_low) and motion and not degraded and state != ST_LOST,
		"ripple": any_ripple, "motion": motion, "degraded": degraded,
		"borg": borg_on, "borg_match": clampf(float(borg.get("match", 0.0)), 0.0, 1.0) if borg_on else 0.0,
		"cues": cues,
	}

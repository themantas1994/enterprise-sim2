class_name WeaponsModel
extends RefCounted
## Phase 9 A8: the pure model of the phaser and torpedo charge strip. `view(snap, prev, opts)` reads `ship.weapons.phasers`
## (standby cold|partial|full, arrays_on of 12, mw, charge), `ship.weapons.torpedoes.<fwd|aft|saucer>` (usable, loaded, primed, armed,
## reload_s), `torpedoes.stock` and the array and launcher components. A shot is `loaded` falling between two snapshots; the first snapshot
## (no `prev`) never shows one. No nodes, never throws, the empty snapshot is a valid idle still picture. `opts` {reduced, degraded, hidden}
## as in DeflectorBeamModel: reduced motion keeps every shape, takes away flicker. Manual values: 12 arrays (D-PHAS-006), 10 torpedoes per
## launcher (D-TORP-003), 3 launchers (D-TORP-002), 275 casings (D-TORP-004), reload 50 ticks of 0.1 s (D-TORP-013). Tuning: D-ANIM-070 to D-ANIM-074.

const ARRAYS := 12                          # D-PHAS-006
const LAUNCHERS := ["fwd", "aft", "saucer"]  # D-TORP-002
const LAUNCHER_COMP := {"fwd": "torpedo_launcher_fwd", "aft": "torpedo_launcher_aft", "saucer": "torpedo_launcher_saucer"}
const MAX_LOADED := 10                      # D-TORP-003
const RELOAD_REF_S := 5.0                   # D-TORP-013: reload_ticks 50 at 0.1 s; a draining arc is reload_s over this
const OUTLINE := {"cold": "dashed", "partial": "thin", "full": "thick"}   # D-ANIM-070: standby level as outline style


static func view(snap: Dictionary, prev: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var w := StripUtil.section(snap, "weapons")
	var empty := w.is_empty()
	var p := StripUtil.dict(w.get("phasers", {}))
	var standby := StripUtil.text(p.get("standby", "cold"), "cold")
	if not OUTLINE.has(standby):
		standby = "cold"
	var arrays_on := clampi(int(StripUtil.num(p.get("arrays_on", 0))), 0, ARRAYS)
	var arrays: Array = []
	var lost_arrays := 0
	for i in ARRAYS:
		var st := "off"
		if StripUtil.dead(StripUtil.comp(snap, "phaser_arr_%02d" % (i + 1))):
			st = "lost"
			lost_arrays += 1
		elif i < arrays_on:
			st = "lit"
		arrays.append({"i": i, "state": st})
	var feed_dead := StripUtil.dead(StripUtil.comp(snap, "phaser_array"))

	var tubes := StripUtil.dict(w.get("torpedoes", {}))
	var ptubes := StripUtil.dict(StripUtil.dict(StripUtil.section(prev, "weapons").get("torpedoes", {})))
	var launchers: Array = []
	var lost_launchers := 0
	var any_shot := false
	var any_armed := false
	var any_loaded := false
	for k: String in LAUNCHERS:
		var t := StripUtil.dict(tubes.get(k, {}))
		var pt := StripUtil.dict(ptubes.get(k, {}))
		var usable := StripUtil.flag(t.get("usable", false))
		var loaded := clampi(int(StripUtil.num(t.get("loaded", 0))), 0, MAX_LOADED)
		var primed := StripUtil.flag(t.get("primed", false))
		var armed := StripUtil.flag(t.get("armed", false))
		var reload := maxf(0.0, StripUtil.num(t.get("reload_s", 0.0)))
		var status := "ok"
		if StripUtil.dead(StripUtil.comp(snap, LAUNCHER_COMP[k])):
			status = "lost"
			lost_launchers += 1
		elif not usable:
			status = "closed"
		var shots := 0
		if status == "ok" and not pt.is_empty() and not t.is_empty():     # a dead or closed launcher fires nothing
			shots = maxi(0, clampi(int(StripUtil.num(pt.get("loaded", 0))), 0, MAX_LOADED) - loaded)
		any_shot = any_shot or shots > 0
		any_armed = any_armed or (armed and status == "ok")
		any_loaded = any_loaded or loaded > 0 or primed
		launchers.append({
			"id": k, "status": status, "usable": usable, "loaded": loaded, "primed": primed, "armed": armed,
			"icon": "armed" if armed else ("primed" if primed else "none"),
			"reload_s": reload, "reload_frac": clampf(reload / RELOAD_REF_S, 0.0, 1.0), "shot": shots > 0, "shots": shots,
		})

	var charge := clampf(StripUtil.num(p.get("charge", 0.0)), 0.0, 1.0)
	var lost_phasers := lost_arrays >= ARRAYS or feed_dead
	var state := "normal"
	if lost_phasers and lost_launchers >= LAUNCHERS.size():
		state = "lost"
	elif lost_launchers > 0 or lost_arrays > 0 or feed_dead:
		state = "failed"
	elif any_shot or any_armed:
		state = "stressed"
	elif standby == "cold" and arrays_on == 0 and charge <= 0.0 and not any_loaded:
		state = "idle"
	var reduced := StripUtil.flag(opts.get("reduced", false))
	var calm := reduced or StripUtil.flag(opts.get("degraded", false)) or StripUtil.flag(opts.get("hidden", false))
	return {
		"empty": empty, "state": state,
		"phasers": {"standby": standby, "outline": OUTLINE[standby], "arrays_on": arrays_on, "mw": StripUtil.num(p.get("mw", 0.0)), "charge": charge},
		"arrays": arrays, "lost_arrays": lost_arrays, "launchers": launchers, "lost_launchers": lost_launchers,
		"stock": int(StripUtil.num(tubes.get("stock", 0))), "shot": any_shot,
		"motion": not reduced, "flicker": not calm and (state == "stressed" or state == "failed"), "particles": 0,
	}

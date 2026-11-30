extends RefCounted
## Phase 9 A8 shot entries (contract: scripts/shoot_phase9.gd): the phaser and torpedo strip in every state, patches built from the real
## snapshot field names (ship.weapons.phasers, ship.weapons.torpedoes.<launcher>, components.<id>).


static func _t(usable: bool, loaded: int, primed: bool = false, armed: bool = false, reload: float = 0.0) -> Dictionary:
	return {"usable": usable, "loaded": loaded, "primed": primed, "armed": armed, "reload_s": reload}


static func _w(standby: String, arrays: int, charge: float, fwd: Dictionary, aft: Dictionary, saucer: Dictionary) -> Dictionary:
	return {"ship": {"weapons": {
		"phasers": {"standby": standby, "arrays_on": arrays, "mw": float(arrays) * 5.0, "charge": charge},
		"torpedoes": {"fwd": fwd, "aft": aft, "saucer": saucer, "stock": 240}}}}


static func entries() -> Array:
	var dead := {"state": "destroyed", "integrity": 0.0}
	var off := _t(false, 0)
	var idle := _w("cold", 0, 0.0, _t(true, 0), _t(true, 0), off)
	var normal := _w("partial", 6, 0.8, _t(true, 6, true), _t(true, 4), off)
	var stressed := _w("full", 12, 0.5, _t(true, 10, true, true), _t(true, 8, true, true), off)
	var lost_comps := {"phaser_array": dead, "torpedo_launcher_fwd": dead, "torpedo_launcher_aft": dead, "torpedo_launcher_saucer": dead}
	var lost := _w("cold", 0, 0.0, _t(false, 0), _t(false, 0), off)
	lost["components"] = lost_comps
	var failed := _w("full", 9, 0.6, _t(true, 6), _t(false, 0), off)
	failed["components"] = {"phaser_arr_03": dead, "phaser_arr_07": dead, "phaser_arr_11": dead, "torpedo_launcher_aft": dead}
	var shot_prev := _w("full", 12, 0.5, _t(true, 7, true, true), _t(true, 8), off)
	var shot := _w("full", 12, 0.5, _t(true, 6, false, false, 5.0), _t(true, 8), off)
	return [
		{"panel": "weapons", "name": "weapons_idle", "patch": idle},
		{"panel": "weapons", "name": "weapons_normal", "patch": normal},
		{"panel": "weapons", "name": "weapons_stressed", "patch": stressed},
		{"panel": "weapons", "name": "weapons_failed", "patch": failed},
		{"panel": "weapons", "name": "weapons_lost", "patch": lost},
		{"panel": "weapons", "name": "weapons_reduced_motion", "patch": stressed, "reduced_motion": true},
		{"panel": "weapons", "name": "weapons_degraded", "patch": stressed, "degraded": true},
		{"panel": "weapons", "name": "weapons_torpedo_shot", "patch": shot, "prev": shot_prev},
		{"panel": "weapons", "name": "weapons_reload", "patch": _w("partial", 6, 0.8, _t(true, 5, false, false, 2.5), _t(true, 4), off)},
	]

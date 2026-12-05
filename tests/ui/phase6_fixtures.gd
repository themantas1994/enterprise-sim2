extends RefCounted
## PLACEHOLDER ids and values for the Phase 6 UI tests (ADR 0003); not ship data. Panel map entries of the six new
## panels and the snapshot sections they read, in the shapes of ADR 0003 section 2.

const F := preload("res://tests/ui/ui_fixtures.gd")

const MAP6 := {
	"nacelles": {"title": "Nacelles", "components": ["nacelle_coil_port_01", "nacelle_coil_port_02", "nacelle_coil_port_03", "nacelle_coil_stbd_01", "nacelle_coil_stbd_02", "nacelle_coil_stbd_03", "nacelle_latches_port", "nacelle_latches_stbd", "warp_nacelle_port", "warp_nacelle_stbd", "antimatter_pod_01", "antimatter_generator", "bussard_collector_port", "bussard_collector_stbd", "bussard_tank", "warp_core"]},
	"deflector": {"title": "Deflector", "components": ["nav_deflector", "navdef_gen_1", "navdef_gen_2", "navdef_gen_3", "navdef_saucer_1", "navdef_saucer_2", "sensor_subspace", "sensor_gravimetric", "sensor_longrange", "tractor_fore", "tractor_aft", "tractor_dorsal", "rcs_quad_p1", "rcs_quad_p2", "rcs_quad_e1"]},
	"weapons": {"title": "Weapons", "components": ["phaser_array", "phaser_arr_01", "phaser_arr_02", "phaser_arr_03", "phaser_arr_04", "torpedo_launcher_fwd", "torpedo_launcher_aft", "torpedo_launcher_saucer", "eps_sub_weapons"]},
	"environment": {"title": "Environment", "components": ["life_support", "env_primary_a", "env_primary_b", "env_reserve", "gravity_saucer_1", "gravity_battle_1", "shelters", "contingency_modules", "fire_zone_saucer", "fire_zone_engineering", "fire_zone_nacelles"]},
	"computer": {"title": "Computer", "components": ["computer_core_p1", "computer_core_p2", "computer_core_e1", "computer_bridge_main", "computer_bridge_battle"]},
	"engineering_log": {"title": "Engineering log", "components": []},
}


static func map_all() -> Dictionary:
	var m: Dictionary = F.MAP.duplicate(true)
	m.merge(MAP6.duplicate(true), true)
	return m


static func components() -> Dictionary:
	var c := F.components()
	for pid: String in MAP6:
		for id: String in MAP6[pid]["components"]:
			if not c.has(id):
				c[id] = F.comp("junction" if id.contains("_0") or id.contains("_gen_") or id.contains("fire_zone") else "consumer", "ok", {"demand": 20.0, "allocation": 1.0, "priority": 10})
	c["sif_gen_p1"] = F.comp("producer", "ok")
	c["navdef_gen_2"]["state"] = "partial"
	c["navdef_gen_2"]["integrity"] = 60.0
	return c


static func ship_extra() -> Dictionary:
	return {
		"modes": {"mode": "cruise", "load_pct_cruise": 24.0, "reduced_advised": true, "restricted": ["holodecks", "replicators"], "env_limit": 0.8, "docked": false},
		"propulsion": {"warp": 6.0, "impulse": 0.0, "nav_deflector_mw": 300.0, "nacelle_power": 100.0, "warp_target": 6.0, "coupling_loss_pct": 4.5, "impulse_main_state": "hot_standby"},
		"shields": {"compensation": true, "compensation_ok": true},
		"warp": {"forcefield_on": true, "mode": "power", "stage": "online", "eject_ready": true, "auto_eject": false, "breach": false, "step": 3},
		"fuel": {"generator_on": false, "bussard_on": false, "bussard_rate_m3h": 0.5, "bussard_tank_m3": 12.5, "generator_rate_m3h": 0.04, "burn_m3h": 0.03, "pods_ejected": false,
			"antimatter_m3": 2999.99995, "antimatter_max_m3": 3000.0, "deuterium_main_m3": 62499.99943, "deuterium_main_max_m3": 62500.0, "deuterium_aux_m3": 3615.5, "deuterium_aux_max_m3": 3616.0,
			"bussard_tank_m3": 12.5, "bussard_tank_max_m3": 600.0, "generator_state": "producing", "bussard_state": "no_speed", "bussard_transfer_m3h": 0.0},
		"nacelles": {
			"port": {"attached": true, "coils_ok": 17, "inj_hz": 42.0, "inj_open_ns": 33.0, "plasma_flow": 0.7, "coil_heat": 0.9, "wear": 0.2, "injectors_closed": false},
			"stbd": {"attached": true, "coils_ok": 18, "inj_hz": 0.0, "inj_open_ns": 0.0, "plasma_flow": 0.0, "coil_heat": 0.1, "wear": 0.9, "injectors_closed": true},
			"shape": "altered", "retune": "retuning"},
		"deflector": {"gens_on": 2, "output_pct": 72.0, "mw": 310.0, "steer_deg": -3.5, "saucer_units_on": 3, "sensor_mode": "narrow", "blind": true,
			"sensors": {"subspace": {"usable": true, "quality": 0.8}, "gravimetric": {"usable": false, "quality": 0.0}, "longrange": {"usable": true, "quality": 0.5}}},
		"tractor": {"emitters": {"fore": {"on": true, "mw": 12.0}, "aft": {"on": false, "mw": 0.0}, "dorsal": {"on": false, "mw": 0.0}}, "held": true, "range_km": 5.0, "mass_t": 5000.0, "capacity_t": 4000.0, "draw_mw": 12.0},
		"rcs": {"quads_on": 4, "thrust_n": 1200.0, "fuel_m3": 8.5, "active": true},
		"separation": {"state": "docked", "latches": 18, "failed_pairs": 1, "umbilicals_safe": true, "battle_crewed": false, "warp_decay_s": 0.0,
			"sides": {"saucer": {"supply_mw": 100.0, "load_mw": 80.0, "ratio": 0.9}, "battle": {"supply_mw": 50.0, "load_mw": 80.0, "ratio": 0.4}}},
		"computer": {"cores": {"p1": {"state": "ok", "load_pct": 55.0, "serving": "primary"}, "p2": {"state": "failed", "load_pct": 0.0, "serving": "backup"}, "e1": {"state": "offline", "load_pct": 0.0, "serving": "battle"}},
			"failover_s": 2.0, "secondary_shed": true, "bridge_main_ok": true, "bridge_battle_ok": false,
			"diag": {"running": {"level": 3, "target": "sif_grid", "left_s": 12.0}, "last": {"level": 2, "target": "eps_trunk_a", "found": ["eps_trunk_b"], "at_tick": 5}, "queue_ids": ["eps_trunk_b"]}},
		"damage_control": {"teams": {"dc_team_1": {"state": "idle", "target": "", "left": 0, "done": 0}, "dc_team_2": {"state": "busy", "target": "x", "left": 5, "done": 0}},
			"queue": [{"id": "sif_gen_p1", "integrity": 50.0, "state": "ok", "repairable": true, "team": "", "eta": 100}, {"id": "sif_grid", "integrity": 70.0, "state": "ok", "repairable": true, "team": "", "eta": 50}]},
		"weapons": {
			"phasers": {"standby": "partial", "arrays_on": 8, "mw": 40.0, "charge": 0.6},
			"torpedoes": {"fwd": {"usable": true, "loaded": 6, "primed": true, "armed": false, "reload_s": 0.0}, "aft": {"usable": true, "loaded": 0, "primed": false, "armed": true, "reload_s": 4.2}, "saucer": {"usable": false, "loaded": 2, "primed": false, "armed": false, "reload_s": 0.0}, "stock": 200},
			"autodestruct": {"state": "counting", "kind": "primary", "left_s": 125.0}},
		"environment": {"class": "M", "kpa": 101.0, "temp_c": 26.0, "o2_pct": 21.0, "quality": 0.9, "support_pct": 60.0, "active_system": "a", "cycle_h_left": 100.0, "reserve_on": false, "reserve_h_left": 24.0,
			"gravity_g": {"saucer": 1.0, "battle": 0.5}, "gravity_sync": false, "gravity_h_left": 4.0, "evacuated": false, "shelter_h_left": 0.0,
			"fire": {"saucer": {"level": 0.0, "contained": false, "isolated": false, "vented": false}, "engineering": {"level": 0.7, "contained": true, "isolated": true, "vented": false}, "nacelles": {"level": 0.2, "contained": false, "isolated": false, "vented": true}}},
		"log": [{"tick": 1, "kind": "order", "id": "x", "text": "first order"}, {"tick": 2, "kind": "reject", "id": "y", "text": "second rejected"}, {"tick": 3, "kind": "event", "id": "z", "text": "third event"}],
		"scenario": {"id": "demo", "title": "demo", "status": "running", "reason": "", "tick": 0, "time_left": 100, "facts": {}, "objectives": [{"id": "o1", "text": "do one", "done": true}, {"id": "o2", "text": "do two", "done": false}]},
		"destroyed": false, "destroyed_reason": "",
	}

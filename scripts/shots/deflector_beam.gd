extends RefCounted
## Phase 9 A7 shot entries (contract: scripts/shoot_phase9.gd): the deflector beam strip in every state, patches built from the real
## snapshot field names (ship.deflector, ship.fuel, components.<id>).

const SENSORS_OK := {
	"sensor_subspace": {"usable": true, "quality": 1.0}, "sensor_gravimetric": {"usable": true, "quality": 1.0},
	"sensor_longrange": {"usable": true, "quality": 1.0}}
const SENSORS_BLIND := {
	"sensor_subspace": {"usable": false, "quality": 0.15}, "sensor_gravimetric": {"usable": false, "quality": 0.0},
	"sensor_longrange": {"usable": true, "quality": 1.0}}


static func _p(deflector: Dictionary, fuel: Dictionary = {}, comps: Dictionary = {}) -> Dictionary:
	return {"ship": {"deflector": deflector, "fuel": fuel, "propulsion": {"warp": 6.0}}, "components": comps}


static func _d(gens: int, out: float, over: Dictionary = {}) -> Dictionary:
	var d := {"gens_on": gens, "output_pct": out, "mw": out * 2.0, "steer_deg": 0.0, "sensor_mode": "wide", "blind": false, "sensors": SENSORS_OK}
	d.merge(over, true)
	return d


static func entries() -> Array:
	var dead := {"state": "destroyed", "integrity": 0.0}
	var normal := _p(_d(2, 38.0, {"steer_deg": 3.0}))
	var blind := _p(_d(3, 82.0, {"blind": true, "sensors": SENSORS_BLIND, "steer_deg": -5.0}))
	# failed = generators lost (two of three) on top of the blind sensors, so it differs from the blind-only state
	var failed := _p(_d(1, 82.0, {"blind": true, "sensors": SENSORS_BLIND, "steer_deg": -5.0}), {}, {"navdef_gen_2": dead, "navdef_gen_3": dead})
	return [
		{"panel": "deflector", "name": "deflector_idle", "patch": _p(_d(0, 0.0))},
		{"panel": "deflector", "name": "deflector_normal", "patch": normal},
		{"panel": "deflector", "name": "deflector_stressed", "patch": _p(_d(2, 52.0, {"steer_deg": 7.2}))},
		{"panel": "deflector", "name": "deflector_failed", "patch": failed},
		{"panel": "deflector", "name": "deflector_lost", "patch": _p(_d(0, 0.0), {}, {"nav_deflector": dead, "navdef_gen_1": dead, "navdef_gen_2": dead, "navdef_gen_3": dead})},
		{"panel": "deflector", "name": "deflector_reduced_motion", "patch": normal, "reduced_motion": true},
		{"panel": "deflector", "name": "deflector_blind_reduced_motion", "patch": blind, "reduced_motion": true},
		{"panel": "deflector", "name": "deflector_degraded", "patch": _p(_d(2, 52.0), {"bussard_on": true, "bussard_rate_m3h": 0.4}), "degraded": true},
		{"panel": "deflector", "name": "deflector_blind_sensors", "patch": blind, "prev": _p(_d(3, 50.0))},
		{"panel": "deflector", "name": "deflector_bussard_on", "patch": _p(_d(2, 38.0), {"bussard_on": true, "bussard_rate_m3h": 0.4, "bussard_tank_m3": 4.0})},
		{"panel": "deflector", "name": "deflector_lost_generator", "patch": _p(_d(1, 40.0), {}, {"navdef_gen_2": dead})},
	]

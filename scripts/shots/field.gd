extends RefCounted
## Phase 9 A5 shots (scripts/shoot_phase9.gd contract): the SIF and IDF field strip. Patches use ship.sif_idf field names.


static func _f(over: Dictionary) -> Dictionary:
	var s := {"ladder": 0, "sif_lost": 0, "idf_lost": 0, "sif_strength": 1.0, "idf_strength": 1.0, "accel_ratio": 1.0, "speed_limit": 1.0,
		"sif_standby_mw": 0.0, "idf_standby_mw": 0.0, "degraded_hulls": {"sif": [], "idf": []},
		"sif_backup_units_left": {"primary": 2, "secondary": 2}, "idf_backup_units_left": {"primary": 3, "secondary": 3}}
	s.merge(over, true)
	return {"ship": {"sif_idf": s}}


static func entries() -> Array:
	var out: Array = []
	var states := {
		"idle": _f({"sif_strength": 0.0, "idf_strength": 0.0}),
		"normal": _f({}),
		"stressed": _f({"sif_lost": 1, "idf_lost": 1, "sif_strength": 0.8, "idf_strength": 0.85, "degraded_hulls": {"sif": ["secondary"], "idf": []}}),
		"failed": _f({"ladder": 2, "sif_lost": 3, "idf_lost": 2, "sif_strength": 0.4, "idf_strength": 0.6, "accel_ratio": 0.03, "speed_limit": 0.3, "degraded_hulls": {"sif": ["primary", "secondary"], "idf": ["secondary"]}}),
		"lost": _f({"ladder": 3, "sif_lost": 5, "idf_lost": 6, "sif_strength": 0.0, "idf_strength": 0.05, "accel_ratio": 0.03, "speed_limit": 0.3, "sif_backup_units_left": {"primary": 0, "secondary": 0}}),
		"backup_in_use": _f({"sif_lost": 2, "sif_strength": 0.9, "sif_backup_units_left": {"primary": 1, "secondary": 2}, "sif_standby_mw": 4.0}),
		"no_backup_left": _f({"sif_lost": 2, "sif_strength": 0.7, "sif_backup_units_left": {"primary": 0, "secondary": 0}}),
	}
	for n: String in states:
		out.append({"panel": "sif_idf", "name": n, "patch": states[n]})
	out.append({"panel": "sif_idf", "name": "reduced_motion", "patch": states["failed"], "reduced_motion": true})
	out.append({"panel": "sif_idf", "name": "degraded", "patch": states["failed"], "degraded": true})
	out.append({"panel": "sif_idf", "name": "generator_lost", "patch": states["backup_in_use"], "prev": _f({})})
	return out

extends RefCounted
## Phase 9 A1 shots (scripts/shoot_phase9.gd contract): the shield strip on the Shields panel and the compact one on the MSD.
## Patches use the real snapshot fields (ship.shields, ship.computer.failover_s, ship.propulsion.coupling_loss_pct).

const UP := {"fore": 0.85, "aft": 0.85, "port": 0.85, "stbd": 0.85}


static func _sh(over: Dictionary, levels: Dictionary = UP) -> Dictionary:
	var s := {"levels": levels.duplicate(), "strength": 0.85, "capacity": 1.0, "frequency": 640, "modulation": 310}
	s.merge(over, true)
	return {"ship": {"shields": s}}


static func entries() -> Array:
	var out: Array = []
	var states := {
		"idle": _sh({"levels": {"fore": 0.0, "aft": 0.0, "port": 0.0, "stbd": 0.0}, "strength": 0.0}),
		"normal": _sh({}),
		"stressed": _sh({"capacity": 0.6, "backup_units_used": 1, "strength": 0.6}, {"fore": 0.6, "aft": 0.6, "port": 0.6, "stbd": 0.6}),
		"failed": _sh({"strength": 0.5}, {"fore": 0.04, "aft": 0.85, "port": 0.7, "stbd": 0.85}),
		"lost": _sh({"capacity": 0.0, "strength": 0.0, "levels": {"fore": 0.0, "aft": 0.0, "port": 0.0, "stbd": 0.0}}),
		"backup": _sh({"backup_units_used": 2, "capacity": 0.8}),
		"failover": {"ship": {"shields": _sh({})["ship"]["shields"], "computer": {"failover_s": 8.0}}},
		"coupling_loss": {"ship": {"shields": _sh({"compensation_ok": false})["ship"]["shields"], "propulsion": {"coupling_loss_pct": 32.0}}},
		"collapse": _sh({"strength": 0.3, "capacity": 0.3}, {"fore": 0.03, "aft": 0.5, "port": 0.2, "stbd": 0.5}),
		"borg": _sh({"borg": {"active": true, "match": 0.87, "freq": 640, "mod": 310}}),
	}
	for n: String in states:
		out.append({"panel": "shields", "name": n, "patch": states[n]})
	out.append({"panel": "shields", "name": "reduced_motion", "patch": states["stressed"], "reduced_motion": true})
	out.append({"panel": "shields", "name": "degraded", "patch": states["collapse"], "degraded": true})
	# ripple: fore was higher in the previous snapshot (the drop is the strength), also under reduced motion
	var prev := _sh({}, {"fore": 0.95, "aft": 0.85, "port": 0.85, "stbd": 0.85})
	var now := _sh({"strength": 0.7}, {"fore": 0.55, "aft": 0.85, "port": 0.85, "stbd": 0.85})
	out.append({"panel": "shields", "name": "ripple_fore", "patch": now, "prev": prev})
	out.append({"panel": "shields", "name": "ripple_reduced_motion", "patch": now, "prev": prev, "reduced_motion": true})
	# the compact view on the Master Systems Display
	out.append({"panel": "msd", "name": "shields_normal", "patch": states["normal"]})
	out.append({"panel": "msd", "name": "shields_ripple_fore", "patch": now, "prev": prev})
	out.append({"panel": "msd", "name": "shields_failover_backup", "patch": {"ship": {"shields": _sh({"backup_units_used": 1})["ship"]["shields"], "computer": {"failover_s": 5.0}}}})
	return out

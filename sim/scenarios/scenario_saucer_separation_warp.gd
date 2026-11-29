class_name ScenarioSaucerSeparationWarp
extends ScenarioBase
## Emergency separation at warp 6 (D-SEP-008, D-SEP-011, D-SEP-012, D-MODE-010, D-NAC-014). The ship is ordered to split:
## crew the Battle Bridge, start the sequence while at warp, and keep both ships supplied: the saucer needs about 2
## minutes to decay its warp field, and SIF, IDF and shields must be delivered on both sides (D-MODE-010). The Battle
## Section keeps its warp, so losing a nacelle is fatal here too (D2, D-NAC-014). Won when the saucer is back at sublight
## (decay finished) after a separation that was started at warp, with SIF, IDF and shield power delivered at the win
## ratio on both sides. Lost when the ship is destroyed (nacelle loss at warp, saucer breakup, auto-destruct) or the time
## runs out; a separation started after dropping out of warp does not win.

var _rt: Variant = null


func prepare(data: Dictionary) -> void:
	for p: Dictionary in data["producers"]:
		if p["id"] == "impulse_saucer_1" or p["id"] == "impulse_saucer_2":
			p["state"] = "standby"  # hot standby: the backup reactors are ready (D-MODE-003, D-MODE-008)


func setup(runtime: Variant) -> void:
	_rt = runtime
	id = "saucer_separation_warp"
	title = "Saucer separation at warp"
	brief = "The ship is ordered to separate at warp 6. Crew the Battle Bridge, separate, and keep SIF, IDF and shields delivered on both ships while the saucer sheds its warp field."
	runtime.send({"type": "core_set_mode", "value": "warp"})
	runtime.propulsion.warp = float(runtime.tune("saucer_separation_warp", "warp"))
	runtime.propulsion.warp_target = runtime.propulsion.warp


func time_left() -> int:
	return maxi(0, int(_rt.tune("saucer_separation_warp", "time_limit")) - tick) if _rt != null else -1


func facts() -> Dictionary:
	if _rt == null:
		return {}
	return {
		"nacelle_heat": _rt.nacelles.heat["port"], "shape": _rt.nacelles.shape,
		"warp_decay_s": float(_rt.separation.decay_left) * Sim.DT, "saucer_ratio": _rt.separation.saucer_ratio(), "started_at_warp": _rt.separation.started_at_warp,
		"battle_crewed": _rt.separation.battle_crewed,
	}


func objectives() -> Array:
	return [
		{"id": "crew", "text": "Crew the Battle Bridge", "done": _rt != null and _rt.separation.battle_crewed},
		{"id": "separate", "text": "Separate the saucer", "done": _rt != null and _rt.separation.state == "separated"},
		{"id": "decay", "text": "Saucer back at sublight", "done": status == WON},
	]


func update(runtime: Variant) -> void:
	if runtime.destroyed:
		lose("ship destroyed: " + runtime.destroyed_reason)
		return
	var sep: SeparationSystem = runtime.separation
	if sep.state == "separated" and sep.started_at_warp and sep.decay_left <= 0 \
			and sep.fields_delivered(float(runtime.tune("saucer_separation_warp", "win_ratio"))):
		win("saucer separated at warp and back at sublight with SIF, IDF and shield power delivered on both ships")
		return
	if tick >= int(runtime.tune("saucer_separation_warp", "time_limit")):
		lose("time ran out")

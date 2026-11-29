class_name ScenarioSifIdfCascade
extends ScenarioBase
## SIF and IDF generator cascade (D-SIF-016..018, D-IDF-013, D-DIAG-008, D-DMG-001). Latent faults on all five SIF
## generators and one IDF generator break them one after the other (hook ComputerSystem.add_latent_fault). The player
## sends damage control teams to the failed generators, or runs diagnostics that find faults before they break
## (faster levels find fewer). Won when the time ends with the SIF failure ladder below 3 and the ship intact; lost when
## all five SIF generators are down (ladder 3) or the ship is destroyed.

var _rt: Variant = null
const SIF := ["sif_gen_p1", "sif_gen_p2", "sif_gen_p3", "sif_gen_s1", "sif_gen_s2"]


func setup(runtime: Variant) -> void:
	_rt = runtime
	id = "sif_idf_cascade"
	title = "SIF and IDF generator cascade"
	brief = "Structural integrity generators are failing one after another. Repair them with damage control teams or find the latent faults with diagnostics before the last generator goes."
	var first := int(runtime.tune("sif_idf_cascade", "first_tick"))
	var every := int(runtime.tune("sif_idf_cascade", "interval_ticks"))
	for i in SIF.size():
		runtime.computer.add_latent_fault(SIF[i], 100.0, first + i * every)
	runtime.computer.add_latent_fault("idf_gen_p1", 100.0, first + 2 * every + int(every / 2.0))


func time_left() -> int:
	return maxi(0, int(_rt.tune("sif_idf_cascade", "time_limit")) - tick) if _rt != null else -1


func facts() -> Dictionary:
	if _rt == null:
		return {}
	return {
		"sif_lost": _rt.sif_idf.sif_lost, "idf_lost": _rt.sif_idf.idf_lost, "ladder": _rt.sif_idf.ladder,
		"backup_units_left": _rt.sif_idf.sif_backup_left.duplicate(), "accel_ratio": _rt.sif_idf.accel_ratio(),
	}


func objectives() -> Array:
	return [{"id": "hold_sif", "text": "Keep the SIF failure ladder below 3 until the end", "done": status == WON}]


func update(runtime: Variant) -> void:
	if runtime.destroyed:
		lose("ship destroyed: " + runtime.destroyed_reason)
	elif runtime.sif_idf.ladder >= 3:
		lose("all structural integrity generators are down")
	elif tick >= int(runtime.tune("sif_idf_cascade", "time_limit")):
		win("the cascade was held: the structural integrity field survived")

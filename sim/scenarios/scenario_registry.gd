class_name ScenarioRegistry
extends RefCounted
## Scenario ids and factory (ADR 0002).


static func ids() -> Array:
	return [
		"core_breach", "borg_drain", "coolant_leak", "pod_containment_loss", "sif_idf_cascade", "saucer_separation_warp",
		"cold_start_aux", "bussard_refuel", "reduced_power_survival",
	]


## A fresh scenario object, or null for an unknown id.
static func create(id: String) -> ScenarioBase:
	match id:
		"core_breach":
			return ScenarioCoreBreach.new()
		"borg_drain":
			return ScenarioBorgDrain.new()
		"coolant_leak":
			return ScenarioCoolantLeak.new()
		"pod_containment_loss":
			return ScenarioPodContainmentLoss.new()
		"sif_idf_cascade":
			return ScenarioSifIdfCascade.new()
		"saucer_separation_warp":
			return ScenarioSaucerSeparationWarp.new()
		"cold_start_aux":
			return ScenarioColdStartAux.new()
		"bussard_refuel":
			return ScenarioBussardRefuel.new()
		"reduced_power_survival":
			return ScenarioReducedPowerSurvival.new()
	return null

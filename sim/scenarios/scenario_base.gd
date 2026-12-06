class_name ScenarioBase
extends RefCounted
## Base class of the scenarios (ADR 0002). The runtime calls setup(runtime) once, then update(runtime) once per
## tick (after the sim step and the ship systems) until `status` leaves RUNNING; after that the status is final.
## `tick` counts the ticks since start. Every threshold and timer a scenario uses is a ship-file tuning value
## under systems.<scenario id> (all marked estimate there).

const RUNNING := "running"
const WON := "won"
const LOST := "lost"

var id: String = ""
var title: String = ""
var brief: String = ""
var status: String = RUNNING
var reason: String = ""
var tick: int = 0
var _rt: Variant = null  # set by the scenario's setup(); not persisted (ShipSystem.vars_save skips it by name)


## Adjusts the flattened ship data of this run before the state is built (start states of reactors and so on). Called on
## a copy; the ship file itself is never changed.
func prepare(_data: Dictionary) -> void:
	pass


func setup(_runtime: Variant) -> void:
	pass


## Scenario specific snapshot fields (ship.scenario.facts, ADR 0003 section 5).
func facts() -> Dictionary:
	return {}


## Objectives for the panels: [{id, text, done}] (ship.scenario.objectives).
func objectives() -> Array:
	return []


func update(_runtime: Variant) -> void:
	pass


## Ticks left until the scenario ends by itself, or -1 when it has no timer.
func time_left() -> int:
	return maxi(0, int(_rt.tune(id, "time_limit")) - tick) if _rt != null else -1


func win(why: String) -> void:
	if status == RUNNING:
		status = WON
		reason = why


func lose(why: String) -> void:
	if status == RUNNING:
		status = LOST
		reason = why

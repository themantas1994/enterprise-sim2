extends Node
## Test stand-in for SimHost: the snapshot signal and the fields a view reads.
signal snapshot_ready(snap: Dictionary, prev: Dictionary)
var snapshot: Dictionary = {}
var prev: Dictionary = {}


func publish(snap: Dictionary) -> void:
	prev = snapshot
	snapshot = snap
	snapshot_ready.emit(snap, prev)


func power_unit() -> String:
	return "MW"

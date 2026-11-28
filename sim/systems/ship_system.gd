class_name ShipSystem
extends RefCounted
## Base class of the NCC-1701-D ship systems (ADR 0002). A system reads the previous tick's snapshot, queues
## commands for the generic sim through the runtime, and offers a detail section for the ship snapshot.
## `rt` is the owning ShipRuntime (untyped on purpose: the runtime also references every system class).

var rt: Variant = null


func setup(runtime: Variant) -> void:
	rt = runtime


## Called once per tick before the sim step, with the snapshot of the previous tick.
func update(_snap: Dictionary) -> void:
	pass


## Called once per tick right after the sim step, with the fresh snapshot (events of this tick included).
func post(_snap: Dictionary) -> void:
	pass


## Ship command hook. Returns null when the command is not this system's, else {accepted, reason?}.
func handle(_cmd: Dictionary, _snap: Dictionary) -> Variant:
	return null


## Section for snapshot().ship[<name>].
func section() -> Dictionary:
	return {}


## Several sections for snapshot().ship, {key: Dictionary} (systems that own more than one key, or whose key is not
## the runtime's section list). Merged after the single section.
func sections() -> Dictionary:
	return {}


## Extra per-id fields for snapshot().ship.detail[<id>].
func id_detail() -> Dictionary:
	return {}


## True for a finite int or float (rejects NaN, inf and non-numbers).
static func finite(v: Variant) -> bool:
	return (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and not is_nan(float(v)) and not is_inf(float(v))


static func ok() -> Dictionary:
	return {"accepted": true}


static func no(reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason}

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


# ---- payload checks shared by the Phase 6 commands (never coerce: wrong or missing fields are rejected) -------------

## "" when `cmd[key]` is a bool (a missing key counts as valid only when `required` is false), else the reason.
static func chk_bool(cmd: Dictionary, key: String = "value", required: bool = true) -> String:
	if not cmd.has(key):
		return "" if not required else "%s is required (true or false)" % key
	return "" if typeof(cmd[key]) == TYPE_BOOL else "%s must be true or false" % key


## "" when `cmd[key]` is a String (one of `options` when given), else the reason.
static func chk_str(cmd: Dictionary, key: String, options: Array = []) -> String:
	if typeof(cmd.get(key, null)) != TYPE_STRING:
		return "%s must be text" % key
	if not options.is_empty() and not options.has(cmd[key]):
		return "%s must be one of %s" % [key, ", ".join(options.map(func(o: Variant) -> String: return str(o)))]
	return ""


## "" when `cmd[key]` is a finite number within lo..hi, else the reason.
static func chk_num(cmd: Dictionary, key: String, lo: float, hi: float) -> String:
	if not finite(cmd.get(key, null)):
		return "%s must be a finite number" % key
	var v := float(cmd[key])
	return "" if v >= lo and v <= hi else "%s must be within %s..%s" % [key, str(lo), str(hi)]


## Same for a whole number.
static func chk_int(cmd: Dictionary, key: String, lo: int, hi: int) -> String:
	var e := chk_num(cmd, key, float(lo), float(hi))
	if e != "":
		return e
	return "" if absf(float(cmd[key]) - roundf(float(cmd[key]))) < 1e-9 else "%s must be a whole number" % key

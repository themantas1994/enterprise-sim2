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


## Persistence (ADR 0004): every script variable except `rt`, `_rt` and the `_c_*` caches. `load_state` returns false,
## changing nothing, when a key is missing or a value has another type than the variable's default.
func save_state() -> Dictionary:
	return ShipSystem.vars_save(self)


func load_state(d: Dictionary) -> bool:
	return ShipSystem.vars_load(self, d)


## Called after load_state with the fresh snapshot, so a system can rebuild its `_c_*` caches.
func after_load(_snap: Dictionary) -> void:
	pass


static func _persisted(obj: Object) -> Array:
	var out: Array = []
	for p: Dictionary in obj.get_property_list():
		if (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		var n: String = p["name"]
		if n == "rt" or n == "_rt" or n.begins_with("_c_") or n == "script":
			continue
		out.append(n)
	return out


static func vars_save(obj: Object) -> Dictionary:
	var out := {}
	for n: String in _persisted(obj):
		out[n] = obj.get(n)
	return out


static func vars_load(obj: Object, d: Dictionary) -> bool:
	var names := _persisted(obj)
	if d.size() != names.size():
		return false
	for n: String in names:
		if not d.has(n) or not shape_ok(obj.get(n), d[n]):
			return false
	if obj is ShipSystem and not (obj as ShipSystem).validate_state(d):
		return false
	for n: String in names:
		obj.set(n, d[n])
	return true


## Extra check of a system's loaded variables whose structure is dynamic (not fixed by the fresh state). Called by
## vars_load before anything is applied.
func validate_state(_d: Dictionary) -> bool:
	return true


## True when `v` has the shape of the fresh value `tpl`: same type, finite numbers, dictionaries with fixed keys keep their
## keys (recursively), no objects anywhere. Dynamic containers (empty in the fresh state) are only checked for finite
## numbers and plain types; their owner validates them in validate_state.
static func shape_ok(tpl: Variant, v: Variant) -> bool:
	if typeof(v) != typeof(tpl) and not (typeof(tpl) == TYPE_NIL):
		return false
	match typeof(v):
		TYPE_FLOAT:
			return is_finite(v)
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_DICTIONARY:
			if not (tpl as Dictionary).is_empty():
				if v.size() != tpl.size():
					return false
				for k: Variant in tpl:
					if not v.has(k) or not shape_ok(tpl[k], v[k]):
						return false
				return true
			for k: Variant in v:
				if not plain_ok(k) or not plain_ok(v[k]):
					return false
			return true
		TYPE_ARRAY:
			for e: Variant in v:
				if not plain_ok(e):
					return false
			return true
	return true


## Plain data only (bool, int, finite float, String, Vector types, nested arrays and dictionaries of the same).
static func plain_ok(v: Variant) -> bool:
	match typeof(v):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_FLOAT:
			return is_finite(v)
		TYPE_DICTIONARY:
			for k: Variant in v:
				if not plain_ok(k) or not plain_ok(v[k]):
					return false
		TYPE_ARRAY:
			for e: Variant in v:
				if not plain_ok(e):
					return false
	return true


## True when `v` is a Dictionary with exactly the given keys and the given types (a TYPE_ constant per key, TYPE_NIL = any
## plain value); numbers must be finite.
static func dict_of(v: Variant, types: Dictionary) -> bool:
	if typeof(v) != TYPE_DICTIONARY or v.size() != types.size():
		return false
	for k: Variant in types:
		if not v.has(k) or not plain_ok(v[k]):
			return false
		if types[k] != TYPE_NIL and typeof(v[k]) != types[k]:
			return false
	return true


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

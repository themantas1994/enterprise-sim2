class_name ScenarioReducedPowerSurvival
extends ScenarioBase
## Reduced Power Mode survival (D-MODE-011..014, D-MODE-025..027, D-OPS-001). The warp core is cold and the main impulse
## engine alone carries the ship, which draws far more than it supplies. The player switches to Reduced Power (one SIF,
## IDF and shield generator, environment at most 50 percent, weapons shut down). Won when the supply covers the load for
## the whole hold time and the environment holds at its limit; lost when the supply ratio stays below the limit for
## fail_ticks, or the time runs out.

var _rt: Variant = null
var _low: int = 0
var _good: int = 0


func prepare(data: Dictionary) -> void:
	for p: Dictionary in data["producers"]:
		match p["id"]:
			"warp_core":
				p["state"] = "cold"


func setup(runtime: Variant) -> void:
	_rt = runtime
	id = "reduced_power_survival"
	title = "Reduced Power survival"
	brief = "The warp core is down and the impulse engine cannot carry the full ship. Go to Reduced Power and keep the ship alive."


func supply_ratio(runtime: Variant) -> float:
	var want := 0.0
	var got := 0.0
	for c: Dictionary in runtime.components().values():
		if c["kind"] == "consumer":
			want += float(c["demand"]) * float(c["allocation"])
			got += float(c["power"])
	return 1.0 if want <= 1e-9 else clampf(got / want, 0.0, 1.0)


func time_left() -> int:
	return maxi(0, int(_rt.tune("reduced_power_survival", "time_limit")) - tick) if _rt != null else -1


func facts() -> Dictionary:
	if _rt == null:
		return {}
	return {
		"load_pct_cruise": _rt.modes.load_pct, "supply_ratio": supply_ratio(_rt),
		"env_pct": 100.0 * _rt.environment.support, "core_on": _rt.warp.is_online(),
	}


func objectives() -> Array:
	return [
		{"id": "reduced", "text": "Switch to Reduced Power", "done": _rt != null and _rt.modes.mode == "reduced_power"},
		{"id": "hold", "text": "Hold the supply and the environment", "done": status == WON},
	]


func update(runtime: Variant) -> void:
	if runtime.destroyed:
		lose("ship destroyed: " + runtime.destroyed_reason)
		return
	var r := supply_ratio(runtime)
	_low = _low + 1 if r < float(runtime.tune("reduced_power_survival", "fail_ratio")) else 0
	if _low >= int(runtime.tune("reduced_power_survival", "fail_ticks")):
		lose("power supply collapsed")
		return
	var good: bool = runtime.modes.mode == "reduced_power" and r >= float(runtime.tune("reduced_power_survival", "win_ratio")) \
		and runtime.environment.support >= float(runtime.tune("reduced_power_survival", "env_min"))
	_good = _good + 1 if good else 0
	if _good >= int(runtime.tune("reduced_power_survival", "hold_ticks")):
		win("Reduced Power holds: supply covers the load and the environment is stable")
		return
	if tick >= int(runtime.tune("reduced_power_survival", "time_limit")):
		lose("time ran out")

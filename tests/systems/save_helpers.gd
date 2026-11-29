extends RefCounted
## Shared by the save/load suites: run a command log uninterrupted, and again with a save and a load in the middle.

const H := preload("res://tests/systems/ship_helpers.gd")

## Commands sent before the step of the given tick (the log continues after the load).
const LOG := {
	5: [{"type": "set_alert", "value": "red"}],
	20: [{"type": "assign_team", "team": "dc_team_1", "target": "coolant_core"}, {"type": "set_warp", "value": 3.0}],
	60: [{"type": "set_impulse", "value": 0.4}, {"type": "phaser_standby_set", "value": "full"}],
	140: [{"type": "set_alert", "value": "yellow"}, {"type": "coolant_refill", "target": "coolant_core", "value": true}],
	200: [{"type": "assign_team", "team": "dc_team_2", "target": "sif_gen_p1"}, {"type": "nonsense"}],
	260: [{"type": "set_alert", "value": "green"}, {"type": "torpedo_load", "launcher": "fwd", "count": 2}],
}


static func start(kind: String, seed_value: int, raw: Dictionary) -> ShipRuntime:
	var rt := ShipRuntime.create_from_data(raw, seed_value)
	if kind == "free_play":
		rt.start_free_play(seed_value)
	elif kind != "":
		rt.start_scenario(kind)
	return rt


static func advance(rt: ShipRuntime, from_tick: int, to_tick: int, log: Dictionary, out: Array) -> void:
	for t in range(from_tick, to_tick):
		for c: Dictionary in log.get(t, []):
			out.append(rt.send(c))
		rt.step()
		out.append(rt.snapshot())


## Returns "" when the run with a save at `save_at` equals the uninterrupted run, else a description of the first
## difference. `via_json` sends the save through JSON text first.
static func compare(kind: String, seed_value: int, save_at: int, total: int, via_json: bool, tweak: Callable = Callable(), log: Dictionary = LOG) -> String:
	var raw := ShipData.read_file(H.SHIP)
	if tweak.is_valid():
		tweak.call(raw)
	var a := start(kind, seed_value, raw)
	var out_a: Array = []
	advance(a, 0, total, log, out_a)
	var b := start(kind, seed_value, raw)
	var out_b: Array = []
	advance(b, 0, save_at, log, out_b)
	var d := b.save()
	b.dispose()
	if via_json:
		var parsed: Variant = JSON.parse_string(JSON.stringify(d))
		if typeof(parsed) != TYPE_DICTIONARY:
			return "save is not JSON-safe"
		d = parsed
	var c := ShipRuntime.from_save(d, raw)
	if c == null:
		a.dispose()
		return "from_save returned null"
	advance(c, save_at, total, log, out_b)
	var msg := ""
	if out_a.size() != out_b.size():
		msg = "different number of results"
	else:
		for i in out_a.size():
			if out_a[i] != out_b[i]:
				msg = "first difference at result %d: %s" % [i, _diff(out_a[i], out_b[i], "")]
				break
	a.dispose()
	c.dispose()
	return msg


static func _diff(x: Variant, y: Variant, path: String) -> String:
	if typeof(x) == TYPE_DICTIONARY and typeof(y) == TYPE_DICTIONARY:
		for k: Variant in x:
			if not y.has(k):
				return path + "/" + str(k) + " missing"
			if x[k] != y[k]:
				return _diff(x[k], y[k], path + "/" + str(k))
		return path + " extra keys"
	if typeof(x) == TYPE_ARRAY and typeof(y) == TYPE_ARRAY and x.size() == y.size():
		for i in x.size():
			if x[i] != y[i]:
				return _diff(x[i], y[i], path + "[%d]" % i)
	return "%s: %s vs %s" % [path, str(x).left(80), str(y).left(80)]

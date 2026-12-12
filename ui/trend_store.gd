class_name TrendStore
extends RefCounted
## Phase 10: rolling history of every component for the trend graphs, plus the markers (player commands, fault events) drawn
## on them. Presentation state: it lives in SimHost, reads snapshots and is never saved or fed back into the sim.
## One sample every SAMPLE_TICKS ticks, at most MAX_SAMPLES per series (2.5 minutes of ship time), at most MAX_MARKS markers.

const SAMPLE_TICKS := 5
const MAX_SAMPLES := 300
const MAX_MARKS := 60
const EVENT_MARKS := {
	"free_play_warning": "warning", "free_play_fault": "fault", "free_play_escalation": "warning", "free_play_resolved": "resolved",
}

var ticks: Array[int] = []              # sample ticks, shared by every series
var _series := {}                       # id -> {power: Array, demand: Array (consumers only, else empty), temp: Array}
var marks: Array[Dictionary] = []       # {tick, kind (command|fault|warning|resolved), text}
var _last := -1


func clear() -> void:
	ticks.clear()
	_series.clear()
	marks.clear()
	_last = -1


## Records one snapshot: a sample when SAMPLE_TICKS have passed, the fault events of the tick always. A tick that goes back
## (a load, a restart) starts a new history.
func record(snap: Dictionary) -> void:
	var tick := int(snap.get("tick", 0))
	if tick < _last:
		clear()
	var ship: Dictionary = snap.get("ship", {})
	for ev: Variant in ship.get("events", []):
		if typeof(ev) == TYPE_DICTIONARY and EVENT_MARKS.has(str(ev.get("type", ""))):
			mark(tick, EVENT_MARKS[str(ev["type"])], str(ev.get("text", ev.get("family", ""))))
	if _last >= 0 and tick - _last < SAMPLE_TICKS:
		return
	_last = tick
	ticks.append(tick)
	var comps: Dictionary = snap.get("components", {})
	for id: String in comps:
		var c: Dictionary = comps[id]
		if not _series.has(id):
			_series[id] = {"power": [], "demand": [], "temp": []}
		var s: Dictionary = _series[id]
		_push(s["power"], float(c.get("power", 0.0)))
		_push(s["temp"], float(c.get("temp", 0.0)))
		if c.has("demand"):
			_push(s["demand"], float(c["demand"]))
	if ticks.size() > MAX_SAMPLES:
		ticks.pop_front()


func _push(a: Array, v: float) -> void:
	a.append(v)
	if a.size() > MAX_SAMPLES:
		a.pop_front()


func mark(tick: int, kind: String, text: String) -> void:
	marks.append({"tick": tick, "kind": kind, "text": text})
	if marks.size() > MAX_MARKS:
		marks.pop_front()


## {ticks, power, demand, temp} of one component (arrays of the same length as ticks, demand empty for a non-consumer).
func series(id: String) -> Dictionary:
	var s: Dictionary = _series.get(id, {})
	return {"ticks": ticks, "power": s.get("power", []), "demand": s.get("demand", []), "temp": s.get("temp", [])}

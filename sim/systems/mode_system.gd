class_name ModeSystem
extends ShipSystem
## Alert conditions and operating modes (D-MODE-001..013, plan section 3).
## Commands: set_alert {value green|yellow|red}, set_mode {value cruise|yellow_alert|red_alert|reduced_power|
## external_support|separated_flight}, dock_set {value bool} (hard dock with umbilical support, D-MODE-023; speed and warp
## must be zero). external_support needs the dock; separated_flight is entered by the separation sequence only (D-MODE-024).
## A mode change reapplies the priority profile of the ship file, the phaser allocation and the power plan:
##   yellow: core held at least at 20% of its maximum (D-MODE-001), one backup impulse reactor at hot standby
##     (D-MODE-003); red: core at least 75% (D-MODE-005), all backup impulse reactors at hot standby (D-MODE-008);
##   reduced power: warp core shut down when not at warp (D-MODE-011), main impulse at the minimum that covers
##     onboard use (D-MODE-012), auxiliary fusion kept off-line (D-MODE-013).
## Reduced power keeps the core when it is the last power source (D-MODE-011 exception). Yellow and red raise the core
## setpoint of a running core; a core that is cold when the alert starts is started by the alert itself through the three
## start-up steps (D-WARP-032, D-WARP-033, event core_start_auto) and brought online at 20 or 75 percent. Phase 7 alert
## diagnostics (D-MODE-002, D-MODE-006, D-MODE-007, D-MODE-027): Yellow queues Level 4 on `yellow_targets`, Red Level 3 on
## `red_targets` and Level 4 again every `repeat_ticks` (5 minutes), Reduced Power Level 5 on `reduced_targets`; the queue
## runs one diagnostic at a time through ComputerSystem (log kind diag_auto). Shield, SIF and IDF generator counts follow the mode in their own systems.
## Core ejection is automatic when the safety forcefield fails and the ejection system is powered (D1; D-SAFE-003,
## D-SAFE-004, D-SAFE-009, see WarpCoreSystem); the manual command stays. Separated Flight holds the core at 90% or
## more (D-MODE-009). Reduced Power caps the environment at 50% (D-MODE-025) and lists the restricted systems
## (D-MODE-026, D-MODE-027); `reduced_advised` is true below 26% of the Cruise load (D-MODE-014).

const ALERT_OF := {
	"cruise": "green", "yellow_alert": "yellow", "red_alert": "red", "reduced_power": "green",
	"external_support": "green", "separated_flight": "red",
}
const RESTRICTED := ["phasers", "torpedo_launchers", "transporters", "holodecks", "replicators", "turbolifts", "shuttlebays"]
const PRODUCERS := ["warp_core", "impulse_main", "impulse_saucer_1", "impulse_saucer_2", "aux_fusion_1", "aux_fusion_2"]
const MODE_OF := {"green": "cruise", "yellow": "yellow_alert", "red": "red_alert"}

var alert: String = "green"
var mode: String = "cruise"
var _applied: String = ""
## True while the core setpoint follows the Cruise preset (see _cruise_core). A player set_output on the warp core
## clears it until the next return to the Cruise preset (ShipRuntime.send).
var core_follow: bool = true
var docked: bool = false
var env_limit: float = 1.0
var _online_sent: bool = false
var load_pct: float = 0.0
var diag_pending: Array = []  # {level, target} queued by the alert, run one at a time
var diag_repeat_at: int = -1  # tick of the next Red Alert Level 4 series
var core_auto: bool = false  # the alert is starting a cold core
var core_tries: int = 0  # rejected automatic start commands so far
var core_seen: bool = false  # the start-up has left stage cold since the alert began it


func setup(runtime: Variant) -> void:
	super.setup(runtime)
	mode = str(rt.data.get("mode", "cruise"))
	alert = str(rt.data.get("alert", "green"))
	if not ShipRuntime.MODES.has(mode):
		mode = "cruise"
	_apply(true)
	_applied = mode


## True while the mode is bound to the ship state: separated flight while the ship is separated, external support while
## it is docked. Alert changes (player or SIF ladder) then change the alert only.
func locked() -> bool:
	return (mode == "separated_flight" and rt.separation.state != "docked") or (mode == "external_support" and docked)


func rank(a: String) -> int:
	return ShipRuntime.ALERTS.find(a)


func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	if type == "dock_set":
		var e := chk_bool(cmd)
		if e != "":
			return no(e)
		var want: bool = cmd["value"]
		if want and (rt.propulsion.warp > 0.0 or rt.propulsion.warp_target > 0.0 or rt.propulsion.impulse > 0.0 or rt.propulsion.impulse_target > 0.0):
			return no("a hard dock needs speed and warp at zero (D-MODE-023)")
		if want and rt.separation.state != "docked":
			return no("the ship must be joined to dock")
		docked = want
		if not want and mode == "external_support":
			mode = "cruise"
			alert = "green"
		rt.event("dock", {"value": want})
		return ok()
	if type != "set_alert" and type != "set_mode":
		return null
	var v: Variant = cmd.get("value", null)
	if type == "set_alert":
		if typeof(v) != TYPE_STRING or not ShipRuntime.ALERTS.has(v):
			return no("alert must be green, yellow or red")
		alert = v
		if locked():
			pass  # separated flight and external support are left only by rejoining or undocking
		elif not (v == "green" and mode == "reduced_power"):
			mode = MODE_OF[v]
	else:
		if typeof(v) != TYPE_STRING or not ShipRuntime.MODES.has(v):
			return no("mode must be cruise, yellow_alert, red_alert, reduced_power, external_support or separated_flight")
		if v == "external_support" and not docked:
			return no("External Support needs the hard dock (dock_set)")
		if v == "separated_flight" and rt.separation.state != "separated":
			return no("Separated Flight needs a separated ship")
		if mode == "separated_flight" and v != "separated_flight" and rt.separation.state == "separated":
			return no("the ship is separated; rejoin first")
		mode = v
		alert = ALERT_OF[v]
	return ok()


## Raises the alert to at least `level` (used by the SIF failure ladder). Returns true when it changed.
func require_alert(level: String, why: String) -> bool:
	if rank(alert) >= rank(level):
		return false
	alert = level
	if not locked():
		mode = MODE_OF[level]
	rt.event("alert_forced", {"value": level, "reason": why})
	return true


## Mode name the power systems use: separated flight runs the emergency (red) profile, external support the cruise one.
func eff_mode() -> String:
	if mode == "separated_flight":
		return "red_alert"
	if mode == "external_support":
		return "cruise"
	return mode


func update(_snap: Dictionary) -> void:
	_load()
	_pump_diag()
	_auto_core()
	# D-MODE-001, D-MODE-005, D-WARP-033: an alert brings a core whose start-up is complete (standby) online (a cold core
	# is started by _auto_core above)
	var core_state: String = rt.comp("warp_core").get("state", "")
	if core_state != "standby":
		_online_sent = false
	elif not _online_sent and (mode == "yellow_alert" or mode == "red_alert" or mode == "separated_flight"):
		_online_sent = true
		rt.cmd({"type": "reactor_online", "target": "warp_core"})
	if mode == "cruise" and core_follow:
		_cruise_core()
	if mode == _applied:
		return
	_apply(false)
	_applied = mode
	_on_mode_change()
	rt.cmd({"type": "set_alert", "value": alert})
	rt.cmd({"type": "set_mode", "value": mode})


func _apply(first: bool) -> void:
	var prof: Dictionary = rt.tune("modes", "priorities")
	var pr: Dictionary = prof.get(mode, {})
	for id: String in pr:
		rt.set_priority(id, int(pr[id]))
	var alloc: Dictionary = rt.tune("modes", "phaser_allocation")
	rt.cmd({"type": "set_allocation", "target": "phaser_array", "value": float(alloc.get(mode, 0.0))})
	if first:
		return
	var max_core := float(rt.def("warp_core")["max_output"])
	var sp: float = rt.setpoints["warp_core"]
	match mode:
		"cruise":
			core_follow = true
			_cruise_core()
			rt.setpoints["impulse_main"] = float(rt.tune("modes", "impulse_cruise_mw"))
		"yellow_alert":
			rt.setpoints["warp_core"] = maxf(sp, float(rt.tune("modes", "core_frac_yellow")) * max_core)
			_hot_standby(["impulse_saucer_1"])
		"red_alert":
			rt.setpoints["warp_core"] = maxf(sp, float(rt.tune("modes", "core_frac_red")) * max_core)
			_hot_standby(["impulse_saucer_1", "impulse_saucer_2"])
		"separated_flight":
			rt.setpoints["warp_core"] = maxf(sp, float(rt.tune("modes", "core_frac_separated")) * max_core)
		"external_support":
			rt.setpoints["aux_fusion_1"] = float(rt.tune("modes", "external_aux_mw"))
		"reduced_power":
			rt.setpoints["impulse_main"] = float(rt.tune("modes", "reduced_impulse_mw"))
			rt.setpoints["aux_fusion_1"] = 0.0
			rt.setpoints["aux_fusion_2"] = 0.0
			var st: String = rt.comp("warp_core").get("state", "")
			if rt.propulsion.warp > 0.0:
				pass  # at warp: D-MODE-011 exception, the core stays up
			elif _core_is_sole_source():
				rt.event("core_kept", {"reason": "warp core is the only power source (D-MODE-011 exception)"})
			elif ReactorFsm.SHUTDOWN_ALLOWED.has(st):
				rt.cmd({"type": "reactor_shutdown", "target": "warp_core"})
				rt.event("core_cold_shutdown", {"reason": "reduced power, not at warp (D-MODE-011)"})


## The Cruise preset of the core (15.4: in Cruise the warp core supplies propulsion and power; Warp 6 is the normal
## cruising speed, D-DESIGN-001). Below warp the core keeps its small share and the main impulse engines carry the rest;
## while at warp or with a warp factor set the preset is sized for Warp 6 (core_frac_warp), so default settings hold
## Warp 6 and a mode change at warp never drops it. Applied every tick while the preset is followed.
func _cruise_core() -> void:
	var max_core := float(rt.def("warp_core")["max_output"])
	var at_warp: bool = rt.propulsion.warp > 0.0 or rt.propulsion.warp_target > 0.0
	var key := "core_frac_warp" if at_warp else "core_frac_cruise"
	rt.setpoints["warp_core"] = float(rt.tune("modes", key)) * max_core


## True when no other producer can carry ship power: the core is the last power source.
func _core_is_sole_source() -> bool:
	for id: String in ["impulse_main", "impulse_saucer_1", "impulse_saucer_2", "aux_fusion_1", "aux_fusion_2"]:
		var c: Dictionary = rt.comp(id)
		if c.get("integrity", 0.0) > 0.0 and c.get("state", "") == "online" and rt.setpoints[id] * rt.scale_of(id) > 0.0:
			return false
	return true


func _hot_standby(ids: Array) -> void:
	for id: String in ids:
		if rt.comp(id).get("state", "") == "cold":
			rt.cmd({"type": "reactor_start", "target": id})


func effective_env_limit() -> float:
	return minf(env_limit, 0.5) if mode == "reduced_power" else env_limit


func _load() -> void:
	var total := 0.0
	for id: String in PRODUCERS:
		total += float(rt.comp(id).get("power", 0.0))
	load_pct = 100.0 * total / maxf(1.0, float(rt.tune("modes", "cruise_reference_mw")))


func section() -> Dictionary:
	return {
		"alert": alert, "mode": mode, "docked": docked, "load_pct_cruise": load_pct,
		"reduced_advised": load_pct < float(rt.tune("modes", "reduced_trigger_pct")),
		"restricted": RESTRICTED.duplicate() if mode == "reduced_power" else [],
		"env_limit": effective_env_limit(),
	}


# ---- Phase 7 carry-over: diagnostics and cold core at an alert (ADR 0004 section 4) ----------------------------------

func _queue_diag(level: int, key: String) -> void:
	for t: Variant in rt.tune("alert_auto", key):
		diag_pending.append({"level": level, "target": str(t)})


func _on_mode_change() -> void:
	diag_pending = []
	diag_repeat_at = -1
	match mode:
		"yellow_alert":
			_queue_diag(4, "yellow_targets")  # D-MODE-002
		"red_alert":
			_queue_diag(3, "red_targets")  # D-MODE-006
			diag_repeat_at = rt.sim.tick + int(rt.tune("alert_auto", "repeat_ticks"))  # D-MODE-007
		"reduced_power":
			_queue_diag(5, "reduced_targets")  # D-MODE-027
	if (mode == "yellow_alert" or mode == "red_alert") and rt.comp("warp_core").get("state", "") == "cold":
		core_auto = true
		core_tries = 0
		core_seen = false
		rt.event("core_start_auto", {"text": "the alert starts the cold warp core (D-WARP-033)"})
	elif mode != "yellow_alert" and mode != "red_alert":
		core_auto = false


func _pump_diag() -> void:
	if diag_repeat_at >= 0 and mode == "red_alert" and rt.sim.tick >= diag_repeat_at:
		_queue_diag(4, "red_targets")
		diag_repeat_at += int(rt.tune("alert_auto", "repeat_ticks"))
	if diag_pending.is_empty() or not rt.computer.running.is_empty():
		return
	if rt.computer.primary_ok() <= 0 and not rt.computer.core_ok("e1"):
		return
	var d: Dictionary = diag_pending.pop_front()
	var r: Dictionary = rt.send_auto({"type": "diag_run", "level": d["level"], "target": d["target"]}, "diag_auto")
	if not r.get("accepted", false):
		rt._log("diag_auto_failed", d["target"], "Level %d diagnostic of %s refused: %s" % [d["level"], d["target"], str(r.get("reason", ""))])


func _auto_core() -> void:
	if not core_auto:
		return
	var st: String = rt.comp("warp_core").get("state", "")
	if st != "cold":
		core_auto = false  # the start-up is under way in the generic reactor (or the player took over)
		return
	var stage: String = rt.warp.stage
	if stage != "cold":
		core_seen = true
	elif core_seen:
		core_auto = false  # the player shut the start-up down: the alert does not restart it
		rt._log("auto", "warp_core", "automatic core start stopped: the start-up was shut down")
		return
	if rt.sim.tick % int(rt.tune("alert_auto", "core_retry_ticks")) != 0:
		return
	var c := {}
	match stage:
		"cold":
			c = {"type": "reactor_start", "target": "warp_core"}
		"heated":
			c = {"type": "core_inject"}
		"idle":
			c = {"type": "core_pressurize"}
	if c.is_empty():
		return
	var r: Dictionary = rt.send_auto(c)
	if not r.get("accepted", false):
		core_tries += 1
		if core_tries >= int(rt.tune("alert_auto", "core_tries")):
			core_auto = false
			rt._log("auto_failed", "warp_core", "automatic core start gave up: %s" % str(r.get("reason", "")))

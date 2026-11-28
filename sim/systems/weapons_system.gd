class_name WeaponsSystem
extends ShipSystem
## Weapons power, 3 torpedo launchers and the auto-destruct end state (ADR 0003).
## Phasers: 12 arrays (D-PHAS-013), fed from the EPS (D-PHAS-002); the standby level is the allocation of the
## phaser_array consumer: cold, partial or full (D-MODE-017, D-MODE-019, D-MODE-020); the mode sets it too (ModeSystem);
## Reduced Power shuts the phasers down (D-MODE-027).
## Torpedoes: launchers forward (Deck 25), aft (Deck 35) and one aft-firing in the Saucer Module (D-TORP-002, D-TORP-010);
## up to 10 loaded each (D-TORP-003), 275 casings aboard (D-TORP-004), prime with 1.5 kg (D-TORP-005), 1.02 s arming
## (D-TORP-008). Load, prime and reload times are game-sized (D-TORP-013). The saucer launcher is closed to space while the
## ship is joined (D-TORP-010).
## Auto-destruct (D-DEST-001..007): started by the captain or first officer (the operations manager as fallback), confirmed
## by a different officer, then the countdown runs; abort by the captain or first officer before T-0. At T-0 the ship is
## destroyed (reason autodestruct); the primary yield belongs to the docked ship, the secondary to a separated ship
## (D-DEST-004, D-DEST-005, D-DEST-007).
## Commands: phaser_standby_set {value cold|partial|full}, torpedo_load {launcher, count}, torpedo_prime {launcher},
## torpedo_fire {launcher}, autodestruct_start {by, seconds}, autodestruct_confirm {by}, autodestruct_abort {by}.

const LAUNCHERS := {"fwd": "torpedo_launcher_fwd", "aft": "torpedo_launcher_aft", "saucer": "torpedo_launcher_saucer"}
const AUTH := ["captain", "xo", "ops"]
const ARRAYS := 12

var stock: int = 275
var launchers: Dictionary = {}
var charge: float = 0.0
var ad_state: String = "idle"
var ad_by: String = ""
var ad_left: int = 0


func setup(runtime: Variant) -> void:
	super.setup(runtime)
	stock = int(rt.tune("weapons", "casings"))
	for k: String in LAUNCHERS:
		launchers[k] = {"loaded": 0, "primed": false, "reload": 0, "prime_left": 0}


func standby_name() -> String:
	var a: float = float(rt.comp("phaser_array").get("allocation", 0.0))
	if a >= 0.99:
		return "full"
	if a >= 0.4:
		return "partial"
	return "cold"


func usable(key: String) -> bool:
	var id: String = LAUNCHERS[key]
	if not rt.alive(id):
		return false
	if key == "saucer" and rt.separation.state != "separated":
		return false  # the aft saucer launcher is open to space only when the Battle Section is separated (D-TORP-010)
	return true


func handle(cmd: Dictionary, _snap: Dictionary) -> Variant:
	var type: Variant = cmd.get("type", null)
	match type:
		"phaser_standby_set":
			var v: Variant = cmd.get("value", null)
			if not ["cold", "partial", "full"].has(v):
				return no("standby must be cold, partial or full")
			if rt.modes.mode == "reduced_power":
				return no("phasers are cold-shut in Reduced Power (D-MODE-027)")
			rt.cmd({"type": "set_allocation", "target": "phaser_array", "value": {"cold": 0.1, "partial": 0.5, "full": 1.0}[v]})
			return ok()
		"torpedo_load", "torpedo_prime", "torpedo_fire":
			return _torpedo(type, cmd)
		"autodestruct_start", "autodestruct_confirm", "autodestruct_abort":
			return _autodestruct(type, cmd)
	return null


func _torpedo(type: String, cmd: Dictionary) -> Dictionary:
	var l: Variant = cmd.get("launcher", null)
	if typeof(l) != TYPE_STRING or not LAUNCHERS.has(l):
		return no("launcher must be fwd, aft or saucer")
	if rt.modes.mode == "reduced_power":
		return no("launchers are cold-shut in Reduced Power (D-MODE-027)")
	var st: Dictionary = launchers[l]
	if not usable(l):
		return no("the %s launcher is lost or closed" % l)
	match type:
		"torpedo_load":
			var n: Variant = cmd.get("count", null)
			if not finite(n) or int(n) < 1 or absf(float(n) - roundf(float(n))) > 1e-9:
				return no("count must be a positive integer")
			if int(st["loaded"]) + int(n) > int(rt.tune("weapons", "launcher_capacity")):
				return no("a launcher holds at most 10 torpedoes (D-TORP-003)")
			if int(n) > stock:
				return no("not enough casings aboard (D-TORP-004)")
			stock -= int(n)
			st["loaded"] = int(st["loaded"]) + int(n)
			return ok()
		"torpedo_prime":
			if int(st["loaded"]) < 1:
				return no("nothing loaded")
			st["primed"] = true
			st["prime_left"] = int(rt.tune("weapons", "prime_ticks"))
			return ok()
	if int(st["loaded"]) < 1:
		return no("nothing loaded")
	if not st["primed"] or int(st["prime_left"]) > 0:
		return no("the launcher is not primed and armed (D-TORP-005, D-TORP-008)")
	if int(st["reload"]) > 0:
		return no("the launcher is reloading")
	if rt.pf(LAUNCHERS[l]) < 0.5:
		return no("the launcher has no power")
	st["loaded"] = int(st["loaded"]) - 1
	st["reload"] = int(rt.tune("weapons", "reload_ticks"))
	if int(st["loaded"]) < 1:
		st["primed"] = false
	rt.event("torpedo_fired", {"launcher": l})
	return ok()


func _autodestruct(type: String, cmd: Dictionary) -> Dictionary:
	var by: Variant = cmd.get("by", null)
	if typeof(by) != TYPE_STRING or not AUTH.has(by):
		return no("by must be captain, xo or ops (D-DEST-001)")
	match type:
		"autodestruct_start":
			if ad_state != "idle" and ad_state != "aborted":
				return no("auto-destruct already %s" % ad_state)
			var s: Variant = cmd.get("seconds", null)
			if not finite(s) or float(s) < float(rt.tune("weapons", "autodestruct_min_s")) or float(s) > float(rt.tune("weapons", "autodestruct_max_s")):
				return no("seconds must be within %s..%s" % [str(rt.tune("weapons", "autodestruct_min_s")), str(rt.tune("weapons", "autodestruct_max_s"))])
			ad_state = "started"
			ad_by = by
			ad_left = int(float(s) / Sim.DT)
			rt.event("autodestruct_started", {"by": by})
			return ok()
		"autodestruct_confirm":
			if ad_state != "started":
				return no("auto-destruct has not been started")
			if by == ad_by:
				return no("a different officer must confirm (D-DEST-002)")
			ad_state = "counting"
			rt.event("autodestruct_confirmed", {"by": by})
			return ok()
	if by != "captain" and by != "xo":
		return no("only the captain or first officer can cancel (D-DEST-003)")
	if ad_state != "started" and ad_state != "counting":
		return no("nothing to abort (state %s)" % ad_state)
	ad_state = "aborted"
	rt.event("autodestruct_aborted", {"by": by})
	return ok()


func update(_snap: Dictionary) -> void:
	var alloc: float = float(rt.comp("phaser_array").get("allocation", 0.0))
	charge = move_toward(charge, alloc * rt.pf("phaser_array"), float(rt.tune("weapons", "charge_rate")))
	for k: String in LAUNCHERS:
		var st: Dictionary = launchers[k]
		if int(st["reload"]) > 0:
			st["reload"] = int(st["reload"]) - 1
		if int(st["prime_left"]) > 0:
			st["prime_left"] = int(st["prime_left"]) - 1
		var mw := 0.0
		if int(st["loaded"]) > 0:
			mw = float(rt.tune("weapons", "launcher_mw")) * (1.0 if st["primed"] else 0.25)
		rt.set_demand(LAUNCHERS[k], mw)
	if ad_state == "counting":
		ad_left -= 1
		if ad_left <= 0:
			ad_state = "done"
			rt.destroy_ship("autodestruct")


func section() -> Dictionary:
	var arr := 0
	for i in range(1, ARRAYS + 1):
		if rt.alive("phaser_arr_%02d" % i):
			arr += 1
	var alloc: float = float(rt.comp("phaser_array").get("allocation", 0.0))
	var tubes := {}
	for k: String in LAUNCHERS:
		var st: Dictionary = launchers[k]
		tubes[k] = {
			"usable": usable(k), "loaded": st["loaded"], "primed": st["primed"],
			"armed": st["primed"] and int(st["prime_left"]) <= 0, "reload_s": float(st["reload"]) * Sim.DT,
		}
	tubes["stock"] = stock
	return {
		"phasers": {
			"standby": standby_name(), "arrays_on": mini(int(roundf(alloc * ARRAYS)), arr),
			"mw": float(rt.comp("phaser_array").get("power", 0.0)), "charge": charge,
		},
		"torpedoes": tubes,
		"autodestruct": {
			"state": ad_state, "kind": "secondary" if rt.separation.state == "separated" else "primary",
			"left_s": float(ad_left) * Sim.DT if ad_state == "counting" or ad_state == "started" else 0.0,
		},
	}


func sections() -> Dictionary:
	return {"weapons": section()}

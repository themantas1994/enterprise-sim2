class_name WeaponsSystem
extends ShipSystem
## Weapons power, 3 torpedo launchers and the auto-destruct end state (ADR 0003).
## Phasers: 12 arrays (D-PHAS-013), fed from the EPS (D-PHAS-002); the standby level is the allocation of the
## phaser_array consumer: cold, partial or full (D-MODE-017, D-MODE-019, D-MODE-020), allocations from the ship file; the
## mode sets it too (ModeSystem). At least 40 percent of the arrays (5 of 12) stand ready at cold standby whatever the
## allocation (D-MODE-017); Reduced Power shuts the phasers down (D-MODE-027).
## Torpedoes: launchers forward (Deck 25), aft (Deck 35) and one aft-firing in the Saucer Module (D-TORP-002, D-TORP-010);
## up to 10 loaded each (D-TORP-003), 275 casings aboard (D-TORP-004), prime with 1.5 kg (D-TORP-005), 1.02 s arming
## (D-TORP-008). Load, prime and reload times are game-sized (D-TORP-013). The saucer launcher is closed to space while the
## ship is joined (D-TORP-010).
## Auto-destruct (D-DEST-001..007): started by the captain or first officer (the operations manager as fallback), confirmed
## by a different officer, then the countdown runs; abort by the captain or first officer before T-0. At T-0 the ship is
## destroyed (reason autodestruct); the primary yield belongs to the docked ship, the secondary to a separated ship
## (D-DEST-004, D-DEST-005, D-DEST-007).
## Commands: phaser_standby_set {value cold|partial|full}, torpedo_load {launcher, count}, torpedo_prime {launcher},
## torpedo_fire {launcher}, autodestruct_start {by, seconds}, autodestruct_confirm {by}, autodestruct_abort {by},
## officer_available {officer captain|xo|ops, value bool}. Authority (D-DEST-001, D-DEST-002): the captain starts and the
## first officer confirms; the first officer may start only while the captain is unavailable, the operations manager
## only while captain and first officer are unavailable; the operations manager confirms only while the first officer
## is unavailable or started it; the captain confirms a start by the operations manager. An unavailable officer cannot act.
## The captain or first officer may abort (once available again), the operations manager only while both are unavailable,
## so a start by the operations manager can always be undone. The interval is chosen at the start (D-DEST-002 puts it
## after the confirmation; documented simplification).

const LAUNCHERS := {"fwd": "torpedo_launcher_fwd", "aft": "torpedo_launcher_aft", "saucer": "torpedo_launcher_saucer"}
const AUTH := ["captain", "xo", "ops"]
const ARRAYS := 12

var stock: int = 275
var launchers: Dictionary = {}
var charge: float = 0.0
var ad_state: String = "idle"
var ad_by: String = ""
var ad_left: int = 0
var ad_conf: String = ""
var unavailable: Array = []  # officers who cannot act (officer_available), D-DEST-001


func setup(runtime: Variant) -> void:
	super.setup(runtime)
	stock = int(rt.tune("weapons", "casings"))
	for k: String in LAUNCHERS:
		launchers[k] = {"loaded": 0, "primed": false, "reload": 0, "prime_left": 0}


func standby_name() -> String:
	var a: float = float(rt.comp("phaser_array").get("allocation", 0.0))
	var al: Dictionary = rt.tune("weapons", "standby_alloc")
	if a >= float(al["full"]) - 0.01:
		return "full"
	if a >= float(al["partial"]) - 0.01:
		return "partial"
	return "cold"


## Arrays that stand ready at cold standby: 40 percent of 12 (D-MODE-017), none while the phasers are shut in Reduced Power.
func _cold_arrays() -> int:
	return 0 if rt.modes.mode == "reduced_power" else int(rt.tune("weapons", "cold_arrays"))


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
			var ev := chk_str(cmd, "value", ["cold", "partial", "full"])
			if ev != "":
				return no(ev)
			if rt.modes.mode == "reduced_power":
				return no("phasers are cold-shut in Reduced Power (D-MODE-027)")
			rt.cmd({"type": "set_allocation", "target": "phaser_array", "value": float(rt.tune("weapons", "standby_alloc")[cmd["value"]])})
			return ok()
		"torpedo_load", "torpedo_prime", "torpedo_fire":
			return _torpedo(type, cmd)
		"autodestruct_start", "autodestruct_confirm", "autodestruct_abort":
			return _autodestruct(type, cmd)
		"officer_available":
			var eo := chk_str(cmd, "officer", AUTH)
			if eo == "":
				eo = chk_bool(cmd, "value")
			if eo != "":
				return no(eo)
			unavailable.erase(cmd["officer"])
			if not cmd["value"]:
				unavailable.append(cmd["officer"])
			return ok()
	return null


func _torpedo(type: String, cmd: Dictionary) -> Dictionary:
	var el := chk_str(cmd, "launcher", LAUNCHERS.keys())
	if el != "":
		return no(el)
	var l: String = cmd["launcher"]
	if rt.modes.mode == "reduced_power":
		return no("launchers are cold-shut in Reduced Power (D-MODE-027)")
	var st: Dictionary = launchers[l]
	if not usable(l):
		return no("the %s launcher is lost or closed" % l)
	match type:
		"torpedo_load":
			var en := chk_int(cmd, "count", 1, 1000)
			if en != "":
				return no(en)
			var n: Variant = cmd["count"]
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
	if rt.pf(LAUNCHERS[l]) < float(rt.tune("weapons", "launcher_pf_min")):
		return no("the launcher has no power")
	st["loaded"] = int(st["loaded"]) - 1
	st["reload"] = int(rt.tune("weapons", "reload_ticks"))
	if int(st["loaded"]) < 1:
		st["primed"] = false
	rt.event("torpedo_fired", {"launcher": l})
	return ok()


func _autodestruct(type: String, cmd: Dictionary) -> Dictionary:
	var eby := chk_str(cmd, "by", AUTH)
	if eby != "":
		return no(eby + " (D-DEST-001)")
	var by: String = cmd["by"]
	if unavailable.has(by):
		return no("%s is unavailable (D-DEST-001)" % by)
	match type:
		"autodestruct_start":
			if ad_state != "idle" and ad_state != "aborted":
				return no("auto-destruct already %s" % ad_state)
			if by == "xo" and not unavailable.has("captain"):
				return no("the captain starts the auto-destruct; the first officer only while the captain is unavailable (D-DEST-001)")
			if by == "ops" and not (unavailable.has("captain") and unavailable.has("xo")):
				return no("the operations manager starts only while captain and first officer are unavailable (D-DEST-001)")
			var s: Variant = cmd.get("seconds", null)
			var esec := chk_num(cmd, "seconds", float(rt.tune("weapons", "autodestruct_min_s")), float(rt.tune("weapons", "autodestruct_max_s")))
			if esec != "":
				return no(esec)
			ad_state = "started"
			ad_by = by
			ad_conf = ""
			ad_left = roundi(float(s) / Sim.DT)
			rt.event("autodestruct_started", {"by": by})
			return ok()
		"autodestruct_confirm":
			if ad_state != "started":
				return no("auto-destruct has not been started")
			if by == ad_by:
				return no("a different officer must confirm (D-DEST-002)")
			if by == "ops" and not (unavailable.has("xo") or ad_by == "xo"):
				return no("the first officer confirms; the operations manager only as fallback (D-DEST-002)")
			if by == "captain" and ad_by != "ops":
				return no("the first officer confirms (D-DEST-002)")
			ad_state = "counting"
			ad_conf = by
			rt.event("autodestruct_confirmed", {"by": by})
			return ok()
	if by == "ops" and not (unavailable.has("captain") and unavailable.has("xo")):
		return no("only the captain or first officer can cancel; the operations manager only while both are unavailable (D-DEST-003)")
	if ad_state != "started" and ad_state != "counting":
		return no("nothing to abort (state %s)" % ad_state)
	ad_state = "aborted"
	ad_conf = ""
	rt.event("autodestruct_aborted", {"by": by})
	return ok()


## D-MODE-019, D-MODE-020: Yellow primes one loaded torpedo, Red arms every loaded launcher (log kind torpedo_auto).
func _alert_readiness() -> void:
	var m: String = rt.modes.eff_mode()
	if m != "yellow_alert" and m != "red_alert":
		return
	var primed_n := 0
	for k: String in LAUNCHERS:
		if launchers[k]["primed"]:
			primed_n += 1
	for k: String in LAUNCHERS:
		var st: Dictionary = launchers[k]
		if st["primed"] or int(st["loaded"]) < 1 or not usable(k):
			continue
		if m == "yellow_alert" and primed_n >= 1:
			break
		st["primed"] = true
		st["prime_left"] = int(rt.tune("weapons", "prime_ticks"))
		primed_n += 1
		rt._log("torpedo_auto", k, "%s launcher primed by the %s (D-MODE-019, D-MODE-020)" % [k, "yellow alert" if m == "yellow_alert" else "red alert"])


func update(_snap: Dictionary) -> void:
	_alert_readiness()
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
			"standby": standby_name(), "arrays_on": mini(maxi(int(roundf(alloc * ARRAYS)), _cold_arrays()), arr),
			"mw": float(rt.comp("phaser_array").get("power", 0.0)), "charge": charge,
		},
		"torpedoes": tubes,
		"autodestruct": {
			"state": ad_state, "kind": "secondary" if rt.separation.state == "separated" else "primary",
			"left_s": float(ad_left) * Sim.DT if ad_state == "counting" or ad_state == "started" else 0.0,
			"auth": {"started_by": ad_by if ad_state != "idle" else "", "confirmed_by": ad_conf, "unavailable": unavailable.duplicate()},
		},
	}


func sections() -> Dictionary:
	return {"weapons": section()}


func validate_state(d: Dictionary) -> bool:
	for o: Variant in d["unavailable"]:
		if typeof(o) != TYPE_STRING or not AUTH.has(o):
			return false
	return ["idle", "started", "counting", "aborted", "done"].has(d["ad_state"])

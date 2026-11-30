class_name PodModel
extends RefCounted
## Phase 9 A9: the pure model of the antimatter pod containment strip. `view(snap, prev, opts)` reads `ship.fuel` (containment 0..1,
## pods_ejected, antimatter_m3, generator_on), the 30 pod components `antimatter_pod_01..30` and the `antimatter_containment` consumer
## (the power feed). Without pod components in the snapshot it draws 30 equal cells from the containment value (`from_components` false).
## The field of one pod is the containment times that pod's integrity. No nodes, never throws, the empty snapshot is a valid idle picture.
## `opts` {reduced, degraded, hidden} as in DeflectorBeamModel. Manual values: 30 pods (D-FUEL-001), 100 m3 each and 3,000 m3 in all
## (D-FUEL-002, D-FUEL-003). Tuning constants: ledger rows D-ANIM-075 to D-ANIM-079.

const PODS := 30                       # D-FUEL-001
const POD_M3 := 100.0                  # D-FUEL-002
const TOTAL_M3 := 3000.0               # D-FUEL-003
const FEED_ID := "antimatter_containment"
const CONTAIN_OK := 0.75               # D-ANIM-075: a cell whose field is below this is weak (flicker and hatching)
const CONTAIN_FAIL := 0.25             # D-ANIM-075: containment below this fails the picture
const FALL_EPS := 0.002                # D-ANIM-076: containment drop between snapshots that counts as falling


static func view(snap: Dictionary, prev: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var f := StripUtil.section(snap, "fuel")
	var empty := f.is_empty()
	var containment := clampf(StripUtil.num(f.get("containment", 0.0)), 0.0, 1.0)
	var ejected := StripUtil.flag(f.get("pods_ejected", false))
	var antimatter := maxf(0.0, StripUtil.num(f.get("antimatter_m3", 0.0)))
	var pf := StripUtil.section(prev, "fuel")
	var falling := not pf.is_empty() and not empty and containment < StripUtil.num(pf.get("containment", containment), containment) - FALL_EPS and not ejected

	var comps := StripUtil.dict(snap.get("components", {}))
	var from_comps := comps.has("antimatter_pod_01")
	var pods: Array = []
	var lost := 0
	var weak := 0
	for i in PODS:
		var c := StripUtil.comp(snap, "antimatter_pod_%02d" % (i + 1)) if from_comps else {}
		var integ := clampf(StripUtil.num(c.get("integrity", 100.0), 100.0) / 100.0, 0.0, 1.0)
		var field := containment * integ
		var st := "contained"
		if ejected:
			st = "ejected"
		elif StripUtil.dead(c) or (not empty and containment <= 0.0):
			st = "lost"
			lost += 1
		elif field < CONTAIN_OK:
			st = "weak"
			weak += 1
		pods.append({"i": i, "state": st, "field": field})

	var fc := StripUtil.comp(snap, FEED_ID)
	var feed_lost := StripUtil.dead(fc)
	var feed_mw := maxf(0.0, StripUtil.num(fc.get("power", 0.0)))
	var feed_on := not feed_lost and feed_mw > 0.0

	var state := "normal"
	if ejected:
		state = "lost"
	elif containment < CONTAIN_FAIL and not empty or lost > 0 or feed_lost:
		state = "failed"
	elif not empty and (containment < CONTAIN_OK or falling or weak > 0):
		state = "stressed"
	elif empty or antimatter <= 0.0:
		state = "idle"

	var reduced := StripUtil.flag(opts.get("reduced", false))
	var calm := reduced or StripUtil.flag(opts.get("degraded", false)) or StripUtil.flag(opts.get("hidden", false))
	return {
		"empty": empty, "state": state, "pods": pods, "from_components": from_comps, "lost_pods": lost, "weak_pods": weak,
		"containment": containment, "falling": falling, "ejected": ejected, "fill": clampf(antimatter / TOTAL_M3, 0.0, 1.0),
		"antimatter_m3": antimatter, "generator_on": StripUtil.flag(f.get("generator_on", false)),
		"feed": {"on": feed_on, "mw": feed_mw, "lost": feed_lost},
		"motion": not reduced, "flicker": not calm and (state == "stressed" or state == "failed"), "particles": 0,
	}

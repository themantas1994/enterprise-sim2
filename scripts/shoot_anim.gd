extends SceneTree
## Phase 8 screenshot driver (run by scripts/shoot_anim.sh under Xvfb). Opens the real shell with a paused real runtime, shows each
## new panel, publishes a named state as the snapshot, holds the animation phase at 0.22 and saves the viewport.
## Arguments: --size=desktop|phone --out=<dir>.

const F := preload("res://tests/ui/anim_fixtures.gd")
const HostScript := preload("res://ui/sim_host.gd")
const SHIP := "res://ships/1701d.json"
const STATES := ["cold", "running", "warp96", "coolant_leak", "injector_fault", "containment_fault", "breach_contained", "reduced_motion", "degraded"]
const VIEWS := ["core_cutaway", "flow_map"]
const PHASE := 0.22

var _out := "docs/screens/anim"
var _size := "desktop"
var _topo: Array[Dictionary] = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			_size = a.trim_prefix("--size=")
		elif a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	UiSettings.isolate()
	UiScale.set_override(1.0, 1.0) if _size == "desktop" else UiScale.set_override(2.5, 1.5)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var host: Node = HostScript.new()
	host.auto_start = false
	host.paused = true
	host.save_dir = "user://shoot_saves"
	if not host.start(SHIP, 7):
		push_error("shoot_anim: ship did not start")
		quit(1)
		return
	root.add_child(host)
	_topo = FlowModel.topology(ShipData.read_file(SHIP))
	var base: Dictionary = host.snapshot.duplicate(true)
	var main: Control = (load("res://ui/main.tscn") as PackedScene).instantiate()
	main.host = host
	main.load_settings = false
	main.resize_delay = 0.0
	root.add_child(main)
	await _frames(4)
	var failures := 0
	for view: String in VIEWS:
		main.show_panel(view)
		await _frames(4)
		for st: String in STATES:
			if (st == "degraded" or st == "containment_fault") and view != "core_cutaway":
				continue
			UiSettings.set_reduced_motion(st == "reduced_motion")
			var snap := _state(base, st)
			host.prev = host.snapshot
			host.snapshot = snap
			host.snapshot_ready.emit(snap, host.prev)
			var panel: AnimPanel = main._node
			panel.clock.hold = true
			panel.clock.set_phase(PHASE)
			if view == "core_cutaway":
				(panel.view as CoreView).perf.degraded = st == "degraded"
				(panel.view as CoreView).apply(snap)
			await _frames(4)
			var path := "%s/%s_%s_%s.png" % [_out, view, st, _size]
			failures += _save(path)
			if view == "flow_map":
				# the map is fitted to the width and scrolls vertically: also shoot the bottom half
				(panel.map as FlowMap).set_pan(Vector2(0, -100000))
				await _frames(3)
				failures += _save("%s/%s_%s_%s_bottom.png" % [_out, view, st, _size])
				(panel.map as FlowMap).set_pan(Vector2.ZERO)
			elif _size == "phone":
				# the readout column scrolls on a short window: also shoot its end
				panel._scroll.scroll_vertical = 100000
				await _frames(3)
				failures += _save("%s/%s_%s_%s_scrolled.png" % [_out, view, st, _size])
				panel._scroll.scroll_vertical = 0
	UiSettings.set_reduced_motion(false)
	quit(1 if failures > 0 else 0)


func _save(path: String) -> int:
	if root.get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("shoot_anim: cannot save " + path)
		return 1
	return 0


func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	for k: Variant in b:
		if a.has(k) and typeof(a[k]) == TYPE_DICTIONARY and typeof(b[k]) == TYPE_DICTIONARY:
			a[k] = _merge(a[k], b[k])
		else:
			a[k] = b[k]
	return a


## The base snapshot of the paused real runtime with the flows and core of one named state written over it.
func _state(base: Dictionary, st: String) -> Dictionary:
	var snap := base.duplicate(true)
	var comps: Dictionary = snap["components"]
	var running := st != "cold" and st != "breach_contained"
	# Flows that add up like the real grid: consumers draw, nodes pass it up to the sub-trunks, hubs to the trunks, the core to both.
	var n := 0
	var node_in := {}
	for t in _topo:
		n += 1
		var id: String = t["id"]
		if not comps.has(id):
			continue
		var c: Dictionary = comps[id]
		c["state"] = "ok"
		c["temp"] = 40.0
		c["load"] = 0.0
		c["power"] = 0.0
		if running and id.begins_with("ld_"):
			var load_value := (0.12 + 0.03 * float(n % 20)) if st != "warp96" else (0.45 + 0.02 * float(n % 20))
			c["load"] = load_value
			c["power"] = load_value * 500.0
			node_in[t["from"]] = float(node_in.get(t["from"], 0.0)) + c["power"]
		elif running and id.begins_with("feed_"):
			c["load"] = 0.4
			c["power"] = 300.0
	var feeds_saucer := 0.0
	for t in _topo:
		if str(t["id"]).begins_with("feed_") and t["to"] == "eps_node_saucer" and running:
			feeds_saucer += 300.0
	var out := {
		"eps_sub_saucer": maxf(0.0, float(node_in.get("eps_node_saucer", 0.0)) - feeds_saucer),
		"eps_sub_weapons": float(node_in.get("eps_node_weapons", 0.0)),
		"eps_sub_engineering": float(node_in.get("eps_node_engineering", 0.0)),
		"eps_sub_nacelle": float(node_in.get("eps_node_nacelle", 0.0)),
	}
	out["eps_trunk_a"] = float(out["eps_sub_saucer"]) + float(out["eps_sub_weapons"])
	out["eps_trunk_b"] = maxf(0.0, float(out["eps_sub_engineering"]) + float(out["eps_sub_nacelle"]) - (300.0 if running else 0.0))
	for id: String in out:
		if comps.has(id):
			comps[id]["power"] = out[id]
			comps[id]["load"] = float(out[id]) / 4000.0
	if st == "warp96":
		for id in ["eps_trunk_a", "eps_trunk_b"]:
			comps[id]["load"] = 1.05
	comps["warp_core"]["power"] = float(out["eps_trunk_a"]) + float(out["eps_trunk_b"])
	for t in _topo:
		if str(t["id"]).begins_with("feed_") and running and comps.has(t["from"]):
			comps[t["from"]]["power"] = 300.0      # the producers that feed the nodes
	var warp := F.warp()
	var prop := {"warp": 9.0, "warp_target": 9.0}
	var plasma := 0.7
	var over := {}
	match st:
		"cold":
			warp = F.warp({"stage": "cold", "step": 0, "cap": 0.0, "forcefield": 0.0, "forcefield_on": false, "pressure_kpa": 0.0})
			prop = {"warp": 0.0, "warp_target": 0.0}
			plasma = 0.0
		"warp96":
			warp = F.warp({"cap": 1.0, "ratio": 1.2, "ratio_target": 1.2})
			prop = {"warp": 9.6, "warp_target": 9.6}
			plasma = 1.0
			for id in ["eps_sub_nacelle", "ld_warp_nacelle_port", "ld_warp_nacelle_stbd"]:
				comps[id]["load"] = 1.12
			comps["ld_bussard_collector_stbd"]["state"] = "cut"
			over = {"ship": {"coolant": {"coolant_eps": {"isolated": true}}}}
		"coolant_leak":
			over = {"ship": {"coolant": {"coolant_core": {"leak_rate": 0.4, "level": 55.0, "flow": 0.8}, "coolant_eps": {"leak_rate": 0.2, "level": 70.0}}}}
		"injector_fault":
			warp = F.warp({"antimatter_usable": 2, "matter_usable": 4, "cap": 0.8})
		"containment_fault":
			warp = F.warp({"fault_active": true, "cap": 0.9})
		"breach_contained":
			warp = F.warp({"stage": "breach", "breach": "contained", "cap": 0.0})
	snap["ship"] = snap.get("ship", {}).duplicate(true)
	snap["ship"]["warp"] = warp
	snap["ship"]["propulsion"] = _merge(snap["ship"].get("propulsion", {}), prop)
	var nac: Dictionary = snap["ship"].get("nacelles", {})
	for side in ["port", "stbd"]:
		nac[side] = _merge(nac.get(side, {}), {"attached": true, "plasma_flow": plasma, "coil_heat": 0.2})
	snap["ship"]["nacelles"] = nac
	var cool: Dictionary = snap["ship"].get("coolant", {})
	for loop in ["coolant_core", "coolant_eps"]:
		cool[loop] = _merge(cool.get(loop, {}), F.loop())
	snap["ship"]["coolant"] = cool
	return _merge(snap, over)

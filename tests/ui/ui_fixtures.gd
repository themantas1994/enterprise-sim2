extends RefCounted
## PLACEHOLDER ids and values for the UI tests; not ship data. A fixture panel map in the shape of the ship
## file's `panels` object, and a matching component table with a mix of kinds and states.

const MAP := {
	"msd": {"title": "Master Systems Display", "components": ["warp_core", "coolant_core", "antimatter_pod_01", "antimatter_pod_02", "antimatter_pod_03", "antimatter_pod_04", "eps_trunk_a", "shield_grid", "impulse_main"]},
	"warp_core": {"title": "Warp Core", "components": ["warp_core", "warp_injector_matter_1", "warp_injector_matter_2", "warp_injector_antimatter_1", "warp_constrictor_upper", "warp_dilithium_frame", "warp_nacelle_port", "coolant_core"]},
	"fuel": {"title": "Fuel", "components": ["antimatter_pod_01", "antimatter_pod_02", "antimatter_pod_03", "antimatter_pod_04", "deuterium_tank_main", "antimatter_generator"]},
	"eps": {"title": "Power Distribution", "components": ["warp_core", "impulse_main", "eps_trunk_a", "eps_trunk_b", "eps_cross_link", "shield_grid", "life_support"]},
	"shields": {"title": "Shields", "components": ["shield_grid", "shield_gen_p1", "shield_gen_p2", "shield_backup_primary"]},
	"impulse": {"title": "Impulse", "components": ["impulse_main", "aux_fusion_1", "impulse_drive", "deuterium_tank_main"]},
	"sif_idf": {"title": "SIF and IDF", "components": ["sif_grid", "sif_gen_p1", "idf_grid", "idf_gen_p1"]},
	"damage_control": {"title": "Damage Control", "components": ["dc_team_1", "dc_team_2"]},
}

const HostScript := preload("res://ui/sim_host.gd")
const SHIP := "res://ships/1701d.json"
const SIZES := {"desktop": [Vector2i(1280, 720), 1.0, 1.0], "phone": [Vector2i(1440, 720), 2.5, 1.5]}


## UiSettings isolation for a suite: its own settings file, named after the suite script so parallel suites do not collide.
static func settings_path(suite: Object) -> String:
	return "user://%s_settings.cfg" % suite.get_script().resource_path.get_file().get_basename()


static func isolate(suite: Object) -> void:
	UiSettings.isolate(settings_path(suite))


static func release(suite: Object) -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(settings_path(suite))
	DirAccess.remove_absolute(settings_path(suite) + ".tmp")


static func comp(kind: String, state: String = "ok", extra: Dictionary = {}) -> Dictionary:
	var c := {"kind": kind, "state": state, "power": 120.0, "temp": 35.0, "integrity": 100.0, "efficiency": 1.0, "load": 0.6}
	c.merge(extra, true)
	return c


static func components() -> Dictionary:
	var c := {}
	c["warp_core"] = comp("producer", "online", {"countdown": 0, "load": 0.8})
	c["impulse_main"] = comp("producer", "ok")
	c["aux_fusion_1"] = comp("producer", "ok")
	for id in ["coolant_core", "deuterium_tank_main", "antimatter_generator"]:
		c[id] = comp("store", "ok", {"charge": 500.0})
	for i in range(1, 5):
		c["antimatter_pod_%02d" % i] = comp("store", "ok", {"charge": 90.0 + i})
	c["antimatter_pod_03"]["integrity"] = 60.0
	for id in ["warp_injector_matter_1", "warp_injector_matter_2", "warp_injector_antimatter_1", "warp_constrictor_upper", "warp_dilithium_frame", "warp_nacelle_port"]:
		c[id] = comp("consumer", "ok", {"demand": 50.0, "allocation": 1.0, "priority": 10})
	c["eps_trunk_a"] = comp("conduit", "ok", {"cut": false})
	c["eps_trunk_b"] = comp("conduit", "ok", {"cut": false, "integrity": 40.0})
	c["eps_cross_link"] = comp("conduit", "cut", {"cut": true})
	for id in ["shield_grid", "life_support", "impulse_drive", "sif_grid", "idf_grid"]:
		c[id] = comp("consumer", "ok", {"demand": 80.0, "allocation": 0.75, "priority": 5})
	c["shield_gen_p1"] = comp("producer", "ok")
	c["shield_gen_p2"] = comp("producer", "partial", {"integrity": 70.0})
	c["shield_backup_primary"] = comp("store", "ok", {"charge": 40.0})
	c["sif_gen_p1"] = comp("producer", "ok")
	c["idf_gen_p1"] = comp("producer", "unpowered", {"integrity": 20.0})
	c["dc_team_1"] = comp("consumer", "ok", {"demand": 1.0, "allocation": 1.0, "priority": 50})
	c["dc_team_2"] = comp("consumer", "shed", {"demand": 1.0, "allocation": 1.0, "priority": 50})
	# Not in any panel map: must never show up anywhere.
	c["decoy_zz"] = comp("consumer", "destroyed", {"integrity": 0.0, "demand": 1.0, "allocation": 1.0, "priority": 1})
	return c


# --- shared helpers of the UI suites (the suite passes itself where it needs get_tree, add_child or asserts) ---

static func walk(n: Node, out: Array) -> void:
	out.append(n)
	for c in n.get_children():
		walk(c, out)


static func in_scroll_h(c: Node) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer and (p as ScrollContainer).horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			return true
		p = p.get_parent()
	return false


static func frames(suite: Node, n: int = 4) -> void:
	for i in n:
		await suite.get_tree().process_frame


static func real_host(suite: GdUnitTestSuite, save_dir: String) -> Node:
	var host: Node = HostScript.new()
	host.auto_start = false
	host.paused = true
	host.save_dir = save_dir
	suite.assert_bool(host.start(SHIP, 7)).is_true()
	suite.add_child(host)
	return suite.auto_free(host)


## Applies a size from `sizes` ([viewport px, density, px per unit]) and returns the SubViewport (created on first use).
static func size_vp(suite: GdUnitTestSuite, vp: SubViewport, sizes: Dictionary, key: String) -> SubViewport:
	var cfg: Array = sizes[key]
	UiScale.set_override(cfg[1], cfg[2])
	if vp == null:
		vp = SubViewport.new()
		vp.disable_3d = true
		suite.add_child(vp)
		suite.auto_free(vp)
	vp.size = cfg[0]
	return vp


static func main_in(vp: SubViewport, host: Node) -> Control:
	var main: Control = (load("res://ui/main.tscn") as PackedScene).instantiate()
	main.host = host
	main.load_settings = false
	main.resize_delay = 0.0
	vp.add_child(main)
	return main


# Button-driven scenario suites: the scripted player only presses screen controls.
static func press(suite: GdUnitTestSuite, main: Control, name: String) -> void:
	var b := main.find_child(name, true, false)
	suite.assert_object(b).override_failure_message("no control named " + name).is_not_null()
	if b != null:
		b.pressed.emit()


static func go(suite: GdUnitTestSuite, main: Control, host: Node, tab: String) -> void:
	press(suite, main, "tab_" + tab)
	host.step_once()


static func start(suite: GdUnitTestSuite, main: Control, host: Node, id: String) -> void:
	press(suite, main, "tab_menu")
	press(suite, main, "scenario_" + id)
	host.step_once()


static func run(host: Node, ticks: int) -> void:
	for i in ticks:
		host.step_once()


static func set_slider(suite: GdUnitTestSuite, main: Control, name: String, v: float) -> void:
	var s := main.find_child(name, true, false) as PanelSlider
	suite.assert_object(s).override_failure_message("no slider " + name).is_not_null()
	if s != null:
		s.value = v
		(main._body.get_child(0) as PanelBase).flush_controls()

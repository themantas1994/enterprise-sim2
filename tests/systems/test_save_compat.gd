extends GdUnitTestSuite
## Save compatibility (ADR 0004): a real version-1 save made on main at 14bc813 migrates, current saves load,
## source notes cannot break a save, unsupported formats are told apart from corruption, and a refused save
## never replaces the running ship.

const H := preload("res://tests/systems/ship_helpers.gd")
const HostScript := preload("res://ui/sim_host.gd")
const FIX := "res://tests/fixtures/saves/"
const SAVE_DIR := "user://test_save_compat"


func after_test() -> void:
	var d := DirAccess.open(SAVE_DIR)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute(SAVE_DIR + "/" + f)
		DirAccess.remove_absolute(SAVE_DIR)


func _fixture(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FIX + name))


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


## What a current save looks like to version 1: the old header with the hash of the raw ship file.
func _as_v1(d: Dictionary, raw: Dictionary) -> Dictionary:
	var v := d.duplicate(true)
	v["version"] = 1
	v["data_hash"] = str(raw.hash())
	v.erase("ship_sig")
	return v


func _state(d: Dictionary) -> Dictionary:
	return bytes_to_var(Marshalls.base64_to_raw(d["state"]))


# --- the real older save ------------------------------------------------------------------------

func test_the_fixtures_are_real_version_1_saves_that_the_old_loader_rejected() -> void:
	for n: String in ["v1_14bc813_cruise.json", "v1_14bc813_core_breach.json"]:
		var d := _fixture(n)
		assert_int(int(d["version"])).is_equal(1)
		assert_str(str(d["data_hash"])).is_not_equal(str(ShipData.read_file(H.SHIP).hash()))   # what made the old check refuse it


func test_a_14bc813_save_loads_and_keeps_its_state() -> void:
	var d := _fixture("v1_14bc813_cruise.json")
	var rt := ShipRuntime.from_save(d)
	assert_str(ShipRuntime.load_error).is_empty()
	assert_object(rt).is_not_null()
	assert_int(rt.tick).is_equal(int(d["tick"]))
	var old_sys: Dictionary = _state(d)["systems"]
	assert_float(rt.snapshot()["ship"]["propulsion"]["warp_target"]).is_equal(old_sys["PropulsionSystem"]["warp_target"])
	var old_comps: Dictionary = bytes_to_var(Marshalls.base64_to_raw(d["sim"]["state"]))["comps"]
	var snap: Dictionary = rt.snapshot()["components"]
	for id: String in ["warp_core", "eps_trunk_a", "life_support", "impulse_main"]:
		assert_float(snap[id]["integrity"]).override_failure_message(id).is_equal(old_comps[id]["integrity"])
	# the ship file has grown since: the components it added exist, fresh
	for id: String in ["comms_medium", "impulse_main_eng_1", "spare_chamber_4"]:
		assert_bool(snap.has(id)).override_failure_message(id).is_true()
	H.run(rt, 200)
	assert_int(rt.tick).is_equal(int(d["tick"]) + 200)
	assert_bool(rt.destroyed).is_false()
	rt.dispose()


func test_a_14bc813_scenario_save_keeps_the_scenario_and_runs_on() -> void:
	var d := _fixture("v1_14bc813_core_breach.json")
	var rt := ShipRuntime.from_save(d)
	assert_object(rt).is_not_null()
	assert_str(rt.scenario.id).is_equal("core_breach")
	assert_float(rt.snapshot()["components"]["warp_core"]["integrity"]).is_equal_approx(57.0, 0.001)
	H.run(rt, 100)
	assert_int(rt.tick).is_equal(int(d["tick"]) + 100)
	rt.dispose()


func test_a_migrated_save_is_a_current_save_that_round_trips() -> void:
	var rt := ShipRuntime.from_save(_fixture("v1_14bc813_cruise.json"))
	var again := rt.save()
	assert_int(int(again["version"])).is_equal(ShipRuntime.SAVE_VERSION)
	assert_bool(again.has("data_hash")).is_false()
	var text := JSON.stringify(again)
	var twice := ShipRuntime.from_save(JSON.parse_string(text))
	assert_object(twice).is_not_null()
	assert_str(JSON.stringify(twice.save())).is_equal(text)
	rt.dispose()
	twice.dispose()


func test_the_host_loads_the_old_slot_and_swaps_the_runtime() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(SAVE_DIR + "/old.json", FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(FIX + "v1_14bc813_cruise.json"))
	f.close()
	var host: Node = auto_free(HostScript.new())
	host.auto_start = false
	host.paused = true
	host.save_dir = SAVE_DIR
	assert_bool(host.start(H.SHIP, 3)).is_true()
	assert_bool(host.load_slot("old")).override_failure_message(host.last_error).is_true()
	assert_int(int(host.snapshot["tick"])).is_equal(100)


# --- current saves ------------------------------------------------------------------------------

func test_a_current_save_loads_exactly() -> void:
	var rt := H.make(21)
	H.run(rt, 80)
	var d := _json(rt.save())
	assert_int(int(d["version"])).is_equal(ShipRuntime.SAVE_VERSION)
	var c := ShipRuntime.from_save(d)
	assert_object(c).is_not_null()
	assert_bool(c.snapshot() == rt.snapshot()).is_true()
	rt.dispose()
	c.dispose()


func test_a_version_1_save_of_the_current_ship_still_loads_exactly() -> void:
	var raw := ShipData.read_file(H.SHIP)
	var rt := ShipRuntime.create_from_data(raw, 22)
	rt.start_scenario("core_breach")
	H.run(rt, 60)
	var v1 := _as_v1(_json(rt.save()), raw)
	# a version-1 save may lack a variable that a system gained since: it starts at its default
	var st := _state(v1)
	assert_bool(st["systems"]["PropulsionSystem"].erase("throttled")).is_true()
	v1["state"] = Marshalls.raw_to_base64(var_to_bytes(st))
	var c := ShipRuntime.from_save(v1)
	assert_str(ShipRuntime.load_error).is_empty()
	assert_object(c).is_not_null()
	assert_bool(c.snapshot() == rt.snapshot()).is_true()
	rt.dispose()
	c.dispose()


## Source notes are documentation: changing them must neither refuse an old save nor a new one.
func test_editing_only_source_notes_keeps_every_save_loadable() -> void:
	var raw := ShipData.read_file(H.SHIP)
	var rt := ShipRuntime.create_from_data(raw, 23)
	H.run(rt, 30)
	var d := _json(rt.save())
	var v1 := _as_v1(d, raw)
	var noted := ShipData.read_file(H.SHIP)
	noted["systems"]["free_play"]["mean_gap"]["reason"] = "reworded"
	noted["systems"]["free_play"]["mean_gap"]["source"] = "estimate"
	assert_int(ShipData.wrappers(noted).size()).is_equal(ShipData.wrappers(raw).size())
	assert_bool(noted.hash() != raw.hash()).is_true()
	assert_object(ShipRuntime.from_save(d, noted)).is_not_null()
	assert_object(ShipRuntime.from_save(v1, noted)).is_not_null()
	assert_str(ShipRuntime.ship_sig(noted)).is_equal(ShipRuntime.ship_sig(raw))
	# a changed value is still a different ship
	noted["systems"]["free_play"]["mean_gap"]["value"] = 4321
	assert_object(ShipRuntime.from_save(d, noted)).is_null()
	assert_str(ShipRuntime.load_error).starts_with("unsupported save")
	rt.dispose()


# --- unsupported versus damaged ---------------------------------------------------------------------

func test_unsupported_formats_are_not_reported_as_damage() -> void:
	var rt := H.make(24)
	H.run(rt, 5)
	var good := _json(rt.save())
	var cases := {
		"a future version": func(d: Dictionary) -> void: d["version"] = 9,
		"another ship": func(d: Dictionary) -> void: d["ship_id"] = "NCC-0",
		"changed ship data": func(d: Dictionary) -> void: d["ship_sig"] = "0",
	}
	for k: String in cases:
		var d := good.duplicate(true)
		cases[k].call(d)
		assert_object(ShipRuntime.from_save(d)).override_failure_message(k).is_null()
		assert_str(ShipRuntime.load_error).override_failure_message(k).starts_with("unsupported save")
	# a version-1 save of a ship file this game does not know
	var raw := ShipData.read_file(H.SHIP)
	var v1 := _as_v1(good, raw)
	v1["data_hash"] = "123"
	v1["sim"]["state"] = _fixture("v1_14bc813_cruise.json")["sim"]["state"]   # a different ship inside
	v1["state"] = _fixture("v1_14bc813_cruise.json")["state"]
	assert_object(ShipRuntime.from_save(v1)).is_null()
	assert_str(ShipRuntime.load_error).starts_with("unsupported save")
	rt.dispose()


func test_corrupt_saves_are_reported_as_damage() -> void:
	var rt := H.make(25)
	H.run(rt, 5)
	var good := _json(rt.save())
	var raw := ShipData.read_file(H.SHIP)
	var old := _fixture("v1_14bc813_cruise.json")
	var cases := {
		"state block": good.duplicate(true).merged({"state": "AAAA"}, true),
		"no ship_sig": good.duplicate(true),
		"tick": good.duplicate(true).merged({"tick": -3}, true),
		"v1 state block": old.duplicate(true).merged({"state": "AAAA"}, true),
		"v1 core block": old.duplicate(true).merged({"sim": {"state": "AAAA"}}, true),
		"v1 seed": old.duplicate(true).merged({"seed": "x"}, true),
		"v1 header": old.duplicate(true).merged({"kind": 4}, true),
		"v1 current ship, damaged blob": _as_v1(good, raw).merged({"state": "AAAA"}, true),
	}
	cases["no ship_sig"].erase("ship_sig")
	for k: String in cases:
		assert_object(ShipRuntime.from_save(cases[k])).override_failure_message(k).is_null()
		assert_str(ShipRuntime.load_error).override_failure_message(k + ": " + ShipRuntime.load_error).starts_with("damaged save")
	rt.dispose()


func test_a_refused_slot_never_replaces_the_active_run() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var old := _fixture("v1_14bc813_cruise.json")
	old["state"] = "AAAA"
	var future := _fixture("v1_14bc813_cruise.json")
	future["version"] = 9
	for n: String in ["corrupt", "future"]:
		var f := FileAccess.open(SAVE_DIR + "/%s.json" % n, FileAccess.WRITE)
		f.store_string(JSON.stringify(old if n == "corrupt" else future))
		f.close()
	var f2 := FileAccess.open(SAVE_DIR + "/text.json", FileAccess.WRITE)
	f2.store_string("{not json")
	f2.close()
	var host: Node = auto_free(HostScript.new())
	host.auto_start = false
	host.paused = true
	host.save_dir = SAVE_DIR
	assert_bool(host.start(H.SHIP, 4)).is_true()
	host.step_once()
	host.step_once()
	var snap_before: Dictionary = host.snapshot
	var runtime_before: Object = host._runtime
	for n: String in ["corrupt", "future", "text"]:
		assert_bool(host.load_slot(n)).is_false()
		assert_bool(host._runtime == runtime_before).override_failure_message(n).is_true()
		assert_bool(host.snapshot == snap_before).override_failure_message(n).is_true()
	assert_bool(host.load_slot("corrupt")).is_false()
	assert_str(host.last_error).contains("damaged save")
	assert_bool(host.load_slot("future")).is_false()
	assert_str(host.last_error).contains("unsupported save")

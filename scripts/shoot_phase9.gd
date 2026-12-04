extends SceneTree
## Phase 9 screenshot driver (run by scripts/shoot_anim.sh under Xvfb, after the Phase 8 driver). It opens the real shell with a paused real
## runtime and, for every entry of every file in scripts/shots/, shows the entry's panel, publishes the base snapshot of the runtime with the
## entry's patches deep-merged over it, holds the animation phase at 0.22 and saves the viewport.
## A shots file is a RefCounted script with `static func entries() -> Array`; an entry is a Dictionary:
##   panel: panel id (required); name: state name (required); patch: Dictionary merged over the base snapshot (required);
##   prev: Dictionary merged over the base snapshot and published first, so views see a change between two snapshots (optional);
##   reduced_motion: bool (optional); degraded: bool (forces every AnimView's PerfGuard, optional).
## Output: <out>/<panel>_<name>_<size>.png, plus <...>_scrolled.png when the panel scrolls (phone size only).
## Arguments: --size=desktop|phone --out=<dir>.

const HostScript := preload("res://ui/sim_host.gd")
const SHIP := "res://ships/1701d.json"
const SHOTS_DIR := "res://scripts/shots"
const PHASE := 0.22

var _out := "docs/screens/anim"
var _size := "desktop"
var _load_failures := 0
var _only: Array = []     # --only=panel,panel: render just these panels (a quick re-shoot of a changed view)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			_size = a.trim_prefix("--size=")
		elif a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			_only = a.trim_prefix("--only=").split(",")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	for k: Variant in b:
		if a.has(k) and typeof(a[k]) == TYPE_DICTIONARY and typeof(b[k]) == TYPE_DICTIONARY:
			a[k] = _merge(a[k], b[k])
		else:
			a[k] = b[k]
	return a


func _entries() -> Array:
	var all: Array = []
	var dir := DirAccess.open(SHOTS_DIR)
	if dir == null:
		return all
	var files: Array = []
	for f in dir.get_files():
		if f.ends_with(".gd"):
			files.append(f)
	files.sort()
	for f: String in files:
		var s: Script = load("%s/%s" % [SHOTS_DIR, f])
		if s == null or not s.has_method("entries"):
			push_error("shoot_phase9: cannot load the shots file %s" % f)   # a broken shots file must fail the run, not vanish
			_load_failures += 1
			continue
		all.append_array(s.call("entries"))
	return all


func _run() -> void:
	UiSettings.isolate()
	UiScale.set_override(1.0, 1.0) if _size == "desktop" else UiScale.set_override(2.5, 1.5)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var host: Node = HostScript.new()
	host.auto_start = false
	host.paused = true
	host.save_dir = "user://shoot_saves"
	if not host.start(SHIP, 7):
		push_error("shoot_phase9: ship did not start")
		quit(1)
		return
	root.add_child(host)
	var base: Dictionary = host.snapshot.duplicate(true)
	var main: Control = (load("res://ui/main.tscn") as PackedScene).instantiate()
	main.host = host
	main.load_settings = false
	main.resize_delay = 0.0
	root.add_child(main)
	await _frames(4)
	var failures := 0
	var shots := 0
	var entries := _entries()
	failures += _load_failures
	for e: Dictionary in entries:
		var panel_id: String = e["panel"]
		if not _only.is_empty() and not _only.has(panel_id):
			continue
		main.show_panel(panel_id)
		await _frames(4)
		UiSettings.set_reduced_motion(bool(e.get("reduced_motion", false)))
		if e.has("prev"):
			var pv := _merge(base.duplicate(true), (e["prev"] as Dictionary).duplicate(true))
			host.prev = host.snapshot
			host.snapshot = pv
			host.snapshot_ready.emit(pv, host.prev)
			await _frames(2)
		var snap := _merge(base.duplicate(true), (e["patch"] as Dictionary).duplicate(true))
		host.prev = host.snapshot
		host.snapshot = snap
		host.snapshot_ready.emit(snap, host.prev)
		var panel: Node = main._node
		if panel is AnimPanel:
			(panel as AnimPanel).clock.hold = true
			(panel as AnimPanel).clock.set_phase(PHASE)
		for v: Node in panel.find_children("*", "AnimView", true, false):
			var av := v as AnimView
			av.clock.hold = true
			av.clock.set_phase(PHASE)
			av.perf.degraded = bool(e.get("degraded", false))
			av.refresh_particles()
		# the Phase 8 core view is not an AnimView: hold its clock, force its guard and redraw it from the published snapshot
		for cv: Node in panel.find_children("*", "CoreView", true, false):
			var core := cv as CoreView
			core.clock.hold = true
			core.clock.set_phase(PHASE)
			core.perf.degraded = bool(e.get("degraded", false))
			core.apply(snap)
		await _frames(4)
		# a view that sits below the fold of a long panel is scrolled into view, so the picture shows it
		var scroll_to: Array = panel.find_children("*", "AnimView", true, false) + panel.find_children("*", "CoreView", true, false)
		for v: Node in scroll_to:
			var up: Node = v.get_parent()
			while up != null and not (up is ScrollContainer):
				up = up.get_parent()
			if up is ScrollContainer:
				(up as ScrollContainer).ensure_control_visible(v as Control)
		await _frames(3)
		var path := "%s/%s_%s_%s.png" % [_out, panel_id, e["name"], _size]
		failures += _save(path)
		shots += 1
		var sc: Variant = panel.get("_scroll")
		if _size == "phone" and sc is ScrollContainer:
			(sc as ScrollContainer).scroll_vertical = 100000
			await _frames(3)
			failures += _save("%s/%s_%s_%s_scrolled.png" % [_out, panel_id, e["name"], _size])
			(sc as ScrollContainer).scroll_vertical = 0
	UiSettings.set_reduced_motion(false)
	print("shoot_phase9: %d states, %d failures" % [shots, failures])
	quit(1 if failures > 0 else 0)


func _save(path: String) -> int:
	if root.get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("shoot_phase9: cannot save " + path)
		return 1
	return 0

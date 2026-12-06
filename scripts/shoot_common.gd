extends RefCounted
## Shared by shoot_anim.gd and shoot_phase9.gd: argument parsing (--size=, --out=, --only=), frame waits, PNG save, snapshot merge.


## {size, out, only} from the user arguments after `--`.
static func parse_args(default_out: String) -> Dictionary:
	var r := {"size": "desktop", "out": default_out, "only": []}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			r["size"] = a.trim_prefix("--size=")
		elif a.begins_with("--out="):
			r["out"] = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			r["only"] = Array(a.trim_prefix("--only=").split(","))
	return r


static func frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame


## Saves the viewport as a PNG; 0 on success, 1 on failure (counted by the callers).
static func save(tree: SceneTree, who: String, path: String) -> int:
	if tree.root.get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("%s: cannot save %s" % [who, path])
		return 1
	return 0


static func merge(a: Dictionary, b: Dictionary) -> Dictionary:
	for k: Variant in b:
		if a.has(k) and typeof(a[k]) == TYPE_DICTIONARY and typeof(b[k]) == TYPE_DICTIONARY:
			a[k] = merge(a[k], b[k])
		else:
			a[k] = b[k]
	return a

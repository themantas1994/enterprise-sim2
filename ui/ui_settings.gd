class_name UiSettings
extends RefCounted
## Player options, kept in `user://settings.cfg` (ConfigFile, section "ui"). UI side only: never part of a save.
## Keys: master_volume 0..1, muted, reduced_motion, alert_shapes, text_scale 0.8..1.6. A missing or corrupt
## file, a missing key or a value of the wrong type falls back to the default of that key.
## Setters clamp, emit `bus.changed(key)` and persist to `path` unless `persist` is false.

const SECTION := "ui"
const DEFAULT_PATH := "user://settings.cfg"
const TEXT_SCALE_MIN := 0.8
const TEXT_SCALE_MAX := 1.6
const DEFAULTS := {"master_volume": 0.7, "muted": false, "reduced_motion": false, "alert_shapes": true, "text_scale": 1.0, "lock_landscape": false}


## Change notifications (static classes cannot own signals).
class Bus extends RefCounted:
	signal changed(key: String)


static var bus := Bus.new()
static var path := DEFAULT_PATH
static var persist := true
static var master_volume: float = DEFAULTS["master_volume"]
static var muted: bool = DEFAULTS["muted"]
static var reduced_motion: bool = DEFAULTS["reduced_motion"]
static var alert_shapes: bool = DEFAULTS["alert_shapes"]
static var text_scale: float = DEFAULTS["text_scale"]
static var lock_landscape: bool = DEFAULTS["lock_landscape"]


static func reset_defaults() -> void:
	master_volume = DEFAULTS["master_volume"]
	muted = DEFAULTS["muted"]
	reduced_motion = DEFAULTS["reduced_motion"]
	alert_shapes = DEFAULTS["alert_shapes"]
	text_scale = DEFAULTS["text_scale"]
	lock_landscape = DEFAULTS["lock_landscape"]


## Tests: defaults, a private file, no persistence unless a path is given.
static func isolate(test_path: String = "") -> void:
	reset_defaults()
	path = test_path if test_path != "" else DEFAULT_PATH
	persist = test_path != ""


static func clamp_scale(v: float) -> float:
	return clampf(v, TEXT_SCALE_MIN, TEXT_SCALE_MAX)


## Loads `path`. Returns false (and leaves the defaults) when the file is missing or corrupt.
static func load_file() -> bool:
	reset_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	var v: Variant = cfg.get_value(SECTION, "master_volume", null)
	if (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT) and is_finite(float(v)):
		master_volume = clampf(float(v), 0.0, 1.0)
	v = cfg.get_value(SECTION, "muted", null)
	if typeof(v) == TYPE_BOOL:
		muted = v
	v = cfg.get_value(SECTION, "reduced_motion", null)
	if typeof(v) == TYPE_BOOL:
		reduced_motion = v
	v = cfg.get_value(SECTION, "alert_shapes", null)
	if typeof(v) == TYPE_BOOL:
		alert_shapes = v
	v = cfg.get_value(SECTION, "lock_landscape", null)
	if typeof(v) == TYPE_BOOL:
		lock_landscape = v
	v = cfg.get_value(SECTION, "text_scale", null)
	if (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT) and is_finite(float(v)):
		text_scale = clamp_scale(float(v))
	return true


## Writes the file through a temporary file and a rename.
static func save_file() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION, "master_volume", master_volume)
	cfg.set_value(SECTION, "muted", muted)
	cfg.set_value(SECTION, "reduced_motion", reduced_motion)
	cfg.set_value(SECTION, "alert_shapes", alert_shapes)
	cfg.set_value(SECTION, "text_scale", text_scale)
	cfg.set_value(SECTION, "lock_landscape", lock_landscape)
	var tmp := path + ".tmp"
	if cfg.save(tmp) != OK:
		return false
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
		err = DirAccess.rename_absolute(tmp, path)
	return err == OK


static func _changed(key: String) -> void:
	if persist:
		save_file()
	bus.changed.emit(key)


## `save` false applies the volume live without writing the file (a slider drag; the caller saves when it is let go).
static func set_master_volume(v: float, save: bool = true) -> void:
	master_volume = clampf(v, 0.0, 1.0)
	if save:
		_changed("master_volume")
	else:
		bus.changed.emit("master_volume")


static func set_muted(v: bool) -> void:
	muted = v
	_changed("muted")


static func set_reduced_motion(v: bool) -> void:
	reduced_motion = v
	_changed("reduced_motion")


static func set_alert_shapes(v: bool) -> void:
	alert_shapes = v
	_changed("alert_shapes")


static func set_text_scale(v: float) -> void:
	text_scale = clamp_scale(v)
	_changed("text_scale")


static func set_lock_landscape(v: bool) -> void:
	lock_landscape = v
	apply_orientation()
	_changed("lock_landscape")


## Screen orientation wanted: landscape only when locked, otherwise follow the sensor (rotation).
static func orientation_mode(lock: bool) -> int:
	return DisplayServer.SCREEN_LANDSCAPE if lock else DisplayServer.SCREEN_SENSOR


## Applies the orientation option on Android only (`feature` is the OS feature that must be present).
## Returns the mode wanted; DisplayServer is called only where the platform has the feature.
static func apply_orientation(feature: String = "android") -> int:
	var mode := orientation_mode(lock_landscape)
	if OS.has_feature(feature):
		DisplayServer.screen_set_orientation(mode)
	return mode

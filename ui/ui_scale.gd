class_name UiScale
extends RefCounted
## Density-independent sizes. One dp is 1/160 inch (ENG-ANDROID-001 targets are 48 dp). The project uses the
## canvas_items stretch mode with aspect expand (ENG-GODOT-012), so layout units are not screen pixels:
## one unit is `px_per_unit()` pixels. dp(x) returns layout units for x dp.
## Density comes from DisplayServer.screen_get_dpi (ENG-GODOT-013), never below 1.0 so a desktop window is
## laid out at 1 dp = 1 unit. Tests set an override for the two target sizes.

const MIN_TOUCH_DP := 48.0

static var _density_override := -1.0
static var _ppu_override := -1.0
## Cached density and px_per_unit (-1 = not computed); `invalidate()` drops them when the window may have changed.
static var _density_cache := -1.0
static var _ppu_cache := -1.0


static func set_override(density_value: float, px_per_unit_value: float) -> void:
	_density_override = density_value
	_ppu_override = px_per_unit_value
	invalidate()


static func clear_override() -> void:
	_density_override = -1.0
	_ppu_override = -1.0
	invalidate()
	view_w_dp = 0.0
	compact = false


static func invalidate() -> void:
	_density_cache = -1.0
	_ppu_cache = -1.0


static func density() -> float:
	if _density_override > 0.0:
		return _density_override
	if _density_cache < 0.0:
		_density_cache = maxf(1.0, float(DisplayServer.screen_get_dpi()) / 160.0)
	return _density_cache


## Screen pixels per layout unit of the root viewport (1.0 when no stretch scaling applies).
static func px_per_unit() -> float:
	if _ppu_override > 0.0:
		return _ppu_override
	if _ppu_cache > 0.0:
		return _ppu_cache
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var root: Window = (loop as SceneTree).root
		var vis := root.get_visible_rect().size
		if vis.x > 0.0 and root.size.x > 0:
			_ppu_cache = maxf(0.1, float(root.size.x) / vis.x)
			return _ppu_cache
	return 1.0


static func dp(value: float) -> float:
	return value * density() / px_per_unit()


static func touch_min() -> float:
	return dp(MIN_TOUCH_DP)


## Width of the window in dp, set by the main shell on every rebuild (0 = unknown, no limit on the text size).
static var view_w_dp := 0.0
## Narrowest window (dp) that gets the whole text size range: below it the size is capped in proportion, so a
## row of label, bar and value still fits (1.6 needs about 530 dp; a 432 dp portrait phone gets 1.3).
const FULL_TEXT_DP := 330.0
## True on a short window (under 520 dp tall, a phone held sideways): the header shrinks to the alert banner
## and one row of tabs, and frame title bars keep their normal height, so the panel gets most of the screen.
static var compact := false
const COMPACT_H_DP := 520.0


## The text size in effect: the option, capped on a narrow window.
static func text_factor() -> float:
	var f := UiSettings.text_scale
	if view_w_dp > 0.0:
		f = minf(f, maxf(1.0, view_w_dp / FULL_TEXT_DP))
	return f


## Font size in layout units: dp(value) times the text size in effect.
static func fs(value: float) -> float:
	return dp(value) * text_factor()


## Height of one text row (readout, gauge, slider label line): 32 dp, taller when the text size option grows.
static func row_h() -> float:
	return maxf(dp(32.0), fs(18.0) * 1.45)


## True when the node's viewport is taller than wide (a phone held upright).
static func is_portrait(node: Node) -> bool:
	var vp := node.get_viewport() if node != null and node.is_inside_tree() else null
	if vp == null:
		return false
	var r := vp.get_visible_rect().size
	return r.y > r.x


## Layout in one column: a tall window, or a narrow one (under 1000 dp) with a larger text size.
static func is_stacked(node: Node) -> bool:
	if is_portrait(node):
		return true
	if text_factor() <= 1.2 or node == null or not node.is_inside_tree():
		return false
	return node.get_viewport().get_visible_rect().size.x / dp(1.0) < 1000.0

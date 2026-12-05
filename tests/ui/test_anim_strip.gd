extends GdUnitTestSuite
## Phase 9 L0: AnimStrip, the collapsible holder of an AnimView in an existing panel.

const SET_PATH := "user://test_anim_strip_settings.cfg"


func before_test() -> void:
	UiSettings.isolate(SET_PATH)


func after_test() -> void:
	UiSettings.isolate()
	DirAccess.remove_absolute(SET_PATH)
	DirAccess.remove_absolute(SET_PATH + ".tmp")


func _strip(owner_control: Control = null) -> AnimStrip:
	var s: AnimStrip = auto_free(AnimStrip.new())
	var o: Control = owner_control if owner_control != null else auto_free(Control.new())
	add_child(o)
	s.setup(TngKit.new(), "demo", "DEMO VIEW", AnimView.new(), o, null)
	add_child(s)
	return s


func test_strip_builds_a_compact_view_and_a_toggle() -> void:
	var s := _strip()
	assert_bool(s.view.compact).is_true()
	assert_str(str(s.view.name)).is_equal("demo")
	assert_str(str(s.toggle.name)).is_equal("demo_toggle")
	assert_bool(s.view.custom_minimum_size.y > 0.0).is_true()


func test_toggle_hides_the_view_and_the_choice_is_saved() -> void:
	var s := _strip()
	s.set_open(true)
	assert_dict(s.state()).is_empty()   # nothing saved until the player chooses
	s.toggle.pressed.emit()
	assert_bool(s.view.visible).is_false()
	assert_dict(s.state()).is_equal({"demo_open": false})
	var t := _strip()
	t.restore(s.state())
	assert_bool(t.view.visible).is_false()
	assert_bool(t.user_set).is_true()


func test_restore_ignores_unrelated_keys() -> void:
	var s := _strip()
	var was := s.open
	s.restore({"other_open": not was})
	assert_bool(s.open).is_equal(was)
	assert_bool(s.user_set).is_false()

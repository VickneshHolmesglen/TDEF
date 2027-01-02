extends GdUnitTestSuite

## UiAudioBinder unit tests (UI audio cues spec §3-§5).

var played: Array[StringName] = []
var _binder: UiAudioBinder
## Buttons already hooked when the binder was set up (the runner tree may not be empty): assert deltas.
var _baseline: int = 0


func before_test() -> void:
	played.clear()
	# The live autoload dispatcher owns a real binder that would hook test buttons first (hook flag is
	# per-button); detach it for the duration of each test so this binder is the only one under test.
	# NOTE: an interrupted run (crash / abort between here and after_test) leaves the live binder freed;
	# after_test recreates it, and the dispatcher recreates it on its next _ready otherwise.
	if GAudioSystem != null and GAudioSystem.cue_dispatcher != null:
		var live: Node = GAudioSystem.cue_dispatcher.get_node_or_null("UiAudioBinder")
		if live != null:
			live.free()


func after_test() -> void:
	if _binder != null and is_instance_valid(_binder):
		_binder.free()
	_binder = null
	if GAudioSystem != null and GAudioSystem.cue_dispatcher != null:
		GAudioSystem.cue_dispatcher._create_ui_binder()


func _record(cue: StringName) -> void:
	played.append(cue)


func _make_binder() -> UiAudioBinder:
	_binder = UiAudioBinder.new()
	add_child(_binder)
	_binder.setup(_record, get_tree())
	_baseline = _binder.hooked_count()
	return _binder


func _button(kind: Variant = null) -> Button:
	var b: Button = Button.new()
	if kind != null:
		b.set_meta(UiAudioBinder.META_KEY, kind)
	return b


func _mouse(button_index: MouseButton, pressed: bool) -> InputEventMouseButton:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.button_index = button_index
	e.pressed = pressed
	return e


func test_cue_for_mapping() -> void:
	assert_str(String(UiAudioBinder.cue_for(&"confirm"))).is_equal("ui_confirm")
	assert_str(String(UiAudioBinder.cue_for(&"cancel"))).is_equal("ui_cancel")
	assert_str(String(UiAudioBinder.cue_for(&"none"))).is_equal("")
	assert_str(String(UiAudioBinder.cue_for(null))).is_equal("ui_click")
	assert_str(String(UiAudioBinder.cue_for(&"bogus"))).is_equal("ui_click")


func test_button_added_after_setup_is_hooked() -> void:
	_make_binder()
	var b: Button = auto_free(_button())
	add_child(b)
	assert_int(_binder.hooked_count()).is_equal(_baseline + 1)
	b.pressed.emit()
	assert_array(played).is_equal([&"ui_click"])


func test_button_existing_before_setup_is_hooked() -> void:
	var b: Button = auto_free(_button())
	add_child(b)
	_make_binder()
	assert_bool(b.has_meta(&"_ui_audio_hooked")).is_true()
	b.pressed.emit()
	assert_array(played).is_equal([&"ui_click"])


func test_meta_kinds() -> void:
	_make_binder()
	var c: Button = auto_free(_button(&"confirm"))
	var x: Button = auto_free(_button(&"cancel"))
	var n: Button = auto_free(_button(&"none"))
	add_child(c)
	add_child(x)
	add_child(n)
	c.pressed.emit()
	x.pressed.emit()
	n.pressed.emit()
	assert_array(played).is_equal([&"ui_confirm", &"ui_cancel"])


func test_disabled_left_press_denies_once() -> void:
	_make_binder()
	var b: Button = auto_free(_button())
	add_child(b)
	b.disabled = true
	_binder._on_gui_input(_mouse(MOUSE_BUTTON_LEFT, true), b)
	assert_array(played).is_equal([&"ui_denied"])


func test_disabled_accept_key_denies_once_and_ignores_repeats() -> void:
	_make_binder()
	var b: Button = auto_free(_button())
	add_child(b)
	b.disabled = true
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	_binder._on_gui_input(key, b)
	key.echo = true
	_binder._on_gui_input(key, b)
	assert_array(played).is_equal([&"ui_denied"])


func test_enabled_no_denial() -> void:
	_make_binder()
	var b: Button = auto_free(_button())
	add_child(b)
	_binder._on_gui_input(_mouse(MOUSE_BUTTON_LEFT, true), b)
	assert_array(played).is_empty()


func test_disabled_right_click_and_release_no_denial() -> void:
	_make_binder()
	var b: Button = auto_free(_button())
	add_child(b)
	b.disabled = true
	_binder._on_gui_input(_mouse(MOUSE_BUTTON_RIGHT, true), b)
	_binder._on_gui_input(_mouse(MOUSE_BUTTON_LEFT, false), b)
	assert_array(played).is_empty()


func test_double_hook_is_idempotent() -> void:
	_make_binder()
	var b: Button = auto_free(_button())
	add_child(b)
	var before: int = _binder.hooked_count()
	_binder._hook(b)
	assert_int(_binder.hooked_count()).is_equal(before)
	b.pressed.emit()
	assert_int(played.size()).is_equal(1)


func test_freed_binder_stops_playing_without_errors() -> void:
	_make_binder()
	var b: Button = auto_free(_button())
	add_child(b)
	_binder.free()
	b.pressed.emit()
	b.gui_input.emit(_mouse(MOUSE_BUTTON_LEFT, true))
	assert_array(played).is_empty()
	assert_bool(b.has_meta(&"_ui_audio_hooked")).is_false()


func test_readd_after_exit_rehooks() -> void:
	_make_binder()
	var b: Button = auto_free(_button())
	add_child(b)
	remove_child(_binder)
	b.pressed.emit()
	assert_array(played).is_empty()
	# Re-adding and re-setup rehooks (hooked flag cleared on exit).
	add_child(_binder)
	_binder.setup(_record, get_tree())
	b.pressed.emit()
	assert_array(played).is_equal([&"ui_click"])


func test_freed_button_then_new_buttons_is_safe() -> void:
	_make_binder()
	var b: Button = _button()
	add_child(b)
	b.free()
	var b2: Button = auto_free(_button())
	add_child(b2)
	b2.pressed.emit()
	assert_array(played).is_equal([&"ui_click"])


func test_checkbox_and_texturebutton_hooked() -> void:
	_make_binder()
	var cb: CheckBox = auto_free(CheckBox.new())
	var tb: TextureButton = auto_free(TextureButton.new())
	add_child(cb)
	add_child(tb)
	cb.pressed.emit()
	tb.pressed.emit()
	assert_array(played).is_equal([&"ui_click", &"ui_click"])


func test_real_gui_input_connection_denies_once() -> void:
	_make_binder()
	var b: Button = auto_free(_button())
	add_child(b)
	b.disabled = true
	b.gui_input.emit(_mouse(MOUSE_BUTTON_LEFT, true))
	assert_array(played).is_equal([&"ui_denied"])
	played.clear()
	_binder._hook(b)
	b.gui_input.emit(_mouse(MOUSE_BUTTON_LEFT, true))
	assert_array(played).is_equal([&"ui_denied"])


func test_prune_drops_freed_buttons() -> void:
	_make_binder()
	var live: Button = auto_free(_button())
	add_child(live)
	var doomed: Array[Button] = []
	for i in 100:
		var b: Button = _button()
		add_child(b)
		doomed.append(b)
	for b: Button in doomed:
		b.free()
	_binder._prune()
	assert_int(_binder.hooked_count()).is_equal(_baseline + 1)


func test_hook_growth_is_bounded_automatically() -> void:
	_make_binder()
	for i in 300:
		var b: Button = _button()
		add_child(b)
		b.free()
	assert_int(_binder.hooked_count()).is_less_equal(_baseline + UiAudioBinder.PRUNE_INTERVAL + 1)


func test_binder_freed_outside_tree_cleans_up() -> void:
	var b: Button = auto_free(_button())
	add_child(b)
	_binder = UiAudioBinder.new()
	_binder.setup(_record, get_tree())
	assert_bool(b.has_meta(&"_ui_audio_hooked")).is_true()
	_binder.free()
	assert_bool(b.has_meta(&"_ui_audio_hooked")).is_false()
	b.pressed.emit()
	assert_array(played).is_empty()


func test_accept_dialog_buttons_existing_before_setup_are_hooked() -> void:
	var dialog: ConfirmationDialog = auto_free(ConfirmationDialog.new())
	add_child(dialog)
	_make_binder()
	assert_bool(dialog.get_ok_button().has_meta(&"_ui_audio_hooked")).is_true()
	assert_bool(dialog.get_cancel_button().has_meta(&"_ui_audio_hooked")).is_true()
	dialog.get_ok_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)
	dialog.get_cancel_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	dialog.get_ok_button().pressed.emit()
	dialog.get_cancel_button().pressed.emit()
	assert_array(played).is_equal([&"ui_cancel"])


# -- hover tick ----------------------------------------------------------------------------------

func _pair() -> Array[Button]:
	var pair: Array[Button] = [auto_free(_button()), auto_free(_button())]
	for b: Button in pair:
		add_child(b)
	return pair


## What a real window sends as the pointer moves onto a button: the entry, then the motion.
func _move_onto(button: Button) -> void:
	button.mouse_entered.emit()
	_move_over(button)


func _move_over(button: Button, relative: Vector2 = Vector2(5.0, 0.0)) -> void:
	var e: InputEventMouseMotion = InputEventMouseMotion.new()
	e.relative = relative
	button.gui_input.emit(e)


func _key(keycode: Key) -> InputEventKey:
	var e: InputEventKey = InputEventKey.new()
	e.keycode = keycode
	e.pressed = true
	return e


func _forget_last_cue() -> void:
	_binder._last_cue_msec = Time.get_ticks_msec() - UiAudioBinder.HOVER_MIN_GAP_MSEC


func test_pointer_moving_onto_a_button_ticks_once() -> void:
	_make_binder()
	var pair: Array[Button] = _pair()
	_move_onto(pair[0])
	assert_array(played).is_equal([&"ui_hover"])
	_forget_last_cue()
	_move_over(pair[0])
	assert_array(played).is_equal([&"ui_hover"])
	_move_onto(pair[1])
	assert_array(played).is_equal([&"ui_hover", &"ui_hover"])


func test_fast_sweep_and_click_leave_no_extra_ticks() -> void:
	_make_binder()
	var pair: Array[Button] = _pair()
	_move_onto(pair[0])
	_move_onto(pair[1])
	assert_array(played).is_equal([&"ui_hover"])
	pair[1].pressed.emit()
	_move_onto(pair[0])
	assert_array(played).is_equal([&"ui_hover", &"ui_click"])


func test_button_arriving_under_a_resting_pointer_is_silent() -> void:
	_make_binder()
	var pair: Array[Button] = _pair()
	pair[0].mouse_entered.emit()
	# process_frame fires just before the frame counter moves on, so wait for two of them.
	await get_tree().process_frame
	await get_tree().process_frame
	_move_over(pair[0])
	assert_array(played).is_empty()
	pair[1].mouse_entered.emit()
	_move_over(pair[1], Vector2.ZERO)
	assert_array(played).is_empty()


func test_disabled_button_has_no_hover_tick() -> void:
	_make_binder()
	var pair: Array[Button] = _pair()
	pair[0].disabled = true
	_move_onto(pair[0])
	assert_array(played).is_empty()


func test_button_with_its_own_press_sound_still_ticks() -> void:
	_make_binder()
	var pair: Array[Button] = _pair()
	pair[0].set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)
	_move_onto(pair[0])
	assert_array(played).is_equal([&"ui_hover"])


func test_focus_ticks_when_moved_by_key_but_not_by_code() -> void:
	_make_binder()
	var pair: Array[Button] = _pair()
	pair[0].grab_focus()
	assert_array(played).is_empty()
	pair[0].gui_input.emit(_key(KEY_RIGHT))
	pair[1].grab_focus()
	assert_array(played).is_equal([&"ui_hover"])


func test_focus_moved_from_a_slider_ticks() -> void:
	# The key reaches the slider, not the button, and is seen through the tree-wide input pass.
	_make_binder()
	var pair: Array[Button] = _pair()
	_binder._input(_key(KEY_TAB))
	pair[0].grab_focus()
	assert_array(played).is_equal([&"ui_hover"])


func test_a_slider_ticks_only_while_it_can_be_moved() -> void:
	_make_binder()
	var slider: HSlider = auto_free(HSlider.new())
	add_child(slider)
	_binder._input(_key(KEY_TAB))
	slider.focus_entered.emit()
	assert_array(played).is_equal([&"ui_hover"])
	_forget_last_cue()
	slider.editable = false
	slider.focus_entered.emit()
	slider.gui_input.emit(_mouse(MOUSE_BUTTON_LEFT, true))
	assert_array(played).is_equal([&"ui_hover"])

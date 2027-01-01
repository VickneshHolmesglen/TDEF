## Unit tests for ButtonFeedbackBinder (2026-10-05 UI polish pass): every Button gets a hover/focus
## scale-up and a press punch, with an opt-out meta and ReduceMotion respected.
extends GdUnitTestSuite

var _binder: ButtonFeedbackBinder
var _host: Control
var _had_setting: bool
var _original: Variant


func before_test() -> void:
	_had_setting = ProjectSettings.has_setting(ReduceMotion.SETTING_KEY)
	_original = ProjectSettings.get_setting(ReduceMotion.SETTING_KEY) if _had_setting else null
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)
	_host = Control.new()
	add_child(_host)
	_binder = ButtonFeedbackBinder.new()
	add_child(_binder)
	_binder.setup(get_tree())


func after_test() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, _original if _had_setting else null)
	_binder.free()
	_host.free()


func _button() -> Button:
	var button := Button.new()
	button.size = Vector2(100, 40)
	_host.add_child(button)
	return button


func test_button_feedback_new_button_is_hooked_on_entering_the_tree() -> void:
	var button: Button = _button()
	assert_bool(button.has_meta(&"_ui_feedback_hooked")).is_true()


func test_button_feedback_focus_scales_the_button_up_around_its_center() -> void:
	var button: Button = _button()
	button.focus_mode = Control.FOCUS_ALL

	button.grab_focus()
	await await_millis(200)

	assert_vector(button.scale).is_equal_approx(Vector2.ONE * ButtonFeedbackBinder.HOVER_SCALE, Vector2(0.001, 0.001))
	assert_vector(button.pivot_offset).is_equal(Vector2(50, 20))


func test_button_feedback_press_punches_below_rest_scale() -> void:
	var button: Button = _button()

	button.button_down.emit()
	await await_millis(120)

	assert_float(button.scale.x).is_less(1.0)


func test_button_feedback_opted_out_button_never_scales() -> void:
	var button: Button = _button()
	button.set_meta(ButtonFeedbackBinder.META_KEY, ButtonFeedbackBinder.KIND_NONE)

	button.button_down.emit()
	await await_millis(120)

	assert_vector(button.scale).is_equal(Vector2.ONE)


func test_button_feedback_reduce_motion_disables_scaling() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	var button: Button = _button()

	button.button_down.emit()
	await await_millis(120)

	assert_vector(button.scale).is_equal(Vector2.ONE)


func test_button_feedback_disabled_button_never_scales() -> void:
	var button: Button = _button()
	button.disabled = true

	button.button_down.emit()
	await await_millis(120)

	assert_vector(button.scale).is_equal(Vector2.ONE)


func test_button_feedback_wide_button_growth_is_capped_in_pixels() -> void:
	var wide: Vector2 = ButtonFeedbackBinder.rest_scale(true, Vector2(1900, 40))
	var small: Vector2 = ButtonFeedbackBinder.rest_scale(true, Vector2(100, 40))

	assert_float(wide.x * 1900.0 - 1900.0).is_less_equal(ButtonFeedbackBinder.MAX_HOVER_GROWTH_PX + 0.01)
	assert_float(small.x).is_equal_approx(ButtonFeedbackBinder.HOVER_SCALE, 0.0001)


func test_button_feedback_wide_button_press_shrink_is_capped_in_pixels() -> void:
	var wide: Vector2 = ButtonFeedbackBinder.press_scale(Vector2(1900, 40))

	assert_float(1900.0 - wide.x * 1900.0).is_less_equal(ButtonFeedbackBinder.MAX_PRESS_SHRINK_PX + 0.01)


## Runs `seconds` of real time and returns the smallest and largest scale the button showed.
func _watch_scale(button: Button, seconds: float) -> Vector2:
	var seen := Vector2(button.scale.x, button.scale.x)
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		seen = Vector2(minf(seen.x, button.scale.x), maxf(seen.y, button.scale.x))
	return seen


## Counts as pointed at: focused, with the keyboard or gamepad in use.
func _focused_button() -> Button:
	var button: Button = _button()
	button.focus_mode = Control.FOCUS_ALL
	button.grab_focus()
	return button


func _left_click() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	return click


func test_button_feedback_instant_tap_still_dips_then_bounces_and_settles() -> void:
	var button: Button = _focused_button()

	button.button_down.emit()
	button.button_up.emit()
	var seen: Vector2 = await _watch_scale(button, 0.6)

	assert_float(seen.x).is_less(1.0)
	assert_float(seen.y).is_greater(ButtonFeedbackBinder.HOVER_SCALE)
	assert_float(button.scale.x).is_equal_approx(ButtonFeedbackBinder.HOVER_SCALE, 0.001)


func test_button_feedback_release_away_from_the_button_does_not_bounce() -> void:
	var button: Button = _button()

	button.button_down.emit()
	await await_millis(80)
	button.button_up.emit()
	var seen: Vector2 = await _watch_scale(button, 0.4)

	assert_float(seen.y).is_less_equal(1.001)
	assert_float(button.scale.x).is_equal_approx(1.0, 0.001)


func test_button_feedback_finishes_while_paused_and_in_slow_motion() -> void:
	var button: Button = _focused_button()
	Engine.time_scale = 0.05
	get_tree().paused = true

	button.button_down.emit()
	button.button_up.emit()
	var end: int = Time.get_ticks_msec() + 600
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
	get_tree().paused = false
	Engine.time_scale = 1.0

	assert_float(button.scale.x).is_equal_approx(ButtonFeedbackBinder.HOVER_SCALE, 0.001)


func test_button_feedback_blocked_click_shakes_and_comes_to_rest() -> void:
	var button: Button = _button()
	button.disabled = true

	button.gui_input.emit(_left_click())
	await await_millis(30)
	var turned: float = absf(button.rotation)
	await await_millis(400)

	assert_float(turned).is_greater(0.0)
	assert_float(button.rotation).is_equal_approx(0.0, 0.0001)
	assert_vector(button.scale).is_equal(Vector2.ONE)


func test_button_feedback_blocked_click_stays_still_when_opted_out_or_reduced() -> void:
	var opted_out: Button = _button()
	opted_out.disabled = true
	opted_out.set_meta(ButtonFeedbackBinder.META_KEY, ButtonFeedbackBinder.KIND_NONE)
	opted_out.gui_input.emit(_left_click())
	var reduced: Button = _button()
	reduced.disabled = true
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	reduced.gui_input.emit(_left_click())
	await await_millis(30)

	assert_float(opted_out.rotation).is_equal(0.0)
	assert_float(reduced.rotation).is_equal(0.0)


func test_button_feedback_pop_swells_and_returns_to_rest() -> void:
	var button: Button = _button()

	ButtonFeedbackBinder.pop(button, 1.2, 0.2)
	var seen: Vector2 = await _watch_scale(button, 0.4)

	assert_float(seen.y).is_greater(1.05)
	assert_float(button.scale.x).is_equal_approx(1.0, 0.001)


func test_button_feedback_wide_button_bounce_and_shake_are_capped_in_pixels() -> void:
	var size := Vector2(1900, 40)

	assert_float(ButtonFeedbackBinder.bounce_scale(size).x * 1900.0 - 1900.0).is_less_equal(ButtonFeedbackBinder.MAX_BOUNCE_GROWTH_PX + 0.01)
	assert_float(ButtonFeedbackBinder.shake_angle(size) * 950.0).is_less_equal(ButtonFeedbackBinder.MAX_SHAKE_PX + 0.01)

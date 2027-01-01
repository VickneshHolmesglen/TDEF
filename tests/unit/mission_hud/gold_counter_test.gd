extends GdUnitTestSuite

## GoldCounter: income rolls up with a hopping coin, spending shows at once.

var _row: HBoxContainer
var _icon: TextureRect
var _label: Label
var _counter: GoldCounter


func before_test() -> void:
	_row = auto_free(HBoxContainer.new())
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(24.0, 24.0)
	_label = Label.new()
	_row.add_child(_icon)
	_row.add_child(_label)
	add_child(_row)
	_counter = GoldCounter.new()
	_counter.bind(_label, _icon)
	_label.add_child(_counter)


func after_test() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)


func test_income_rolls_up_and_ends_on_the_exact_balance() -> void:
	_counter.show_balance(100)
	assert_str(_label.text).is_equal("0")
	_counter.progress = 0.3
	assert_int(int(_label.text)).is_between(1, 99)
	_counter.progress = 1.0
	assert_str(_label.text).is_equal("100")
	assert_vector(_icon.scale).is_equal(Vector2.ONE)


func test_spending_shows_at_once_even_in_the_middle_of_a_roll() -> void:
	_counter.show_balance(100)
	_counter.progress = 0.2
	_counter.show_balance(60)
	assert_str(_label.text).is_equal("60")
	assert_vector(_icon.scale).is_equal(Vector2.ONE)


func test_income_during_a_roll_goes_on_from_the_number_on_show() -> void:
	_counter.show_balance(100)
	_counter.progress = 0.3
	var shown: String = _label.text
	_counter.show_balance(150)
	assert_str(_label.text).is_equal(shown)
	_counter.progress = 1.0
	assert_str(_label.text).is_equal("150")


func test_the_hop_survives_the_row_being_laid_out_again() -> void:
	await get_tree().process_frame
	var home: Vector2 = _icon.position
	_counter.show_balance(100)
	_counter._tween.kill()
	_counter.progress = 0.25
	assert_float(_icon.position.y).is_less(home.y)
	_row.notification(Container.NOTIFICATION_SORT_CHILDREN)
	_row.sort_children.emit()
	assert_float(_icon.scale.x).is_greater(1.2)
	_counter.progress = 1.0
	assert_vector(_icon.position).is_equal(home)


func test_reduce_motion_shows_income_at_once() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	_counter.show_balance(100)
	assert_str(_label.text).is_equal("100")
	assert_vector(_icon.scale).is_equal(Vector2.ONE)


func test_the_roll_finishes_while_the_game_is_paused() -> void:
	get_tree().paused = true
	_counter.show_balance(100)
	await get_tree().create_timer(GoldCounter.ROLL_SECONDS + 0.2, true, false, true).timeout
	get_tree().paused = false
	assert_str(_label.text).is_equal("100")

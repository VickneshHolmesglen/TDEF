extends GdUnitTestSuite

## The HUD's four skill tiles (GDD hero.md Rule 12a): they show the equipped
## skill, cast it on a click, and the keys and gamepad buttons map to them.

var _hud: Node
var _asked: Array[int] = []


func before_test() -> void:
	_hud = MissionHudTestHelper.build_hud()
	add_child(_hud)
	_asked.clear()
	GEventBus.hero_skill_cast_requested.connect(_on_asked)


func after_test() -> void:
	GEventBus.hero_skill_cast_requested.disconnect(_on_asked)
	_hud.queue_free()


func _on_asked(slot: int) -> void:
	_asked.append(slot)


func test_a_tile_shows_its_skill_and_empties_again() -> void:
	GEventBus.active_skill_equipped.emit(2, "phys_cleave")
	assert_object(_hud._skill_slot_art[2].texture).is_not_null()
	assert_str(_hud._skill_slot_tiles[2].tooltip_text).contains("Cleave")
	GEventBus.active_skill_equipped.emit(2, "")
	assert_object(_hud._skill_slot_art[2].texture).is_null()


func test_a_left_click_on_a_tile_asks_for_its_skill() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_hud._skill_slot_tiles[1].gui_input.emit(click)
	assert_array(_asked).is_equal([1])


func test_keys_1_to_4_and_the_gamepad_map_to_the_slots() -> void:
	var scene: GDScript = load("res://src/scenes/mission_scene.gd")
	for slot: int in 4:
		var key := InputEventKey.new()
		key.physical_keycode = (KEY_1 + slot) as Key
		key.pressed = true
		assert_int(scene._pressed_skill_slot(key)).is_equal(slot)
	var pads: Array[JoyButton] = [JOY_BUTTON_X, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]
	for slot: int in pads.size():
		var button := InputEventJoypadButton.new()
		button.button_index = pads[slot]
		button.pressed = true
		assert_int(scene._pressed_skill_slot(button)).is_equal(slot)
	var other := InputEventKey.new()
	other.physical_keycode = KEY_5
	other.pressed = true
	assert_int(scene._pressed_skill_slot(other)).is_equal(-1)

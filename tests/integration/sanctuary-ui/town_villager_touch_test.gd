extends GdUnitTestSuite

## Talking to the townsfolk (TownVillagerTouch).

const LANE_Y: int = 4

var _scenery: Hd2dScenery
var _folk: TownVillagers
var _touch: TownVillagerTouch
var _achv: Achievements


func before_test() -> void:
	_scenery = Hd2dScenery.new()
	add_child(_scenery)
	_folk = TownVillagers.new()
	add_child(_folk)
	_folk.set_process(false)
	var cells: Dictionary = {}
	for x in range(0, 12):
		cells[Vector2i(x, LANE_Y)] = Grid.CellType.PATH
	_folk.setup(_scenery, cells, 40.0, [] as Array[Rect2], [] as Array[Vector2])
	_folk.set_count(3)
	_achv = auto_free(Achievements.new())
	_touch = TownVillagerTouch.new()
	_touch.achievements = _achv
	add_child(_touch)
	_touch.follow(_folk)


func after_test() -> void:
	_touch.free()
	_folk.free()
	_scenery.free()


func test_a_villager_stops_and_says_one_line_after_the_other() -> void:
	_touch.get_button(0).pressed.emit()
	var first: String = _touch.get_words()
	assert_str(first).is_equal(tr(TownVillagerTouch.line_key(_folk.get_id(0), 0)))
	var stood: Vector2 = _folk.get_positions_px()[0]
	_folk._process(1.0)
	assert_vector(_folk.get_positions_px()[0]).is_equal(stood)
	_touch.talk(0)
	assert_str(_touch.get_words()).is_not_equal(first)


func test_every_villager_has_all_lines() -> void:
	for id: StringName in TownVillagers.VILLAGERS:
		for line: int in TownVillagerTouch.LINES:
			var key: String = TownVillagerTouch.line_key(id, line)
			assert_str(tr(key)).is_not_equal(key)


func test_a_freed_villager_thanks_once_and_waits_for_an_open_panel() -> void:
	assert_str(String(_folk.get_id(1))).is_equal("villager_goodwife")
	_achv._on_captive_freed(Vector2.ZERO, &"villager_goodwife_b")
	_achv._on_captive_freed(Vector2.ZERO, &"villager_smith")  # not living here yet
	_touch.set_hushed(true)
	_touch._process(TownVillagerTouch.THANKS_AFTER_S)
	assert_str(_touch.get_words()).is_empty()
	_touch.set_hushed(false)
	_touch._process(TownVillagerTouch.THANKS_AFTER_S * 0.5)
	assert_str(_touch.get_words()).is_empty()
	_touch._process(TownVillagerTouch.THANKS_AFTER_S * 0.5)
	assert_str(_touch.get_words()).is_equal(tr("VILLAGER_THANKS_GOODWIFE"))
	assert_bool(_achv.owes_thanks(&"villager_goodwife")).is_false()
	_touch.talk(1)
	assert_str(_touch.get_words()).is_equal(tr(TownVillagerTouch.line_key(&"villager_goodwife", 0)))
	assert_bool(_achv.owes_thanks(&"villager_smith")).is_true()


func test_everybody_who_can_be_caught_has_thanks_to_say() -> void:
	var caught: Array[StringName] = Captives.HANDS.duplicate()
	caught.append_array(Captives.MASTERS.values())
	for id: StringName in caught:
		assert_array(TownVillagers.VILLAGERS).contains([id])
		assert_str(tr(TownVillagerTouch.thanks_key(id))).is_not_equal(TownVillagerTouch.thanks_key(id))


func test_one_button_follows_each_villager() -> void:
	assert_int(_touch.find_children("Villager_*", "Button", false, false).size()).is_equal(3)
	_folk.set_count(2)
	_touch._sync()
	assert_int(_touch._buttons.size()).is_equal(2)

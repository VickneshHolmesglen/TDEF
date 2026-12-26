## The Castle's Hall of Deeds (achievements spec 2026-12-26), on the real
## GAchievements, which is put back afterwards.
extends GdUnitTestSuite

var _runner: GdUnitSceneRunner
var _shell: SanctuaryUI
var _saved: Dictionary
var _gold_before: Dictionary


func before_test() -> void:
	_saved = GAchievements.get_save_data()
	_gold_before = GSanctuaryGold.get_save_data()
	GAchievements.reset_to_defaults()
	TabStrip.reset_onboarding_flag_for_tests()
	_runner = scene_runner("res://src/presentation/sanctuary_ui/SanctuaryUI.tscn")
	_shell = _runner.scene() as SanctuaryUI


func after_test() -> void:
	GAchievements.restore_save_data(_saved)
	GSanctuaryGold.restore_save_data(_gold_before)


func _castle() -> TownBuildingView:
	return _shell.get_diorama().call("get_town_building", &"castle")


func _panel() -> HallOfDeedsPanel:
	return _shell.get_diorama().call("get_hall_panel")


func _cards() -> Array[Node]:
	return _panel().find_children("Card_*", "", true, false)


func test_castle_badge_counts_waiting_medals_and_a_new_one_adds_to_it() -> void:
	assert_int(_castle().get_waiting()).is_equal(0)
	GAchievements._raise(Achievements.BOSS_KILLS, 30)
	assert_int(_castle().get_waiting()).is_equal(2)


func test_castle_opens_the_hall_after_its_show_and_cancel_goes_back() -> void:
	_castle().pressed.emit()
	assert_bool(_panel().visible).is_false()
	await get_tree().create_timer(0.6).timeout
	assert_bool(_panel().visible).is_true()
	assert_int(_cards().size()).is_equal(6)
	assert_bool(_panel().get_collect_button().visible).is_false()
	_panel().close()
	assert_int(_cards().size()).is_equal(0)
	assert_bool(_castle().has_focus()).is_true()


func test_hall_opens_at_the_tab_with_medals_and_collects_them() -> void:
	GAchievements._raise(Achievements.STARS, 40)
	_castle().pressed.emit()
	_castle().pressed.emit()  # a second press skips the wait
	assert_object(_panel().find_child("Card_stargazer", true, false)).is_not_null()
	var gold: int = GSanctuaryGold.get_balance()
	_panel().get_collect_button().pressed.emit()
	assert_int(GSanctuaryGold.get_balance()).is_equal(gold + 55)
	assert_bool(_panel().get_collect_button().visible).is_false()
	_panel().close()
	assert_int(_castle().get_waiting()).is_equal(0)


func test_every_tab_shows_its_six_and_fits_beside_the_launch_button() -> void:
	_castle().pressed.emit()
	_castle().pressed.emit()
	for category: int in HallOfDeedsPanel.TAB_KEYS.size():
		_panel().show_category(category)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_int(_cards().size()).is_equal(6)
		var frame: Control = _panel().find_child("Frame", true, false)
		assert_bool(_panel().get_global_rect().encloses(frame.get_global_rect())).is_true()

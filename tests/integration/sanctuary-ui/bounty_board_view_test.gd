## The bounty board in the Sanctuary town and its panel (bounty-board spec
## 2026-12-26), on the real GBountyBoard, which is put back afterwards.
extends GdUnitTestSuite

var _runner: GdUnitSceneRunner
var _shell: SanctuaryUI
var _saved: Dictionary
var _gold_before: Dictionary
var _bag_before: Dictionary


func before_test() -> void:
	_saved = GBountyBoard.get_save_data()
	_gold_before = GSanctuaryGold.get_save_data()
	_bag_before = GInventory.get_save_data()
	GBountyBoard.reset_to_defaults()
	GInventory.reset_to_defaults()
	TabStrip.reset_onboarding_flag_for_tests()
	_runner = scene_runner("res://src/presentation/sanctuary_ui/SanctuaryUI.tscn")
	_shell = _runner.scene() as SanctuaryUI


func after_test() -> void:
	GBountyBoard.restore_save_data(_saved)
	GSanctuaryGold.restore_save_data(_gold_before)
	GInventory.restore_save_data(_bag_before)


func _view() -> BountyBoardView:
	return _shell.get_diorama().call("get_bounty_view")


func _panel() -> BountyPanel:
	return _shell.get_diorama().call("get_bounty_panel")


func _finish(slot: int) -> void:
	GBountyBoard._progress[slot] = GBountyBoard.get_bounty(slot).target
	_shell.get_diorama().call("refresh_town")


func test_board_stands_clear_of_every_building() -> void:
	assert_bool(_view().has_tier_art()).is_true()
	for id: StringName in SanctuaryProgress.BUILDING_IDS:
		var building: TownBuildingView = _shell.get_diorama().call("get_town_building", id)
		assert_bool(_view().occupied_rect().intersects(building.occupied_rect())) \
				.override_failure_message("overlaps %s" % id).is_false()


func test_badge_counts_finished_bounties() -> void:
	assert_int(_view().get_waiting()).is_equal(0)
	_finish(0)
	_finish(2)
	assert_int(_view().get_waiting()).is_equal(2)


func test_press_opens_three_notices_and_cancel_returns_focus_to_the_board() -> void:
	_view().pressed.emit()
	assert_bool(_panel().visible).is_true()
	assert_str(String(_shell.get_active_state())).is_equal(String(SanctuaryUI.OVERVIEW_STATE))
	assert_int(_view().focus_mode).is_equal(Control.FOCUS_NONE)
	for slot: int in BountyBoard.SLOT_COUNT:
		assert_str(_panel().get_action_button(slot).text).is_equal(tr("BOUNTY_SWAP"))
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	_panel()._input(cancel)
	assert_bool(_panel().visible).is_false()
	assert_bool(_view().has_focus()).is_true()


func test_collect_button_pays_and_clears_the_badge() -> void:
	_finish(1)
	var pay: int = GBountyBoard.get_bounty(1).gold
	var before: int = GSanctuaryGold.get_balance()
	_view().pressed.emit()
	var collect: Button = _panel().get_action_button(1)
	assert_bool(collect.has_focus()).is_true()
	collect.pressed.emit()
	collect.pressed.emit()  # a double press pays once
	assert_int(GSanctuaryGold.get_balance()).is_equal(before + pay)
	await get_tree().create_timer(1.3).timeout
	assert_str(_panel().get_action_button(1).text).is_equal(tr("BOUNTY_SWAP"))
	_panel().close()
	assert_int(_view().get_waiting()).is_equal(0)


func test_opening_a_room_puts_the_panel_away() -> void:
	_view().pressed.emit()
	_shell.set_active_state(&"ROOM_MENAGERIE")
	assert_bool(_panel().visible).is_false()
	_shell.set_active_state(SanctuaryUI.OVERVIEW_STATE)
	assert_bool(_panel().visible).is_false()


## Brood Sacs hop on the spot and used to leave the top of their picture.
func test_pictures_leave_headroom_for_hopping_monsters_only() -> void:
	for id: StringName in [&"brood_sac", &"goblin_runner"]:
		var figure: UnitModel3D = auto_free(UnitModel3D.new())
		add_child(figure)
		figure.build(id)
		var taller: bool = figure.walking_bounds().size.y > figure.bounds().size.y * 1.2
		assert_bool(taller).override_failure_message(String(id)).is_equal(id == &"brood_sac")

## The travelling merchant's wagon in the Sanctuary town and his stall
## (travelling-merchant spec 2026-12-28), on the real GMerchant, which is put back.
extends GdUnitTestSuite

var _saved: Dictionary
var _gold_before: Dictionary
var _bag_before: Dictionary
var _build_before: Dictionary
var _shell: SanctuaryUI
## Scene runners, held until the test ends: they free their scene with them.
var _runners: Array[GdUnitSceneRunner] = []


func before_test() -> void:
	_saved = GMerchant.get_save_data()
	_gold_before = GSanctuaryGold.get_save_data()
	_bag_before = GInventory.get_save_data()
	_build_before = GHeroSkillBuild.get_save_data()
	GHeroSkillBuild.reset_to_defaults()
	GMerchant.reset_to_defaults()
	GInventory.reset_to_defaults()
	GSanctuaryGold.reset_to_defaults()
	TabStrip.reset_onboarding_flag_for_tests()


func after_test() -> void:
	_runners.clear()
	GMerchant.restore_save_data(_saved)
	GSanctuaryGold.restore_save_data(_gold_before)
	GInventory.restore_save_data(_bag_before)
	GHeroSkillBuild.restore_save_data(_build_before)


func _open_town(visiting: bool) -> void:
	if visiting:
		GMerchant._pass_mission()
	_runners.append(scene_runner("res://src/presentation/sanctuary_ui/SanctuaryUI.tscn"))
	_shell = _runners[-1].scene() as SanctuaryUI


func _view() -> MerchantWagonView:
	return _shell.get_diorama().call("get_merchant_view")


func _panel() -> MerchantPanel:
	return _shell.get_diorama().call("get_merchant_panel")


func test_wagon_is_only_there_while_he_visits() -> void:
	_open_town(false)
	assert_bool(_view().visible).is_false()
	assert_int(_view().get_waiting()).is_equal(0)
	GMerchant._pass_mission()
	GEventBus.sanctuary_state_restored.emit(0)
	assert_bool(_view().visible).is_true()


func test_wagon_stands_clear_of_every_building() -> void:
	_open_town(true)
	assert_bool(_view().has_tier_art()).is_true()
	var others: Array[TownBuildingView] = [_shell.get_diorama().call("get_bounty_view")]
	for id: StringName in SanctuaryProgress.BUILDING_IDS:
		others.append(_shell.get_diorama().call("get_town_building", id))
	for other: TownBuildingView in others:
		assert_bool(_view().occupied_rect().intersects(other.occupied_rect())) \
				.override_failure_message("overlaps %s" % other.name).is_false()


func test_badge_goes_once_the_stall_was_looked_at() -> void:
	_open_town(true)
	assert_int(_view().get_waiting()).is_equal(6)
	_view().pressed.emit()
	assert_bool(_panel().visible).is_true()
	assert_int(_view().focus_mode).is_equal(Control.FOCUS_NONE)
	_panel().close()
	assert_int(_view().get_waiting()).is_equal(0)
	assert_bool(_view().has_focus()).is_true()


func test_buying_pays_and_marks_the_ware_sold() -> void:
	_open_town(true)
	GSanctuaryGold.add(2000, &"test")
	_view().pressed.emit()
	var price: int = GMerchant.get_price(4)
	assert_str(_panel().get_buy_button(4).text).is_equal(tr("MERCHANT_PRICE") % price)
	_panel().get_buy_button(4).pressed.emit()
	assert_int(GSanctuaryGold.get_balance()).is_equal(2000 - price)
	assert_bool(_panel().get_buy_button(4).disabled).is_true()
	assert_str(_panel().get_speech_text()).is_equal(tr("MERCHANT_SAY_BOUGHT"))


func test_a_modifier_lies_in_the_lower_row_and_he_says_where_it_goes() -> void:
	GHeroSkillBuild._equippable_skills["phys_cleave"] = true
	_open_town(true)
	GSanctuaryGold.add(2000, &"test")
	_view().pressed.emit()
	_panel().get_buy_button(6).pressed.emit()
	assert_bool(GInventory.has_specific_item(GMerchant.get_item(6).item_id)).is_true()
	assert_str(_panel().get_speech_text()).is_equal(tr("MERCHANT_SAY_MODIFIER"))


func test_he_says_what_is_missing() -> void:
	_open_town(true)
	_view().pressed.emit()
	_panel().get_buy_button(0).pressed.emit()
	assert_str(_panel().get_speech_text()).is_equal(tr("MERCHANT_SAY_NO_GOLD") % GMerchant.get_price(0))
	_panel().get_trade_button().pressed.emit()
	assert_str(_panel().get_speech_text()).is_equal(tr("MERCHANT_SAY_NO_GOODS") % [GMerchant.trade_wants_quantity(), 0])
	GInventory.add_stackable(GMerchant.trade_wants(), GMerchant.trade_wants_quantity())
	_panel().get_trade_button().pressed.emit()
	assert_str(_panel().get_speech_text()).is_equal(tr("MERCHANT_SAY_TRADED"))
	assert_bool(_panel().get_trade_button().disabled).is_true()

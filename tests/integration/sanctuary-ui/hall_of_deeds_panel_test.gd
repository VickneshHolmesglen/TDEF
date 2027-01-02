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
	assert_int(_cards().size()).is_equal(8)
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


func test_every_tab_shows_its_cards_at_one_size_and_fits_beside_the_launch_button() -> void:
	_castle().pressed.emit()
	_castle().pressed.emit()
	var frame: Control = _panel().find_child("Frame", true, false)
	var size_before: Vector2 = Vector2.ZERO
	for category: int in HallOfDeedsPanel.TAB_KEYS.size():
		_panel().show_category(category)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_int(_cards().size()).is_equal(GAchievements.get_catalog().in_category(category).size())
		if size_before != Vector2.ZERO:
			assert_vector(frame.size).is_equal_approx(size_before, Vector2(2, 2))
		size_before = frame.size
		assert_bool(_panel().get_global_rect().encloses(frame.get_global_rect())).is_true()


func _text(node_name: String, label: String) -> String:
	return (_panel().find_child(node_name, true, false).find_child(label, true, false) as Label).text


func test_records_tab_names_favourites_and_keeps_the_panel_its_size() -> void:
	_castle().pressed.emit()
	_castle().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var frame: Control = _panel().find_child("Frame", true, false)
	var before: Vector2 = frame.size
	_panel().show_category(HallOfDeedsPanel.RECORDS_TAB)
	assert_str(_text("Plate_TOWER", "Title")).is_equal("None yet")
	var tower_id: StringName = GGameDataRegistry.get_all_tower_blueprints().keys()[0]
	GAchievements._count_tally(Achievements.TOWER_KILLS, tower_id)
	GAchievements._count_tally(Achievements.FOE_KILLS, &"goblin_runner")
	GAchievements._count_tally(Achievements.MAP_MISSIONS, &"the_gap")
	GAchievements._count(Achievements.GOLD_EARNED, 12345)
	GAchievements._count(Achievements.DARES_FOUGHT, 4)
	GAchievements._count(Achievements.DARES_WON, 3)
	GAchievements._count(Achievements.TOTEMS_BROKEN, 6)
	GAchievements._count(Achievements.CAPTIVES_FREED, 9)
	_panel().show_category(HallOfDeedsPanel.RECORDS_TAB)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(_cards().size()).is_equal(0)
	assert_str(_text("Plate_TOWER", "Title")).is_equal(GGameDataRegistry.get_tower_blueprint(tower_id).display_name)
	assert_str(_text("Plate_FOE", "Detail")).is_equal("Defeated: 1")
	assert_str(_text("Plate_MAP", "Title")).is_equal(GGameDataRegistry.get_mission_entry("the_gap").display_name)
	assert_str(_text("Stat_GOLD", "Value")).is_equal("12,345")
	assert_str(_text("Stat_TOTEMS", "Value")).is_equal("6")
	assert_str(_text("Stat_CAPTIVES", "Value")).is_equal("9")
	assert_str(_text("Stat_DARES", "Value")).is_equal("3 (75%)")
	assert_vector(frame.size).is_equal_approx(before, Vector2(2, 2))
	_panel().show_category(AchievementResource.Category.HERO)
	assert_int(_cards().size()).is_equal(8)
	assert_object(_panel().find_child("Plate_TOWER", true, false)).is_null()


func test_towers_tab_wears_an_earned_look_and_only_shows_a_locked_one() -> void:
	var worn_before: Dictionary = GTowerSkins.get_save_data()
	GTowerSkins.reset_to_defaults()
	GAchievements._set_total(Achievements._tally_key(Achievements.TOWER_KILLS, &"storm_turret"), 150)
	_castle().pressed.emit()
	_castle().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var frame: Control = _panel().find_child("Frame", true, false)
	var before: Vector2 = frame.size
	_panel().show_category(HallOfDeedsPanel.TOWERS_TAB)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_vector(frame.size).is_equal_approx(before, Vector2(2, 2))
	var page: TowerLooksPage = _panel().find_child("TowerLooksPage", true, false)
	assert_str(_text("Portrait", "Title")).is_equal("Storm Turret")  # the most mastery comes first
	page.get_look_button(&"snowbound").pressed.emit()
	assert_object(GTowerSkins.worn(&"storm_turret")).is_null()
	assert_str(_text("Portrait", "Hint")).contains("250")
	page.get_look_button(&"mossgrown").pressed.emit()
	assert_str(GTowerSkins.worn(&"storm_turret").skin_id).is_equal("mossgrown")
	page.get_look_button(&"").pressed.emit()
	assert_object(GTowerSkins.worn(&"storm_turret")).is_null()
	_panel().show_category(AchievementResource.Category.HERO)
	assert_int(page.get_child_count()).is_equal(0)
	GTowerSkins.restore_save_data(worn_before)


func test_encyclopedia_tab_opens_at_the_unread_story_and_marks_it_read() -> void:
	var saved: Dictionary = GEncyclopedia.get_save_data()
	GEncyclopedia.restore_save_data({"entries": [
			{"category": "lore", "entry_id": "the_narrows/place", "discovered_at": 1},
			{"category": "lore", "entry_id": "the_narrows/boss", "discovered_at": 1}],
			"unread_lore": ["the_narrows/boss"]})
	_shell.get_diorama().call("_refresh_badges")
	assert_int(_castle().get_waiting()).is_equal(1)
	_castle().pressed.emit()
	_castle().pressed.emit()
	var page: LorePage = _panel().find_child("LorePage", true, false)
	assert_str(_text("Book", "Title")).is_equal(MapLore.title("the_narrows/boss"))
	assert_array(GEncyclopedia.get_unread()).is_empty()
	assert_str((_panel().find_child("Tab%d" % HallOfDeedsPanel.LORE_TAB, true, false) as Button).text).is_equal("Stories")
	page.get_page_button(MapLore.Page.LOG).pressed.emit()
	assert_str(_text("Book", "Text")).contains("on Hard")
	page.get_map_button("the_gap").pressed.emit()
	assert_str(_text("Book", "Text")).is_equal("Win The Gap to find this page.")
	_panel().close()
	assert_int(_castle().get_waiting()).is_equal(0)
	GEncyclopedia.restore_save_data(saved)


## Every story fits its page and leaves the panel its size.
func test_every_story_fits_in_the_book() -> void:
	var saved: Dictionary = GEncyclopedia.get_save_data()
	var entries: Array[Dictionary] = []
	for entry: MissionEntry in MapLore.maps():
		for page: int in MapLore.Page.values():
			entries.append({"category": MapLore.CATEGORY, "entry_id": MapLore.page_id(entry.mission_id, page), "discovered_at": 1})
	GEncyclopedia.restore_save_data({"entries": entries})
	_castle().pressed.emit()
	_castle().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var frame: Control = _panel().find_child("Frame", true, false)
	var before: Vector2 = frame.size
	_panel().show_category(HallOfDeedsPanel.LORE_TAB)
	var page: LorePage = _panel().find_child("LorePage", true, false)
	for entry: MissionEntry in MapLore.maps():
		for which: int in MapLore.Page.values():
			page.show_page(entry.mission_id, which)
			await get_tree().process_frame
			await get_tree().process_frame
			assert_vector(frame.size).override_failure_message("%s %d: %s, was %s" % [entry.mission_id, which, frame.size, before]) \
					.is_equal_approx(before, Vector2(2, 2))
	GEncyclopedia.restore_save_data(saved)


func test_records_numbers_read_well() -> void:
	assert_str(RecordsPage.grouped(0)).is_equal("0")
	assert_str(RecordsPage.grouped(999)).is_equal("999")
	assert_str(RecordsPage.grouped(1234567)).is_equal("1,234,567")
	assert_str(RecordsPage.play_time(59 * 60 + 59)).is_equal("59 min")
	assert_str(RecordsPage.play_time(7500)).is_equal("2h 05m")


func test_bestiary_names_only_monsters_that_were_defeated() -> void:
	GAchievements._count_tally(Achievements.FOE_KILLS, &"goblin_charger")
	_castle().pressed.emit()
	_castle().pressed.emit()
	_panel().show_category(HallOfDeedsPanel.BESTIARY_TAB)
	var page: BestiaryPage = _panel().find_child("BestiaryPage", true, false)
	assert_str(page.get_title()).is_equal("Goblin Charger")
	assert_str(page.get_text()).is_equal(tr("MONSTER_HINT_GOBLIN_CHARGER"))
	assert_str(page.get_row(&"prismhorn_boss").text).is_equal("?")
	page.show_monster(&"prismhorn_boss")
	assert_str(page.get_title()).is_equal(tr("BESTIARY_UNKNOWN"))
	_panel().close()
	assert_int(page.get_child_count()).is_equal(0)


func test_discoveries_name_only_what_was_found() -> void:
	GEncyclopedia._try_add_entry("creature", "aurora_stag", false)
	_castle().pressed.emit()
	_castle().pressed.emit()
	_panel().show_category(HallOfDeedsPanel.DISCOVERIES_TAB)
	var page: DiscoveriesPage = _panel().find_child("DiscoveriesPage", true, false)
	page.show_entry("creature:aurora_stag")
	assert_str(page.get_title()).is_equal("Aurora Stag")
	assert_str(page.get_text()).is_equal(tr("COMPANION_DESC_AURORA_STAG"))
	for entry: Dictionary in DiscoveriesPage.all_entries():
		assert_str((entry["text"] as Callable).call()).override_failure_message(str(entry["id"])).is_not_empty()
	GEncyclopedia._ledger.erase("recipe:recipe_healing_salve")
	page.show_entry("recipe:recipe_healing_salve")
	assert_str(page.get_title()).is_equal(tr("DISCOVERY_UNKNOWN"))
	assert_str(page.get_text()).is_equal(tr("DISCOVERY_HOW_RECIPE"))
	_panel().close()
	assert_int(page.get_child_count()).is_equal(0)

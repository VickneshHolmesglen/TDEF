extends GdUnitTestSuite

## Unit tests for MissionOutcomeScreen (mission outcome screen Task 2).
## Terminal events are driven by calling the screen's handlers directly so the live
## GSceneManager autoload never reacts; only non-terminal signals go on the global bus.

const SCENE_PATH: String = "res://src/presentation/mission_outcome/MissionOutcomeScreen.tscn"

var _screen: MissionOutcomeScreen
var _retry_calls: int = 0
var _sanctuary_calls: int = 0


func before_test() -> void:
	_retry_calls = 0
	_sanctuary_calls = 0
	_screen = load(SCENE_PATH).instantiate()
	_screen._defeat_delay = 0.0
	_screen._victory_delay = 0.0
	_screen._retry_action = func() -> void: _retry_calls += 1
	_screen._sanctuary_action = func() -> void: _sanctuary_calls += 1
	_screen._retry_available = func() -> bool: return true
	add_child(_screen)


func after_test() -> void:
	get_tree().paused = false
	if is_instance_valid(_screen):
		if _screen.get_parent() != null:
			_screen.get_parent().remove_child(_screen)
		_screen.free()


func _btn(node_name: String) -> Button:
	return _screen.find_child(node_name, true, false) as Button


func _label(node_name: String) -> Label:
	return _screen.find_child(node_name, true, false) as Label


func test_static_helpers() -> void:
	assert_str(MissionOutcomeScreen.title_key(MissionOutcomeScreen.Mode.DEFEAT)).is_equal("OUTCOME_TITLE_DEFEAT")
	assert_str(MissionOutcomeScreen.title_key(MissionOutcomeScreen.Mode.VICTORY)).is_equal("OUTCOME_TITLE_VICTORY")
	assert_str(MissionOutcomeScreen.title_key(MissionOutcomeScreen.Mode.NONE)).is_equal("")
	assert_array(MissionOutcomeScreen.buttons_for(MissionOutcomeScreen.Mode.DEFEAT)).is_equal([&"retry", &"sanctuary"])
	assert_array(MissionOutcomeScreen.buttons_for(MissionOutcomeScreen.Mode.VICTORY)).is_equal([&"sanctuary"])
	assert_array(MissionOutcomeScreen.buttons_for(MissionOutcomeScreen.Mode.NONE)).is_empty()


func test_group_and_hidden_by_default() -> void:
	assert_bool(_screen.is_in_group(MissionOutcomeScreen.GROUP_NAME)).is_true()
	assert_bool(_screen.is_showing()).is_false()
	assert_int(_screen.get_mode()).is_equal(MissionOutcomeScreen.Mode.NONE)
	assert_int(_screen.layer).is_equal(MissionOutcomeScreen.OUTCOME_LAYER)


func test_defeat_phase_shows_with_retry_focused() -> void:
	_screen._on_phase_changed("WAVE_ACTIVE", "DEFEAT", 0.0)
	assert_bool(_screen.is_showing()).is_true()
	assert_int(_screen.get_mode()).is_equal(MissionOutcomeScreen.Mode.DEFEAT)
	assert_bool(_btn("RetryButton").visible).is_true()
	assert_bool(_btn("RetryButton").has_focus()).is_true()
	assert_str(_label("TitleLabel").text).is_equal("Defeat")


func test_hiding_restores_focus_to_whatever_had_it_before_showing() -> void:
	var background_button := Button.new()
	background_button.focus_mode = Control.FOCUS_ALL
	add_child(background_button)
	background_button.grab_focus()

	_screen._on_phase_changed("WAVE_ACTIVE", "DEFEAT", 0.0)
	assert_bool(_btn("RetryButton").has_focus()).is_true()

	_screen._on_phase_changed("DEFEAT", "SCOUT", 0.0)  # non-terminal: _reset_attempt_state() -> _hide()
	assert_bool(_screen.is_showing()).is_false()
	assert_bool(background_button.has_focus()).is_true()

	background_button.free()


func test_hiding_with_nothing_previously_focused_grabs_nothing_and_does_not_error() -> void:
	_screen._on_phase_changed("WAVE_ACTIVE", "DEFEAT", 0.0)
	_screen._on_phase_changed("DEFEAT", "SCOUT", 0.0)
	assert_bool(_screen.is_showing()).is_false()


func test_hiding_does_not_restore_focus_to_a_control_freed_in_the_meantime() -> void:
	var background_button := Button.new()
	background_button.focus_mode = Control.FOCUS_ALL
	add_child(background_button)
	background_button.grab_focus()

	_screen._on_phase_changed("WAVE_ACTIVE", "DEFEAT", 0.0)
	background_button.free()
	await get_tree().process_frame

	_screen._on_phase_changed("DEFEAT", "SCOUT", 0.0)
	assert_bool(_screen.is_showing()).is_false()  # no error from the stale reference


func test_hero_died_first_event_wins() -> void:
	_screen._on_hero_died()
	assert_int(_screen.get_mode()).is_equal(MissionOutcomeScreen.Mode.DEFEAT)
	_screen._on_phase_changed("WAVE_ACTIVE", "DEFEAT", 0.0)
	assert_int(_screen.get_mode()).is_equal(MissionOutcomeScreen.Mode.DEFEAT)
	_screen._on_terminal_event(MissionOutcomeScreen.Mode.VICTORY)
	assert_int(_screen.get_mode()).is_equal(MissionOutcomeScreen.Mode.DEFEAT)


func test_victory_shows_only_sanctuary_button_focused() -> void:
	_screen._on_phase_changed("WAVE_ACTIVE", "MISSION_COMPLETE", 0.0)
	assert_int(_screen.get_mode()).is_equal(MissionOutcomeScreen.Mode.VICTORY)
	assert_bool(_btn("RetryButton").visible).is_false()
	assert_bool(_btn("SanctuaryButton").visible).is_true()
	assert_bool(_btn("SanctuaryButton").has_focus()).is_true()
	assert_str(_label("TitleLabel").text).is_equal("Mission Complete")


func test_delayed_show_is_pending_then_shows() -> void:
	_screen._defeat_delay = 0.2
	_screen._on_hero_died()
	assert_bool(_screen.is_show_pending()).is_true()
	assert_bool(_screen.is_showing()).is_false()
	await get_tree().create_timer(0.35).timeout
	assert_bool(_screen.is_showing()).is_true()
	assert_bool(_screen.is_show_pending()).is_false()


## Boss loot chest (2026-12-23): the panel must not cover a chest that is still opening.
func test_victory_waits_for_an_opening_boss_chest() -> void:
	_screen._victory_delay = 0.01
	var chest: BossLootChest = auto_free(BossLootChest.new())
	chest.set_process(false)
	add_child(chest)
	GEventBus.mission_phase_changed.emit("WAVE_ACTIVE", "MISSION_COMPLETE", 0.0)
	await await_millis(120)
	assert_bool(_screen.is_showing()).is_false()
	assert_bool(_screen.is_show_pending()).is_true()
	chest._time = BossLootChest.PANEL_FREE_AT
	_screen._show_when_ready(MissionOutcomeScreen.Mode.VICTORY)
	assert_bool(_screen.is_showing()).is_true()


func test_mission_launched_cancels_pending_and_resets_stats() -> void:
	_screen._defeat_delay = 0.2
	_screen.get_stats().monsters_slain = 7
	_screen._on_hero_died()
	_screen._on_mission_launched("m1", PackedStringArray(), 1)
	assert_bool(_screen.is_show_pending()).is_false()
	assert_int(_screen.get_stats().monsters_slain).is_equal(0)
	await get_tree().create_timer(0.35).timeout
	assert_bool(_screen.is_showing()).is_false()


func test_non_terminal_phase_hides_showing_screen() -> void:
	_screen._on_hero_died()
	assert_bool(_screen.is_showing()).is_true()
	_screen._on_phase_changed("DEFEAT", "PRE_WAVE", 0.0)
	assert_bool(_screen.is_showing()).is_false()
	assert_int(_screen.get_mode()).is_equal(MissionOutcomeScreen.Mode.NONE)


func test_retry_pressed_invokes_once_and_hides_on_relaunch() -> void:
	_screen._on_hero_died()
	_btn("RetryButton").pressed.emit()
	assert_int(_retry_calls).is_equal(1)
	assert_int(_sanctuary_calls).is_equal(0)
	assert_bool(_screen.is_showing()).is_true()
	_screen._on_mission_launched("m1", PackedStringArray(), 1)
	assert_bool(_screen.is_showing()).is_false()


func test_retry_hides_on_non_terminal_phase() -> void:
	_screen._on_hero_died()
	_btn("RetryButton").pressed.emit()
	_screen._on_phase_changed("DEFEAT", "PRE_WAVE", 0.0)
	assert_bool(_screen.is_showing()).is_false()


func test_second_retry_press_before_relaunch_is_ignored() -> void:
	_screen._on_hero_died()
	_btn("RetryButton").pressed.emit()
	_btn("RetryButton").pressed.emit()
	assert_int(_retry_calls).is_equal(1)


func test_failed_retry_keeps_panel_and_return_works() -> void:
	_screen._retry_action = func() -> void: pass
	_screen._on_hero_died()
	_btn("RetryButton").pressed.emit()
	assert_bool(_screen.is_showing()).is_true()
	_btn("SanctuaryButton").pressed.emit()
	assert_int(_sanctuary_calls).is_equal(1)


func test_sanctuary_pressed_invokes_action() -> void:
	_screen._on_phase_changed("WAVE_ACTIVE", "MISSION_COMPLETE", 0.0)
	_btn("SanctuaryButton").pressed.emit()
	assert_int(_sanctuary_calls).is_equal(1)


func test_stats_feed_through_real_signals() -> void:
	GEventBus.wave_started.emit(1, 5, 1.0)
	GEventBus.wave_completed.emit(1, 0, false)
	GEventBus.monster_died.emit(MonsterDiedEvent.new())
	GEventBus.monster_died.emit(MonsterDiedEvent.new())
	GEventBus.monster_breached.emit(1, &"x", 1)
	_screen._on_hero_died()
	assert_str(_label("WavesValue").text).is_equal("1 / 5")
	assert_str(_label("SlainValue").text).is_equal("2")
	assert_str(_label("BreachesValue").text).is_equal("1")
	assert_str(_label("TimeValue").text).is_equal("0:00")


func test_exit_tree_disconnects_bus_signals() -> void:
	remove_child(_screen)
	var screen: MissionOutcomeScreen = _screen
	_screen = null
	assert_bool(GEventBus.mission_phase_changed.is_connected(screen._on_phase_changed)).is_false()
	assert_bool(GEventBus.hero_died.is_connected(screen._on_hero_died)).is_false()
	assert_bool(GEventBus.mission_launched.is_connected(screen._on_mission_launched)).is_false()
	assert_bool(GEventBus.wave_started.is_connected(screen._on_wave_started)).is_false()
	screen.free()


func test_paused_tree_does_not_tick_elapsed_time() -> void:
	_screen._on_mission_launched("m1", PackedStringArray(), 1)
	_screen._process(1.0)
	assert_float(_screen.get_stats().elapsed_seconds).is_equal(1.0)
	get_tree().paused = true
	_screen._process(1.0)
	get_tree().paused = false
	assert_float(_screen.get_stats().elapsed_seconds).is_equal(1.0)


func _cancel_event() -> InputEventAction:
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	return cancel


func test_ui_cancel_returns_to_sanctuary_only_in_victory() -> void:
	_screen._unhandled_input(_cancel_event())
	assert_int(_sanctuary_calls).is_equal(0)
	_screen._on_phase_changed("WAVE_ACTIVE", "MISSION_COMPLETE", 0.0)
	_screen._unhandled_input(_cancel_event())
	assert_int(_sanctuary_calls).is_equal(1)


func test_ui_cancel_is_noop_in_defeat() -> void:
	_screen._on_hero_died()
	_screen._unhandled_input(_cancel_event())
	assert_int(_sanctuary_calls).is_equal(0)


func test_pause_action_consumed_only_while_showing() -> void:
	var pause := InputEventAction.new()
	pause.action = &"pause"
	pause.pressed = true
	_screen._unhandled_input(pause)
	assert_bool(get_tree().paused).is_false()
	_screen._on_hero_died()
	_screen._unhandled_input(pause)
	assert_bool(get_tree().paused).is_false()


func test_sanctuary_and_retry_unpause_the_tree() -> void:
	_screen._on_hero_died()
	get_tree().paused = true
	_btn("SanctuaryButton").pressed.emit()
	assert_bool(get_tree().paused).is_false()
	assert_int(_sanctuary_calls).is_equal(1)
	get_tree().paused = true
	_btn("RetryButton").pressed.emit()
	assert_bool(get_tree().paused).is_false()
	assert_int(_retry_calls).is_equal(1)


func test_retry_unavailable_hides_retry_and_focuses_return() -> void:
	_screen._retry_available = func() -> bool: return false
	_screen._on_hero_died()
	assert_bool(_btn("RetryButton").visible).is_false()
	assert_bool(_btn("SanctuaryButton").has_focus()).is_true()
	assert_array(MissionOutcomeScreen.buttons_for(MissionOutcomeScreen.Mode.DEFEAT)).is_equal([&"retry", &"sanctuary"])


# Campaign unlocks (2026-11-03): a victory that opens a map or tier says so.
func test_outcome_victory_lists_what_the_win_unlocked() -> void:
	GMissionSelect.reset_to_defaults()
	GMissionSelect.campaign_locks_enabled = true
	_screen._on_mission_launched("the_gap", PackedStringArray(), 1)

	GMissionSelect.record_completion("the_gap", 1, 100.0)
	_screen._on_mission_completion_recorded("the_gap", 1)
	_screen._show(MissionOutcomeScreen.Mode.VICTORY)

	var lines: PackedStringArray = _screen.get_unlock_lines()
	assert_bool(lines.has(tr("OUTCOME_UNLOCKED_MAP") % "The Foothills")).is_true()
	assert_bool(lines.has(tr("OUTCOME_UNLOCKED_TIER") % [tr("MISSION_SELECT_TIER_HARD"), "The Gap"])).is_true()
	assert_bool(_label("UnlockLabel").visible).is_true()
	GMissionSelect.reset_to_defaults()


func test_outcome_repeat_win_with_nothing_new_hides_the_unlock_line() -> void:
	GMissionSelect.reset_to_defaults()
	GMissionSelect.record_completion("the_gap", 1, 100.0)
	_screen._on_mission_launched("the_gap", PackedStringArray(), 1)

	GMissionSelect.record_completion("the_gap", 1, 90.0)
	_screen._on_mission_completion_recorded("the_gap", 1)
	_screen._show(MissionOutcomeScreen.Mode.VICTORY)

	assert_int(_screen.get_unlock_lines().size()).is_equal(0)
	assert_bool(_label("UnlockLabel").visible).is_false()
	GMissionSelect.reset_to_defaults()


func test_mission_outcome_names_tower_looks_earned_in_this_attempt_only() -> void:
	GEventBus.tower_skin_earned.emit(&"storm_turret", &"mossgrown")
	assert_array(Array(_screen.outcome_lines(MissionOutcomeScreen.Mode.DEFEAT))).contains(["New tower look: Storm Turret: Mossgrown"])
	_screen._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_array(Array(_screen.outcome_lines(MissionOutcomeScreen.Mode.DEFEAT))).not_contains(["New tower look: Storm Turret: Mossgrown"])


func test_a_found_map_story_is_named_until_the_next_launch() -> void:
	GEventBus.encyclopedia_entry_added.emit(MapLore.CATEGORY, "the_gap/place")
	GEventBus.encyclopedia_entry_added.emit("tech", "tech_treasury_1")
	var line: String = "New in the Encyclopedia: The Last Mile"
	assert_array(Array(_screen.outcome_lines(MissionOutcomeScreen.Mode.VICTORY))).contains([line])
	_screen._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_array(Array(_screen.outcome_lines(MissionOutcomeScreen.Mode.VICTORY))).not_contains([line])


func test_the_merchants_arrival_is_named_until_the_next_launch() -> void:
	var line: String = tr("OUTCOME_MERCHANT")
	assert_array(Array(_screen.outcome_lines(MissionOutcomeScreen.Mode.DEFEAT))).not_contains([line])
	GEventBus.merchant_arrived.emit()
	assert_array(Array(_screen.outcome_lines(MissionOutcomeScreen.Mode.DEFEAT))).contains([line])
	_screen._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_array(Array(_screen.outcome_lines(MissionOutcomeScreen.Mode.DEFEAT))).not_contains([line])


# The staged reveal and the loot tray (2026-12-29).
func test_outcome_loot_tray_shows_gold_first_and_the_best_piece_last() -> void:
	GEventBus.item_added.emit("iron_sword", "Equipment", 1)
	GEventBus.item_added.emit("goblin_hide", "Material", 2)
	GEventBus.item_added.emit("goblin_hide", "Material", 3)
	_screen._on_sanctuary_gold_changed(90, 90, SanctuaryGold.SOURCE_MISSION_BANK)
	_screen._show(MissionOutcomeScreen.Mode.DEFEAT)

	var tray: LootTray = _screen.get_loot_tray()
	assert_array(tray.get_ids()).is_equal([LootTray.GOLD_ID, &"goblin_hide", &"iron_sword"])
	assert_str((tray.get_child(1).find_child("Count", true, false) as Label).text).is_equal("5")
	assert_bool(tray.visible).is_true()


func test_outcome_gold_counts_up_on_its_tile() -> void:
	var tray: LootTray = auto_free(LootTray.new())
	add_child(tray)
	tray.fill({}, 340)
	var count: Label = tray.get_child(0).find_child("Count", true, false)
	tray.time = 0.2
	assert_int(int(count.text)).is_between(1, 339)
	tray.time = tray.length()
	assert_str(count.text).is_equal("340")


func test_outcome_loot_is_forgotten_at_the_next_launch() -> void:
	GEventBus.item_added.emit("goblin_hide", "Material", 2)
	_screen._on_mission_launched("the_gap", PackedStringArray(), 1)
	_screen._show(MissionOutcomeScreen.Mode.DEFEAT)
	assert_bool(_screen.get_loot_tray().visible).is_false()


func test_outcome_loot_tiles_land_one_at_a_time_and_each_only_once() -> void:
	var tray: LootTray = auto_free(LootTray.new())
	add_child(tray)
	var landed: Array[StringName] = []
	tray.tile_landed.connect(func(id: StringName) -> void: landed.append(id))
	tray.fill({&"goblin_hide": 1, &"goblin_fang": 1}, 10)
	assert_array(landed).is_empty()
	assert_float((tray.get_child(0) as Control).modulate.a).is_equal(0.0)
	tray.time = 0.05
	assert_int(landed.size()).is_equal(1)
	tray.time = tray.length()
	tray.time = tray.length() + 1.0
	assert_array(landed).is_equal(tray.get_ids())
	assert_vector((tray.get_child(2) as Control).scale).is_equal(Vector2.ONE)


func test_outcome_loot_tray_counts_what_does_not_fit() -> void:
	var items: Dictionary[StringName, int] = {}
	for item_id: StringName in GGameDataRegistry.get_all_item_definitions():
		items[item_id] = 1
	var tray: LootTray = auto_free(LootTray.new())
	add_child(tray)
	tray.fill(items, 5)
	assert_int(tray.get_child_count()).is_equal(LootTray.MAX_TILES)
	assert_that(tray.get_ids()[1]).is_equal(LootTray.MORE_ID)
	var named: int = LootTray.MAX_TILES - 2
	assert_str((tray.get_child(1).find_child("Count", true, false) as Label).text).is_equal("+%d" % (items.size() - named))
	assert_float(tray.length()).is_less_equal(LootTray.LONGEST_SECONDS + LootTray.POP_SECONDS + 0.001)


func test_outcome_news_appears_line_by_line_after_the_loot() -> void:
	assert_int(MissionOutcomeScreen.characters_in_lines("ab\ncd", -2)).is_equal(0)
	assert_int(MissionOutcomeScreen.characters_in_lines("ab\ncd", 1)).is_equal(3)
	assert_int(MissionOutcomeScreen.characters_in_lines("ab\ncd", 2)).is_equal(-1)
	GEventBus.item_added.emit("goblin_hide", "Material", 2)
	GEventBus.merchant_arrived.emit()
	_screen._show(MissionOutcomeScreen.Mode.DEFEAT)
	_screen._pose_reveal(_screen._lines_from)
	assert_int(_label("UnlockLabel").visible_characters).is_equal(0)
	_screen._pose_reveal(_screen._lines_from + MissionOutcomeScreen.LINE_SECONDS)
	assert_int(_label("UnlockLabel").visible_characters).is_equal(-1)


func test_outcome_reduce_motion_shows_everything_at_once() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	GEventBus.item_added.emit("goblin_hide", "Material", 2)
	GEventBus.merchant_arrived.emit()
	_screen._show(MissionOutcomeScreen.Mode.DEFEAT)
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)
	assert_float((_screen.get_loot_tray().get_child(0) as Control).modulate.a).is_equal(1.0)
	assert_int(_label("UnlockLabel").visible_characters).is_equal(-1)
	assert_float(OutcomeBanner.drop(_screen.get_banner().time)).is_equal(0.0)
	assert_bool(_screen._backdrop.is_processing()).is_false()


func test_outcome_banner_is_gold_for_a_win_and_a_new_endless_best_only() -> void:
	_screen._show(MissionOutcomeScreen.Mode.DEFEAT)
	assert_bool(_screen.get_banner().bright).is_false()
	_screen._show(MissionOutcomeScreen.Mode.VICTORY)
	assert_bool(_screen.get_banner().bright).is_true()
	_screen._endless = true
	_screen._endless_best_before = 4
	_screen._stats.waves_cleared = 5
	_screen._show(MissionOutcomeScreen.Mode.DEFEAT)
	assert_bool(_screen.get_banner().bright).is_true()
	_screen._stats.waves_cleared = 4
	_screen._show(MissionOutcomeScreen.Mode.DEFEAT)
	assert_bool(_screen.get_banner().bright).is_false()


## The fullest panel there can be still has its buttons on a 720 px screen.
func test_outcome_panel_with_a_full_tray_and_long_news_fits_the_screen() -> void:
	for item_id: StringName in GGameDataRegistry.get_all_item_definitions():
		GEventBus.item_added.emit(String(item_id), "Material", 12)
	_screen._stars_earned = 3
	for i: int in 14:
		_screen._unlock_lines.append("New map unlocked: The Foothills")
	_screen._show(MissionOutcomeScreen.Mode.VICTORY)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_float((_screen.get_node("Root/Center/Panel") as Control).size.y).is_less(700.0)


func test_victory_names_a_better_rating_and_what_the_bag_refused() -> void:
	_screen._stars_before = 1
	_screen._stars_earned = 3
	_screen._rating_improved = true
	_screen._on_item_pickup_rejected("iron_ore", "material", 2, "full")
	var won: PackedStringArray = _screen.outcome_lines(MissionOutcomeScreen.Mode.VICTORY)
	assert_array(won).contains([tr("OUTCOME_BEST_RATING") % [3, 1], tr("OUTCOME_LEFT_BEHIND") % 2])
	var lost: PackedStringArray = _screen.outcome_lines(MissionOutcomeScreen.Mode.DEFEAT)
	assert_array(lost).not_contains([tr("OUTCOME_BEST_RATING") % [3, 1]])


func test_daily_run_names_its_twists() -> void:
	_screen._twists = [&"stampede"]
	assert_array(_screen.outcome_lines(MissionOutcomeScreen.Mode.DEFEAT)).contains(
			[tr("OUTCOME_TWISTS") % tr("TWIST_STAMPEDE_NAME")])


func test_skipping_the_reveal_shows_every_news_line() -> void:
	_screen._on_merchant_arrived()
	_screen._show(MissionOutcomeScreen.Mode.DEFEAT)
	_screen.skip_reveal()
	assert_int(_screen._unlock_label.visible_characters).is_equal(-1)

## Integration tests for MissionSelectScreen (src/gameplay/ui/
## mission_select_screen), the browsing/configuring content of MissionScene's
## shell. Exercises the screen against mission-select.md's UI Requirements:
## mission list, difficulty/modifiers panel (progressive disclosure), and
## the persistent launch bar's lightweight arm/confirm two-step.
##
## Uses the real GMissionSelect Autoload (screen's own @export defaults to
## it) and the real GGameDataRegistry-loaded mission catalogue
## (assets/data/missions/entries/ — "the_gap" and "the_narrows").
extends GdUnitTestSuite

const MISSION_THE_GAP: String = "the_gap"

var _runner: GdUnitSceneRunner
var _screen: Control


func before_test() -> void:
	GMissionSelect.reset_to_defaults()
	GMissionSelect._restore_completed = true
	# Most tests here are not about campaign unlocks; the lock tests below
	# turn locks back on and rebuild the screen.
	GMissionSelect.campaign_locks_enabled = false
	_runner = scene_runner("res://src/gameplay/ui/mission_select_screen/MissionSelectScreen.tscn")
	_screen = _runner.scene() as Control


func after_test() -> void:
	GMissionSelect.campaign_locks_enabled = true
	GMissionSelect.reset_to_defaults()


func _rebuild_with_locks(completions: Array) -> void:
	GMissionSelect.campaign_locks_enabled = true
	for completion: Array in completions:
		GMissionSelect.record_completion(completion[0], completion[1], 100.0)
	_runner = scene_runner("res://src/gameplay/ui/mission_select_screen/MissionSelectScreen.tscn")
	_screen = _runner.scene() as Control


func test_campaign_locked_map_card_is_disabled_and_names_its_prerequisite() -> void:
	_rebuild_with_locks([])

	var foothills: Button = _screen.call("get_mission_button", "the_foothills")
	assert_bool(foothills.disabled).is_true()
	assert_str(foothills.text).contains(tr("MISSION_SELECT_LOCKED_WIN") % "The Gap")
	assert_str(foothills.tooltip_text).is_equal(tr("MISSION_SELECT_LOCKED") % "The Gap")
	assert_bool((_screen.call("get_mission_button", "the_gap") as Button).disabled).is_false()


func test_campaign_locked_tiers_are_disabled_and_ignore_presses() -> void:
	_rebuild_with_locks([])
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)

	var hard: Button = _screen.call("get_tier_button", 2)
	assert_bool(hard.disabled).is_true()
	_screen.call("_on_tier_pressed", 2)
	assert_int(GMissionSelect.difficulty_tier).is_equal(1)
	assert_bool((_screen.call("get_ascension_button") as Button).visible).is_false()


func test_campaign_ascension_button_appears_after_brutal_and_cycles_ranks() -> void:
	_rebuild_with_locks([[MISSION_THE_GAP, 4]])  # Brutal + Ascension 1 cleared -> ranks 1-2 open
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)
	var ascension: Button = _screen.call("get_ascension_button")
	assert_bool(ascension.visible).is_true()

	_screen.call("_on_ascension_pressed")
	assert_int(GMissionSelect.difficulty_tier).is_equal(5)  # first press: highest open rank
	assert_str(ascension.text).is_equal(tr("MISSION_SELECT_TIER_ASCENSION") % 2)
	_screen.call("_on_ascension_pressed")
	assert_int(GMissionSelect.difficulty_tier).is_equal(4)  # wraps to rank 1


## 2026-11-03 tidy: a fully cleared card used to wrap to five lines of raw
## per-tier seconds under the medallion. Now: name + one status line.
func test_mission_select_dev_unlock_tag_follows_dev_switch() -> void:
	assert_bool((_screen.call("get_dev_unlock_tag") as Label).visible).is_false()

	GMissionSelect.dev_unlock_active = true
	_runner = scene_runner("res://src/gameplay/ui/mission_select_screen/MissionSelectScreen.tscn")
	_screen = _runner.scene() as Control
	GMissionSelect.dev_unlock_active = false

	var tag: Label = _screen.call("get_dev_unlock_tag")
	assert_bool(tag.visible).is_true()
	assert_str(tag.text).is_equal(tr("MISSION_SELECT_DEV_UNLOCK"))


func test_mission_card_cleared_card_shows_highest_tier_on_two_lines() -> void:
	_rebuild_with_locks([[MISSION_THE_GAP, 1], [MISSION_THE_GAP, 2], [MISSION_THE_GAP, 3], [MISSION_THE_GAP, 5]])

	var gap: Button = _screen.call("get_mission_button", MISSION_THE_GAP)
	var lines: PackedStringArray = gap.text.split("\n")
	assert_int(lines.size()).is_equal(2)
	# Non-breaking space keeps the rank number with its word on the narrow card.
	assert_str(lines[1]).is_equal(tr("MISSION_SELECT_CLEARED") % (tr("MISSION_SELECT_TIER_ASCENSION") % 2).replace(" ", " "))
	var foothills: Button = _screen.call("get_mission_button", "the_foothills")
	assert_str(foothills.text.split("\n")[1]).is_equal(tr("MISSION_SELECT_NOT_CLEARED"))


func test_mission_select_best_time_label_follows_selected_tier() -> void:
	GMissionSelect.record_completion(MISSION_THE_GAP, 1, 200.0)
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)
	var label: Label = _screen.call("get_best_time_label")
	assert_str(label.text).is_equal(tr("MISSION_SELECT_BEST_TIME") % [tr("MISSION_SELECT_TIER_NORMAL"), "3:20"])

	_screen.call("_on_tier_pressed", 2)
	assert_str(label.text).is_equal(tr("MISSION_SELECT_BEST_TIME_NONE") % tr("MISSION_SELECT_TIER_HARD"))


func test_mission_select_format_best_time_is_minutes_and_seconds() -> void:
	var screen_script: GDScript = load("res://src/gameplay/ui/mission_select_screen/mission_select_screen.gd")
	assert_str(screen_script.call("format_best_time", 200.0)).is_equal("3:20")
	assert_str(screen_script.call("format_best_time", 59.6)).is_equal("1:00")
	assert_str(screen_script.call("format_best_time", 0.0)).is_equal("0:00")
	assert_str(screen_script.call("format_best_time", 3725.0)).is_equal("62:05")


# ---------------------------------------------------------------------------
# Mission list
# ---------------------------------------------------------------------------

## Player-reported 2026-08-16: "a lot of grey area" -- this screen had no
## background fill at all, rendering on Godot's raw default clear color.
## Fix: a UI_CHROME-filled Background ColorRect (same token every other
## screen-space chrome in this project uses).
func test_background_uses_ui_chrome_color() -> void:
	var color: Color = _screen.call("get_background_color")
	assert_bool(color.is_equal_approx(ShellChromeStyle.UI_CHROME)).is_true()


func test_mission_list_contains_both_authored_missions() -> void:
	assert_object(_screen.call("get_mission_button", "the_gap")).is_not_null()
	assert_object(_screen.call("get_mission_button", "the_narrows")).is_not_null()


func test_pressing_a_mission_selects_it_and_enters_configuring() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)

	assert_int(GMissionSelect.state).is_equal(MissionSelect.State.CONFIGURING)
	assert_str(GMissionSelect.get_current_mission_id()).is_equal(MISSION_THE_GAP)


# ---------------------------------------------------------------------------
# Config panel — progressive disclosure (empty until a mission is selected)
# ---------------------------------------------------------------------------

func test_config_panel_hidden_before_any_mission_is_selected() -> void:
	var config_panel: Control = _screen.get_node("MainLayout/TopRow/RightPanel/ConfigPanel") as Control
	assert_bool(config_panel.visible).is_false()


func test_config_panel_visible_after_selecting_a_mission() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)

	var config_panel: Control = _screen.get_node("MainLayout/TopRow/RightPanel/ConfigPanel") as Control
	assert_bool(config_panel.visible).is_true()


## Regression (2026-12-05): The Foothills' three-line objective plus a
## six-monster roster made the details column taller than the 720p window,
## so the whole screen grew and shifted up when the mission was picked. The
## details now scroll inside the panel and the layout fits the window.
func test_mission_select_long_mission_details_fit_the_720p_window() -> void:
	# Arrange
	_screen.size = Vector2(1280.0, 720.0)
	await _runner.simulate_frames(2)

	# Act
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", "the_foothills")
	await _runner.simulate_frames(3)

	# Assert
	var layout: Control = _screen.get_node("MainLayout") as Control
	assert_float(layout.get_combined_minimum_size().y).is_less_equal(720.0 - 32.0)
	@warning_ignore("unsafe_method_access")
	var scroll: ScrollContainer = _screen.call("get_config_scroll") as ScrollContainer
	assert_object(scroll).is_not_null()
	assert_bool(scroll.follow_focus).is_true()
	assert_int(scroll.horizontal_scroll_mode).is_equal(ScrollContainer.SCROLL_MODE_DISABLED)
	var back: Control = _screen.get_node("MainLayout/TopRow/RightPanel/ConfigPanel/BackButton") as Control
	assert_bool(scroll.is_ancestor_of(back)).is_false()


func test_pressing_a_tier_sets_difficulty_tier() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_tier_pressed", 3)

	assert_int(GMissionSelect.difficulty_tier).is_equal(3)


func test_pressing_a_modifier_cycles_through_its_3_steps() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_modifier_pressed", &"extend_waves")
	assert_float(GMissionSelect.get_run_modifier_value(&"extend_waves")).is_equal(1.0)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_modifier_pressed", &"extend_waves")
	assert_float(GMissionSelect.get_run_modifier_value(&"extend_waves")).is_equal(2.0)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_modifier_pressed", &"extend_waves")
	assert_float(GMissionSelect.get_run_modifier_value(&"extend_waves")).is_equal(0.0)  # wraps back to OFF


func test_back_button_returns_to_browsing() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_back_pressed")

	assert_int(GMissionSelect.state).is_equal(MissionSelect.State.BROWSING)


# ---------------------------------------------------------------------------
# Launch bar — lightweight arm/confirm two-step (never a modal)
# ---------------------------------------------------------------------------

func test_first_launch_press_arms_without_confirming() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_launch_pressed")

	assert_bool(_screen.call("is_launch_armed")).is_true()
	assert_int(GMissionSelect.state).is_equal(MissionSelect.State.CONFIGURING)  # not yet LAUNCHED


func test_second_launch_press_actually_confirms() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_launch_pressed")  # arm

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_launch_pressed")  # confirm

	assert_int(GMissionSelect.state).is_equal(MissionSelect.State.LAUNCHED)


func test_pressing_any_other_control_while_armed_silently_disarms() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_launch_pressed")  # arm
	assert_bool(_screen.call("is_launch_armed")).is_true()

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_tier_pressed", 2)  # any other control

	assert_bool(_screen.call("is_launch_armed")).is_false()


func test_launch_press_with_no_mission_selected_is_a_no_op() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_launch_pressed")

	assert_bool(_screen.call("is_launch_armed")).is_false()
	assert_int(GMissionSelect.state).is_equal(MissionSelect.State.BROWSING)


# ---------------------------------------------------------------------------
# Room-hosting-style contract (this screen's shell, mission_scene.gd, calls
# this the same way RoomHost/ScreenHost do for their own hosted content)
# ---------------------------------------------------------------------------

func test_disconnect_own_subscriptions_is_safe_to_call() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("disconnect_own_subscriptions")
	assert_bool(true).is_true()


# Daily Challenge (design/quick-specs/daily-challenge-2026-11-04.md)
func test_daily_card_is_first_and_selects_todays_setup() -> void:
	_rebuild_with_locks([])
	var daily: Button = _screen.call("get_daily_button")
	assert_object(daily).is_not_null()
	assert_int(daily.get_index()).is_equal(0)
	assert_str(daily.text).contains(tr("MISSION_SELECT_DAILY_TITLE"))
	assert_str(daily.text).contains("The Gap")

	_screen.call("_on_daily_pressed")

	assert_bool(GMissionSelect.is_daily_selected()).is_true()
	var rules: Label = _screen.call("get_twists_label")
	assert_bool(rules.visible).is_true()
	for twist: StringName in GMissionSelect.get_twists():
		assert_str(daily.text).contains(tr(RunTwists.name_key(twist)))
		assert_str(rules.text).contains(tr(RunTwists.desc_key(twist)))
	assert_bool(daily.button_pressed).is_true()
	assert_bool((_screen.call("get_mission_button", MISSION_THE_GAP) as Button).button_pressed).is_false()


# Campaign map (design/quick-specs/campaign-map-2026-12-26.md)
func test_campaign_map_road_reaches_the_newest_open_map() -> void:
	_rebuild_with_locks([[MISSION_THE_GAP, 1], ["the_foothills", 2]])

	var map: CampaignMap = _screen.call("get_campaign_map")
	assert_int(map.get_open_count()).is_equal(3)
	assert_object(map.get_next_stop()).is_same(_screen.call("get_mission_button", "the_narrows"))


func test_campaign_map_progress_counts_each_map_once_with_its_best_stars() -> void:
	GMissionSelect.record_completion("the_foothills", 1, 100.0, 2)
	GMissionSelect.record_completion(MISSION_THE_GAP, 1, 100.0, 3)
	GMissionSelect.record_completion(MISSION_THE_GAP, 2, 100.0, 1)
	_rebuild_with_locks([])

	var label: Label = _screen.call("get_progress_label")
	assert_str(label.text).is_equal(tr("MISSION_SELECT_PROGRESS") % [2, 12, 5, 36])


func test_campaign_map_stops_stay_on_the_map_and_never_overlap() -> void:
	_screen.size = Vector2(1280.0, 720.0)
	await _runner.simulate_frames(3)

	var map: CampaignMap = _screen.call("get_campaign_map")
	var rects: Array[Rect2] = []
	for mission_id: String in GGameDataRegistry.get_all_mission_entries():
		rects.append((_screen.call("get_mission_button", mission_id) as Control).get_rect())
	for i: int in rects.size():
		assert_bool(Rect2(Vector2.ZERO, map.size).encloses(rects[i])).is_true()
		for j: int in i:
			assert_bool(rects[i].intersects(rects[j])).override_failure_message("%s overlaps %s" % [rects[i], rects[j]]).is_false()


func test_campaign_map_stop_keeps_its_size_with_the_longest_status() -> void:
	_rebuild_with_locks([[MISSION_THE_GAP, DifficultyRewards.MAX_TIER]])
	await _runner.simulate_frames(2)

	assert_vector((_screen.call("get_mission_button", MISSION_THE_GAP) as Control).size).is_equal(CampaignStop.STOP_SIZE)


func test_campaign_map_arrow_keys_step_to_the_neighbouring_stop() -> void:
	_screen.size = Vector2(1280.0, 720.0)
	await _runner.simulate_frames(3)

	var neighbour: Callable = func(mission_id: String, side: Side) -> StringName:
		var stop: Control = _screen.call("get_mission_button", mission_id)
		return stop.get_node(stop.get_focus_neighbor(side)).name
	assert_str(neighbour.call("the_gap", SIDE_RIGHT)).is_equal("Mission_the_foothills")
	assert_str(neighbour.call("the_foothills", SIDE_LEFT)).is_equal("Mission_the_gap")
	assert_str(neighbour.call("the_hollow", SIDE_TOP)).is_equal("Mission_the_mirefen")
	assert_str(neighbour.call("the_broodwarrens", SIDE_TOP)).is_equal("Mission_the_shardplain")
	assert_str(neighbour.call("the_ashfields", SIDE_BOTTOM)).is_equal("Mission_the_hollow")


func test_campaign_map_uncleared_stop_shows_no_stars() -> void:
	_rebuild_with_locks([[MISSION_THE_GAP, 1]])

	var stars_on: Callable = func(mission_id: String) -> int:
		return (_screen.call("get_mission_button", mission_id) as Control).find_children("*", "StarRow", true, false).size()
	assert_int(stars_on.call(MISSION_THE_GAP)).is_equal(1)
	assert_int(stars_on.call("the_foothills")).is_equal(0)


func test_campaign_map_road_passes_through_every_stop() -> void:
	var points := PackedVector2Array([Vector2(0, 0), Vector2(100, 40), Vector2(200, 0)])

	var road: PackedVector2Array = CampaignMap.road_through(points)

	assert_int(road.size()).is_equal(2 * CampaignMap.STEPS_PER_LEG + 1)
	for i: int in points.size():
		assert_vector(road[i * CampaignMap.STEPS_PER_LEG]).is_equal_approx(points[i], Vector2(0.01, 0.01))


func test_tier_above_normal_says_what_it_adds() -> void:
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)
	var rules: Label = _screen.call("get_twists_label")
	_screen.call("_on_tier_pressed", 1)
	assert_str(rules.text).not_contains("1.35")
	_screen.call("_on_tier_pressed", 2)
	assert_str(rules.text).contains(tr("MISSION_SELECT_TIER_EFFECT") % ["1.35", "1.3"])


func test_run_modifiers_say_what_they_do() -> void:
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)
	_screen.call("_on_modifier_pressed", &"extend_waves")
	_screen.call("_on_modifier_pressed", &"difficulty_growth_boost")
	assert_str((_screen.find_child("IntelWaves", true, false) as Label).text).is_equal(tr("MISSION_SELECT_INTEL_WAVES") % 9)
	assert_str((_screen.find_child("Modifier_difficulty_growth_boost", true, false) as Button).text) \
			.contains(tr("RUN_MODIFIER_GROWTH_EFFECT") % 3)


func test_the_next_closed_map_says_what_opens_it_and_later_ones_only_that_they_are_locked() -> void:
	_rebuild_with_locks([])
	var texts: Array[String] = []
	for entry: MissionEntry in MapLore.maps():
		texts.append((_screen.call("get_mission_button", entry.mission_id) as Button).text)
	assert_str(texts[1]).contains(tr("MISSION_SELECT_LOCKED_WIN") % "The Gap")
	assert_str(texts[3]).contains(tr("MISSION_SELECT_LOCKED_SHORT"))


func test_map_finds_name_the_stories_still_missing() -> void:
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(MISSION_THE_GAP)
	var lines: String = "\n".join(_screen.call("map_finds", entry))
	assert_str(lines).contains(MapLore.how(entry, MapLore.Page.PLACE))


func test_every_map_has_a_medallion_of_its_own() -> void:
	var seen: Dictionary = {}
	for entry: MissionEntry in MapLore.maps():
		assert_object(entry.icon).is_not_null()
		seen[entry.icon] = true
	assert_int(seen.size()).is_equal(MapLore.maps().size())

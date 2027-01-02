## Sanctuary town buildings (docs/superpowers/specs/2026-10-07-sanctuary-town-
## buildings-design.md): SanctuaryProgress scoring/tiers, TownBuildingView's
## placeholder growth and tier art, the 7 building data files, and the
## Overview diorama wiring (click opens the tab, Castle inert, info line).
extends GdUnitTestSuite

const BUILDINGS_DIR := "res://assets/data/sanctuary_buildings/"

var _runner: GdUnitSceneRunner
var _shell: SanctuaryUI


func _make_resource(target: StringName = &"ROOM_MENAGERIE") -> SanctuaryBuildingResource:
	var res := SanctuaryBuildingResource.new()
	res.building_id = &"test_building"
	res.name_key = "SANCTUARY_BUILDING_MENAGERIE"
	res.hint_key = "SANCTUARY_BUILDING_MENAGERIE_HINT"
	res.target_state = target
	res.position = Vector2(200, 300)
	res.footprint = Vector2(100, 120)
	return res


func _make_view(res: SanctuaryBuildingResource) -> TownBuildingView:
	var view: TownBuildingView = auto_free(TownBuildingView.new())
	view.setup(res)
	add_child(view)
	return view


func _open_shell() -> void:
	TabStrip.reset_onboarding_flag_for_tests()
	_runner = scene_runner("res://src/presentation/sanctuary_ui/SanctuaryUI.tscn")
	@warning_ignore("unsafe_cast")
	_shell = _runner.scene() as SanctuaryUI


## A pressed building reacts for a beat before its room opens.
func _wait_out_the_beat() -> void:
	await get_tree().create_timer(0.5).timeout


func _town_view(id: StringName) -> TownBuildingView:
	return _shell.get_diorama().call("get_town_building", id) as TownBuildingView


# ---------------------------------------------------------------------------
# SanctuaryProgress (spec §2-3)
# ---------------------------------------------------------------------------

func test_tier_for_thresholds_at_each_20_percent() -> void:
	assert_int(SanctuaryProgress.tier_for(0.0)).is_equal(1)
	assert_int(SanctuaryProgress.tier_for(0.19)).is_equal(1)
	assert_int(SanctuaryProgress.tier_for(0.2)).is_equal(2)
	assert_int(SanctuaryProgress.tier_for(0.4)).is_equal(3)
	assert_int(SanctuaryProgress.tier_for(0.6)).is_equal(4)
	assert_int(SanctuaryProgress.tier_for(0.8)).is_equal(5)
	assert_int(SanctuaryProgress.tier_for(1.0)).is_equal(5)


func test_tier_for_clamps_out_of_range_scores() -> void:
	assert_int(SanctuaryProgress.tier_for(-0.5)).is_equal(1)
	assert_int(SanctuaryProgress.tier_for(3.0)).is_equal(5)


func test_scores_are_0_to_1_and_castle_is_the_mean_of_the_six() -> void:
	var scores: Dictionary[StringName, float] = SanctuaryProgress.scores(get_tree())
	var total: float = 0.0
	for id: StringName in SanctuaryProgress.BUILDING_IDS:
		assert_bool(scores.has(id)).override_failure_message("missing score %s" % id).is_true()
		assert_float(scores[id]).is_between(0.0, 1.0)
		total += scores[id]
	assert_float(scores[&"castle"]).is_equal_approx(total / 6.0, 0.0001)


func test_missing_scene_systems_score_zero_not_error() -> void:
	# No Crafting/EquipmentForge in a null tree: those terms are 0.
	assert_float(SanctuaryProgress.blacksmith(null)).is_equal(0.0)
	assert_float(SanctuaryProgress.armoury(null)).is_between(0.0, 0.5)


# ---------------------------------------------------------------------------
# Building data (spec §4)
# ---------------------------------------------------------------------------

func test_seven_building_files_validate_and_target_real_tabs() -> void:
	var ids: Array[StringName] = []
	for file: String in DirAccess.get_files_at(BUILDINGS_DIR):
		if not file.ends_with(".tres"):
			continue
		var res: SanctuaryBuildingResource = load(BUILDINGS_DIR + file)
		assert_array(res.validate()).override_failure_message("%s: %s" % [file, res.validate()]).is_empty()
		ids.append(res.building_id)
		if res.building_id == &"castle":
			assert_str(String(res.target_state)).is_empty()
		else:
			assert_bool(TabStrip.TAB_TARGETS.has(res.target_state)) \
				.override_failure_message("%s targets unknown tab %s" % [file, res.target_state]).is_true()
	assert_int(ids.size()).is_equal(7)
	for id: StringName in SanctuaryProgress.BUILDING_IDS:
		assert_bool(ids.has(id)).override_failure_message("no data file for %s" % id).is_true()
	assert_bool(ids.has(&"castle")).is_true()


# ---------------------------------------------------------------------------
# TownBuildingView (spec §4)
# ---------------------------------------------------------------------------

func test_view_is_placed_bottom_centre_on_its_data_position() -> void:
	var view := _make_view(_make_resource())
	assert_vector(view.position + Vector2(view.size.x * 0.5, view.size.y)).is_equal(Vector2(200, 300))
	assert_int(view.focus_mode).is_equal(Control.FOCUS_ALL)


func test_placeholder_grows_with_tier_and_fills_the_footprint_at_tier_5() -> void:
	var view := _make_view(_make_resource())
	view.set_progress(0.0)
	var tier_1_height: float = view.placeholder_height()
	view.set_progress(0.45)
	var tier_3_height: float = view.placeholder_height()
	view.set_progress(1.0)
	assert_float(tier_3_height).is_greater(tier_1_height)
	assert_float(view.placeholder_height()).is_greater(tier_3_height)
	assert_float(view.placeholder_height()).is_equal_approx(view.size.y, 0.001)


func test_set_progress_reports_only_tier_rises() -> void:
	var view := _make_view(_make_resource())
	assert_bool(view.set_progress(0.1)).is_false()  # still tier 1
	assert_bool(view.set_progress(0.45)).is_true()  # 1 -> 3
	assert_int(view.tier).is_equal(3)
	assert_bool(view.set_progress(0.3)).is_false()  # drop to 2 is not a rise
	assert_int(view.tier).is_equal(2)


func test_tier_texture_replaces_the_placeholder_without_code_change() -> void:
	var res := _make_resource()
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	res.tier_textures[2] = ImageTexture.create_from_image(image)
	var view := _make_view(res)
	var art: TextureRect = view.get_node("Art")
	view.set_progress(0.1)
	assert_bool(view.has_tier_art()).is_false()
	assert_bool(art.visible).is_false()
	view.set_progress(0.45)
	assert_bool(view.has_tier_art()).is_true()
	assert_bool(art.visible).is_true()
	assert_object(art.texture).is_same(res.tier_textures[2])


# ---------------------------------------------------------------------------
# Overview diorama wiring (spec §4, acceptance 1/3/4)
# ---------------------------------------------------------------------------

func test_overview_shows_all_seven_buildings_and_no_old_castle_card() -> void:
	_open_shell()
	var ids: Array[StringName] = SanctuaryProgress.BUILDING_IDS.duplicate()
	ids.append(&"castle")
	for id: StringName in ids:
		assert_object(_town_view(id)).override_failure_message("no view for %s" % id).is_not_null()
	var town: Node = _shell.get_diorama().find_child("Town", true, false)
	assert_int(town.get_child_count()).is_equal(12)  # and the bounty board, the merchant, the Trophy Court, the creatures' and the villagers' buttons


func test_clicking_a_building_opens_its_tab() -> void:
	_open_shell()
	_town_view(&"menagerie").pressed.emit()
	await _wait_out_the_beat()
	assert_that(_shell.get_active_state()).is_equal(&"ROOM_MENAGERIE")
	_shell.set_active_state(&"OVERVIEW")
	_town_view(&"keep").pressed.emit()
	await _wait_out_the_beat()
	assert_that(_shell.get_active_state()).is_equal(&"ROOM_DEFENSE_BUILDING")


func test_seers_tower_routes_to_loadout_and_castle_emits_nothing() -> void:
	_open_shell()
	var emitted: Array[StringName] = []
	_shell.get_diorama().connect(&"building_selected", func(t: StringName) -> void: emitted.append(t))
	_town_view(&"castle").pressed.emit()
	await _wait_out_the_beat()
	assert_array(emitted).is_empty()
	# Inspect the emitted target rather than letting it start the real
	# Loadout scene transition inside a test.
	_shell.get_diorama().disconnect(&"building_selected", _shell.get_tab_strip_for_test().select_target)
	_town_view(&"seers_tower").pressed.emit()
	await _wait_out_the_beat()
	assert_array(emitted).contains_exactly([&"DEPARTING_TO_LOADOUT"])


func test_tab_strip_select_target_ignores_unknown_targets() -> void:
	_open_shell()
	_shell.get_tab_strip_for_test().select_target(&"NOT_A_TAB")
	assert_that(_shell.get_active_state()).is_equal(&"OVERVIEW")


func test_info_line_follows_hover_then_returns_to_prompt() -> void:
	_open_shell()
	var info: Label = _shell.get_diorama().find_child("TownInfo", true, false)
	var prompt: String = info.text
	_town_view(&"blacksmith").mouse_entered.emit()
	assert_str(info.text).is_not_equal(prompt)
	assert_str(info.text).contains(tr("SANCTUARY_BUILDING_BLACKSMITH"))
	_town_view(&"blacksmith").mouse_exited.emit()
	assert_str(info.text).is_equal(prompt)


func test_tier_art_hit_area_and_name_follow_the_visible_building() -> void:
	# 10x10 art, only the bottom-centre 4x4 opaque (a small low-tier building
	# on the shared padded canvas).
	var res := _make_resource()
	res.footprint = Vector2(100, 100)
	var image := Image.create(10, 10, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(3, 6, 4, 4), Color.WHITE)
	res.tier_textures[0] = ImageTexture.create_from_image(image)
	var view := _make_view(res)
	view.set_progress(0.0)
	assert_bool(view._has_point(Vector2(50, 80))).is_true()
	assert_bool(view._has_point(Vector2(5, 5))).is_false()  # transparent sky above it
	var label: Label = view.get_node("NameLabel")
	assert_float(label.position.y).is_greater_equal(view.size.y)


# ---------------------------------------------------------------------------
# Building reactions (building-reactions-2026-12-26.md)
# ---------------------------------------------------------------------------

func test_pressed_building_reacts_first_and_opens_its_room_after_the_beat() -> void:
	_open_shell()
	_town_view(&"blacksmith").pressed.emit()
	assert_bool(_town_view(&"blacksmith").is_reacting()).is_true()
	assert_that(_shell.get_active_state()).is_equal(&"OVERVIEW")
	await _wait_out_the_beat()
	assert_that(_shell.get_active_state()).is_equal(&"ROOM_EQUIPMENT_FORGE")
	assert_bool(_town_view(&"blacksmith").is_reacting()).is_false()
	assert_vector(_town_view(&"blacksmith").scale).is_equal(Vector2.ONE)


func test_second_press_during_the_beat_opens_the_room_at_once() -> void:
	_open_shell()
	_town_view(&"blacksmith").pressed.emit()
	_town_view(&"blacksmith").pressed.emit()
	assert_that(_shell.get_active_state()).is_equal(&"ROOM_EQUIPMENT_FORGE")


func test_side_tab_during_the_beat_drops_the_waiting_room() -> void:
	_open_shell()
	_town_view(&"blacksmith").pressed.emit()
	_shell.get_tab_strip_for_test().select_target(&"ROOM_MENAGERIE")
	await _wait_out_the_beat()
	assert_that(_shell.get_active_state()).is_equal(&"ROOM_MENAGERIE")


func test_pressing_another_building_during_the_beat_opens_that_one() -> void:
	_open_shell()
	_town_view(&"blacksmith").pressed.emit()
	_town_view(&"menagerie").pressed.emit()
	await _wait_out_the_beat()
	assert_that(_shell.get_active_state()).is_equal(&"ROOM_MENAGERIE")


func test_castle_puts_on_its_show_and_stays_in_the_town() -> void:
	_open_shell()
	_town_view(&"castle").pressed.emit()
	assert_bool(_town_view(&"castle").is_reacting()).is_true()
	await _wait_out_the_beat()
	assert_that(_shell.get_active_state()).is_equal(&"OVERVIEW")


func test_reduced_motion_opens_at_once_without_a_show() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	_open_shell()
	_town_view(&"blacksmith").pressed.emit()
	var state: StringName = _shell.get_active_state()
	var reacted: bool = _town_view(&"blacksmith").is_reacting()
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)
	assert_that(state).is_equal(&"ROOM_EQUIPMENT_FORGE")
	assert_bool(reacted).is_false()


func test_every_building_has_a_show_that_ends_and_a_sound_of_its_own() -> void:
	var map: AudioCueMap = load("res://assets/data/audio/audio_cue_map.tres")
	var streams: Dictionary[StringName, AudioStream] = {}
	for entry: AudioCueEntry in map.entries:
		streams[entry.event_name] = entry.stream
	var reaction: TownBuildingReaction = auto_free(TownBuildingReaction.new())
	add_child(reaction)
	var ids: Array[StringName] = SanctuaryProgress.BUILDING_IDS.duplicate()
	ids.append(&"castle")
	for id: StringName in ids:
		assert_object(streams.get(StringName("town_building_%s" % id))) \
			.override_failure_message("no sound for %s" % id).is_not_null()
		reaction.play(id, Rect2(0, 0, 120, 120))
		assert_float(reaction.length_s()).override_failure_message("bad show length for %s" % id).is_between(0.3, 2.5)
		reaction._process(3.0)
		assert_bool(reaction.is_playing()).is_false()


func test_building_press_dispatches_its_cue_instead_of_the_generic_click() -> void:
	var dispatcher: AudioCueDispatcher = auto_free(AudioCueDispatcher.new())
	add_child(dispatcher)
	GEventBus.sanctuary_building_pressed.emit(&"keep")
	assert_that(dispatcher.get_last_played_event()).is_equal(&"town_building_keep")
	var view := _make_view(_make_resource())
	assert_that(UiAudioBinder.cue_for(view.get_meta(UiAudioBinder.META_KEY))).is_equal(&"")


# ---------------------------------------------------------------------------
# 3D models (ADR-0047)
# ---------------------------------------------------------------------------

func test_every_tier_has_a_model_that_fills_more_of_its_footprint() -> void:
	for id: StringName in SanctuaryProgress.BUILDING_IDS + ([&"castle"] as Array[StringName]):
		var view := _make_view(load("res://assets/data/sanctuary_buildings/%s.tres" % id) as SanctuaryBuildingResource)
		var last: float = 0.0
		for tier: int in range(1, SanctuaryProgress.TIER_COUNT + 1):
			view.set_progress((tier - 0.5) / SanctuaryProgress.TIER_COUNT)
			var body: Rect2 = view._body_rect()
			assert_object(view.building.get_tier_mesh(tier)).override_failure_message("%s tier %d" % [id, tier]).is_not_null()
			assert_bool(Rect2(Vector2.ZERO, view.size).grow(2.5).encloses(body)).override_failure_message(
					"%s tier %d covers %s of %s" % [id, tier, body, view.size]).is_true()
			assert_float(body.end.y).is_equal_approx(view.size.y, 2.5)  # its front edge on the plot
			assert_float(body.size.length()).is_greater(last)
			last = body.size.length()


func test_model_stands_in_the_scenery_and_shares_the_buttons_squash() -> void:
	var view := _make_view(load("res://assets/data/sanctuary_buildings/castle.tres") as SanctuaryBuildingResource)
	var scenery := auto_free(Hd2dScenery.new()) as Hd2dScenery
	add_child(scenery)
	view.show_in(scenery)
	view.set_progress(1.0)
	var model: MeshInstance3D = view.get_model()
	assert_object(model.mesh).is_same(view.building.get_tier_mesh(5))
	assert_float(model.position.x).is_equal_approx(view.building.position.x, 0.01)
	assert_bool((view.get_node("Art") as TextureRect).visible).is_false()
	view.scale = Vector2(1.1, 0.9)
	view._process(0.0)
	assert_vector(model.scale).is_equal_approx(Vector3(1.1, 0.9, 1.1), Vector3.ONE * 0.001)


func test_lanes_are_paved_stage_by_stage_with_the_castle() -> void:
	_open_shell()
	var diorama: Control = _shell.get_diorama()
	if diorama._town_backdrop == null:
		diorama._town_backdrop = Hd2dTownBackdrop.new()
		diorama.add_child(diorama._town_backdrop)
	for tier: int in range(1, SanctuaryProgress.TIER_COUNT + 1):
		_town_view(&"castle").set_progress(0.2 * tier - 0.1)
		diorama._refresh_lanes(false)
		assert_float(diorama._town_backdrop.get_lanes()).is_equal(float(tier))


func test_town_sounds_follow_the_time_of_day_and_are_muffled_in_a_room() -> void:
	_open_shell()
	await _runner.simulate_frames(3)
	var diorama: Control = _shell.get_diorama()
	var sounds: TownSounds = diorama.call("get_sounds")
	var daylight: TownDaylight = (diorama.get("_town_backdrop") as Hd2dTownBackdrop).get_daylight()
	assert_object(sounds.get_loop().stream).is_same(daylight.get_target().ambience)
	assert_bool(sounds.get_loop().playing).is_true()
	assert_bool(sounds._indoors).is_false()
	diorama.visible = false
	assert_bool(sounds._indoors).is_true()

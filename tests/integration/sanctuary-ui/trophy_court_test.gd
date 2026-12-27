## The Trophy Court in the Sanctuary town (trophy-court spec 2026-12-27), on the
## real GAchievements, which is put back afterwards.
extends GdUnitTestSuite

const WARLORD: StringName = &"goblin_warlord_boss"
const OGRE: StringName = &"cairn_ogre_boss"

var _runner: GdUnitSceneRunner
var _shell: SanctuaryUI
var _saved: Dictionary
var _maps_before: Dictionary
var _raised: Array[String] = []
var _woken: Array[StringName] = []


func before_test() -> void:
	_saved = GAchievements.get_save_data()
	_maps_before = GMissionSelect.get_save_data()
	GAchievements.reset_to_defaults()
	GMissionSelect.reset_to_defaults()
	_raised.clear()
	_woken.clear()
	GEventBus.trophy_raised.connect(_on_raised)
	GEventBus.trophy_woken.connect(_on_woken)
	TabStrip.reset_onboarding_flag_for_tests()


func after_test() -> void:
	GEventBus.trophy_raised.disconnect(_on_raised)
	GEventBus.trophy_woken.disconnect(_on_woken)
	GAchievements.restore_save_data(_saved)
	GMissionSelect.restore_save_data(_maps_before)


func _on_raised(boss: StringName, metal: int) -> void:
	_raised.append("%s %d" % [boss, metal])


func _on_woken(boss: StringName) -> void:
	_woken.append(boss)


func _open() -> TrophyCourt:
	_runner = scene_runner("res://src/presentation/sanctuary_ui/SanctuaryUI.tscn")
	_shell = _runner.scene() as SanctuaryUI
	return _shell.get_diorama().call("get_trophy_court")


func _defeats(boss: StringName, count: int) -> void:
	GAchievements._set_total(Achievements._tally_key(Achievements.FOE_KILLS, boss), count)


func test_new_player_sees_empty_plinths_that_do_nothing_when_pressed() -> void:
	var court: TrophyCourt = _open()
	assert_int(court.get_statues().get_plinth_count()).is_equal(court.trophies.bosses().size())
	court.get_button(WARLORD).pressed.emit()
	assert_array(_woken).is_empty()
	assert_object(court.get_statues().get_statue(0)).is_null()


func test_new_statue_comes_down_once_and_stays() -> void:
	_defeats(WARLORD, 1)
	var court: TrophyCourt = _open()
	assert_object(court.get_statues().get_statue(0)).is_null()
	await get_tree().create_timer(TrophyCourt.FIRST_WAIT_S + TownTrophies.DROP_SECONDS + 0.4).timeout
	assert_object(court.get_statues().get_statue(0)).is_not_null()
	assert_array(_raised).is_equal(["goblin_warlord_boss 1"])
	court.refresh()
	assert_object(court.get_statues().get_statue(0)).is_not_null()
	assert_array(court.trophies.fresh()).is_empty()


func test_pressed_statue_wakes_and_the_strip_names_it() -> void:
	_defeats(OGRE, 3)
	GAchievements.note_trophy_shown(OGRE, 2)
	var court: TrophyCourt = _open()
	court.get_button(OGRE).pressed.emit()
	assert_array(_woken).is_equal([OGRE])
	assert_int(court.get_statues().get_statue(1).get_attack_count()).is_equal(1)
	var strip: Label = _shell.get_diorama().find_child("TownInfo", true, false)
	assert_str(strip.text).contains("Cairn Ogre")
	court.get_button(OGRE).mouse_exited.emit()
	assert_str(strip.text).is_equal(_shell.get_diorama().call("get_town_prompt"))


func test_court_stands_clear_of_every_building_at_full_size() -> void:
	_open()
	for id: StringName in SanctuaryProgress.BUILDING_IDS:
		var view: TownBuildingView = _shell.get_diorama().call("get_town_building", id)
		view.set_progress(1.0)
		for index: int in 12:
			assert_bool(view.occupied_rect().intersects(TownTrophies.screen_rect(index))) \
					.override_failure_message("%s covers plinth %d" % [id, index]).is_false()


func test_statues_stand_on_their_plinths_inside_the_court() -> void:
	var trophies := BossTrophies.new(GAchievements, GMissionSelect)
	for boss: StringName in trophies.bosses():
		GAchievements.note_trophy_shown(boss, 3)
	var statues: TownTrophies = _open().get_statues()
	for index: int in trophies.bosses().size():
		var box: AABB = statues.get_statue(index).bounds()
		assert_float(box.position.y).is_equal_approx(TownTrophies.PLINTH_TOP * TownTrophies.PLINTH_PX, 0.5)
		assert_float(box.get_center().x).is_equal_approx(TownTrophies.spot(index).x, 0.5)
		assert_float(box.size.x).is_less(TownTrophies.STEP.x)


func test_panel_over_the_town_takes_focus_from_the_plinths() -> void:
	var court: TrophyCourt = _open()
	_shell.get_diorama().call("get_bounty_view").pressed.emit()
	assert_int(court.get_button(WARLORD).focus_mode).is_equal(Control.FOCUS_NONE)
	_shell.get_diorama().call("get_bounty_panel").close()
	assert_int(court.get_button(WARLORD).focus_mode).is_equal(Control.FOCUS_ALL)

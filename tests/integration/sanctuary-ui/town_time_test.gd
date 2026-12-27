## Winning missions moves the Sanctuary's time of day on (town-time spec 2026-12-28),
## on the real GAchievements, which is put back afterwards.
extends GdUnitTestSuite

var _shell: SanctuaryUI
var _saved: Dictionary


func before_test() -> void:
	_saved = GAchievements.get_save_data()
	GAchievements.reset_to_defaults()
	TownDaylight._seen_wins = -1
	TabStrip.reset_onboarding_flag_for_tests()


func after_test() -> void:
	TownDaylight._seen_wins = -1
	GAchievements.restore_save_data(_saved)


func _open(wins: int) -> Control:
	GAchievements._set_total(Achievements.WINS, wins, false)
	_shell = auto_free(load("res://src/presentation/sanctuary_ui/SanctuaryUI.tscn").instantiate())
	add_child(_shell)
	_shell.size = Vector2(1280, 720)
	return _shell.get_diorama()


func _strip(diorama: Control) -> String:
	return (diorama.find_child("TownInfo", true, false) as Label).text


func test_new_player_arrives_at_midday_with_everybody_out() -> void:
	var diorama: Control = _open(0)
	assert_str(_strip(diorama)).contains(tr("TOWN_TIME_DAY"))
	assert_int(_people(diorama)).is_equal(TownVillagers.MIN_VILLAGERS)


func test_night_is_named_and_half_the_people_are_home() -> void:
	var diorama: Control = _open(2)
	assert_str(_strip(diorama)).contains(tr("TOWN_TIME_NIGHT"))
	assert_int(_people(diorama)).is_equal(2)


func test_windows_are_brighter_at_night() -> void:
	var by_day: float = _window_glow(_open(4))
	assert_float(_window_glow(_open(6))).is_greater(by_day)


func test_loading_a_save_brings_its_time_at_once() -> void:
	var diorama: Control = _open(0)
	GAchievements._set_total(Achievements.WINS, 3, false)
	GEventBus.sanctuary_state_restored.emit(0)
	assert_str(_strip(diorama)).contains(tr("TOWN_TIME_MORNING"))
	var light: TownDaylight = diorama._town_backdrop.get_daylight()
	assert_object(light.get_current()).is_same(light.get_target())


func _people(diorama: Control) -> int:
	return diorama._town_backdrop.get_villagers().get_models().size()


func _window_glow(diorama: Control) -> float:
	var view: TownBuildingView = diorama.call("get_town_building", &"castle")
	return (view.get_model().material_override as ShaderMaterial).get_shader_parameter(&"glow_energy")

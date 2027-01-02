## Star ratings (design/quick-specs/mission-stars-2026-12-26.md): what a
## victory is worth, and that only the best rating is kept and saved.
extends GdUnitTestSuite

const MAP: String = "the_gap"
const GATE: Vector2i = Vector2i(19, 5)

var _mission_select: MissionSelect
var _rating: MissionRating


func before_test() -> void:
	_rating = load(MissionRating.PATH)
	_mission_select = MissionSelect.new()
	_launch()


func after_test() -> void:
	_mission_select.free()


## An armed run on Normal, as confirm_launch() leaves it.
func _launch() -> void:
	_mission_select._runtime_mission_id = MAP
	_mission_select._runtime_difficulty_tier = 1
	_mission_select._reset_leaks()
	_mission_select.state = MissionSelect.State.LAUNCHED


func _win_with_leaks(tiers: Array[int]) -> void:
	_launch()
	for tier: int in tiers:
		_mission_select._on_gate_reached(GATE, tier, false)
	_mission_select._on_mission_phase_changed("WAVE_ACTIVE", "MISSION_COMPLETE", 0.0)


func test_rating_stars_follow_leaks_and_bosses() -> void:
	assert_int(_rating.stars_for(0, false)).is_equal(3)
	assert_int(_rating.stars_for(1, false)).is_equal(2)
	assert_int(_rating.stars_for(_rating.two_star_max_leaks, false)).is_equal(2)
	assert_int(_rating.stars_for(_rating.two_star_max_leaks + 1, false)).is_equal(1)
	assert_int(_rating.stars_for(1, true)).is_equal(1)


func test_rating_victory_records_the_attempts_stars() -> void:
	_win_with_leaks([0, 1])
	assert_int(_mission_select.get_last_stars()).is_equal(2)
	assert_int(_mission_select.get_best_stars(MAP, 1)).is_equal(2)
	assert_int(_mission_select.get_best_stars(MAP, 2)).is_equal(0)


func test_rating_best_is_kept_after_a_worse_win() -> void:
	_win_with_leaks([])
	_win_with_leaks([2])
	assert_int(_mission_select.get_last_stars()).is_equal(1)
	assert_int(_mission_select.get_best_stars(MAP, 1)).is_equal(3)


func test_rating_ignores_the_gate_outside_a_run() -> void:
	_mission_select.state = MissionSelect.State.DORMANT_RETRY_ARMED
	_mission_select._on_gate_reached(GATE, 0, false)
	assert_int(_mission_select._runtime_leaks).is_equal(0)


## The real order on the bus: the last leak is what ends the mission.
func test_rating_final_breach_counts_before_the_win_is_recorded() -> void:
	GMissionSelect.reset_to_defaults()
	GMissionSelect._runtime_mission_id = MAP
	GMissionSelect._runtime_difficulty_tier = 1
	GMissionSelect.state = MissionSelect.State.LAUNCHED
	var win: Callable = func(_id: int, _monster: StringName, _tier: int) -> void:
		GMissionSelect._on_mission_phase_changed("WAVE_ACTIVE", "MISSION_COMPLETE", 0.0)
	GEventBus.monster_breached.connect(win)
	GEventBus.gate_reached.emit(GATE, 2, false)
	GEventBus.monster_breached.emit(1, &"goblin", 2)
	GEventBus.monster_breached.disconnect(win)
	assert_int(GMissionSelect.get_last_stars()).is_equal(1)
	GMissionSelect.reset_to_defaults()


func test_rating_survives_a_save_and_old_saves_load_unrated() -> void:
	_win_with_leaks([])
	var data: Dictionary = _mission_select.get_save_data()
	_mission_select.reset_to_defaults()
	assert_bool(_mission_select.restore_save_data(data)).is_true()
	assert_int(_mission_select.get_best_stars(MAP, 1)).is_equal(3)
	(data["completion_ledger"][MAP]["1"] as Dictionary).erase("best_stars")
	assert_bool(_mission_select.restore_save_data(data)).is_true()
	assert_bool(_mission_select.get_completion_record(MAP, 1).completed).is_true()
	assert_int(_mission_select.get_best_stars(MAP, 1)).is_equal(0)


func test_star_row_pop_starts_empty_overshoots_and_settles() -> void:
	assert_float(StarRow.pop_scale(0.0)).is_equal(0.0)
	assert_float(StarRow.pop_scale(StarRow.POP_SECONDS * 0.6)).is_greater(1.0)
	assert_float(StarRow.pop_scale(StarRow.POP_SECONDS)).is_equal(1.0)


func test_star_row_is_shown_on_a_rated_victory_only() -> void:
	var screen: MissionOutcomeScreen = (load("res://src/presentation/mission_outcome/MissionOutcomeScreen.tscn") as PackedScene).instantiate()
	add_child(screen)
	screen._stars_earned = 2
	screen._show(MissionOutcomeScreen.Mode.DEFEAT)
	assert_bool(screen.get_star_row().visible).is_false()
	screen._show(MissionOutcomeScreen.Mode.VICTORY)
	assert_bool(screen.get_star_row().visible).is_true()
	assert_int(screen.get_star_row().stars).is_equal(2)
	screen.free()


func test_losing_a_star_is_announced_once_and_never_in_endless() -> void:
	var select: MissionSelect = auto_free(MissionSelect.new())
	var heard: Array[int] = []
	var listen: Callable = func(stars: int) -> void: heard.append(stars)
	GEventBus.stars_at_stake_changed.connect(listen)
	select.state = MissionSelect.State.LAUNCHED
	select._on_gate_reached(Vector2i.ZERO, 0, false)
	select._on_gate_reached(Vector2i.ZERO, 0, false)
	assert_array(heard).is_equal([2])
	select._reset_leaks()
	select._runtime_modifiers = PackedStringArray([EndlessWaves.MODIFIER_ID])
	select._on_gate_reached(Vector2i.ZERO, 0, false)
	assert_array(heard).is_equal([2])
	GEventBus.stars_at_stake_changed.disconnect(listen)


func test_won_modes_are_kept_in_the_save_and_unknown_ones_dropped() -> void:
	var select: MissionSelect = auto_free(MissionSelect.new())
	select.record_completion("the_gap", 1, 60.0, 3)
	select.get_completion_record("the_gap", 1).won_modes.append(&"night")
	var data: Dictionary = select.get_save_data()
	data["completion_ledger"]["the_gap"]["1"]["won_modes"].append("made_up")
	var loaded: MissionSelect = auto_free(MissionSelect.new())
	loaded.restore_save_data(data)
	assert_array(loaded.get_completion_record("the_gap", 1).won_modes).is_equal([&"night"])

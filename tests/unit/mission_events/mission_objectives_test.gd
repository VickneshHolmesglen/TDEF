## Bonus objectives (design/quick-specs/mission-objectives-2026-12-26.md): when
## each is met or missed, what a win pays, and which one a map offers next.
extends GdUnitTestSuite

const MAP: String = "the_gap"
const Status := MissionObjectives.Status

var _select: MissionSelect
var _gold: SanctuaryGold
var _objectives: MissionObjectives
var _numbers: MissionObjectivesResource


func before_test() -> void:
	_select = auto_free(MissionSelect.new())
	_gold = auto_free(SanctuaryGold.new())
	_numbers = load(MissionObjectives.NUMBERS_PATH)
	_objectives = auto_free(MissionObjectives.new())
	_objectives.mission_select = _select
	_objectives.sanctuary_gold = _gold


## Launches The Gap at the point where it offers `kind`.
func _launch(kind: StringName, modifiers: PackedStringArray = PackedStringArray()) -> void:
	_select._objectives_met[MAP] = _numbers.kinds.find(kind)
	_objectives._on_mission_launched(MAP, modifiers, 1)


func _place(id: int, tower_name: String) -> void:
	var event := TowerPlacedEvent.new()
	event.tower_id = id
	event.display_name = tower_name
	_objectives._on_tower_placed(event)


func _death(source: String) -> MonsterDiedEvent:
	var event := MonsterDiedEvent.new()
	event.kill_source = source
	return event


func test_objectives_every_kind_has_text_and_a_target() -> void:
	assert_int(_numbers.kinds.size()).is_equal(6)
	for kind: StringName in _numbers.kinds:
		assert_bool(_numbers.targets.has(kind)).is_true()
		assert_str(MissionObjectives.describe(kind, _numbers.target_for(kind))) \
				.not_contains("OBJECTIVE_").not_contains("%d")


func test_objectives_few_towers_warns_while_building_and_fails_at_the_wave() -> void:
	_launch(MissionObjectives.FEW_TOWERS)
	for id: int in 5:
		_place(id, "Tower %d" % id)
	assert_int(_objectives.get_status()).is_equal(Status.OPEN)
	_place(5, "One too many")
	assert_int(_objectives.get_status()).is_equal(Status.AT_RISK)
	_objectives._on_tower_removed(5, Vector2i.ZERO, "", "")
	_objectives._on_wave_started(1, 8, 1.0)
	assert_int(_objectives.get_status()).is_equal(Status.OPEN)
	_place(6, "Again")
	_objectives._on_wave_started(2, 8, 1.0)
	assert_int(_objectives.get_status()).is_equal(Status.FAILED)


func test_objectives_mixed_towers_counts_the_most_common_tower() -> void:
	_launch(MissionObjectives.MIXED_TOWERS)
	_place(1, "Archer")
	_place(2, "Archer")
	_place(3, "Cannon")
	assert_int(_objectives.get_progress()).is_equal(2)
	assert_int(_objectives.get_status()).is_equal(Status.OPEN)
	_place(4, "Archer")
	assert_int(_objectives.get_status()).is_equal(Status.AT_RISK)


func test_objectives_hero_kills_count_single_deaths_and_batches() -> void:
	_launch(MissionObjectives.HERO_KILLS)
	_objectives._on_monster_died(_death("hero"))
	_objectives._on_monster_died(_death("tower"))
	assert_int(_objectives.get_progress()).is_equal(1)
	var batch: Array[MonsterDiedEvent] = []
	for i: int in _numbers.target_for(MissionObjectives.HERO_KILLS) - 1:
		batch.append(_death("hero"))
	_objectives._on_monsters_died_batch(batch)
	assert_int(_objectives.get_status()).is_equal(Status.MET)


func test_objectives_hero_health_only_counts_during_waves() -> void:
	_launch(MissionObjectives.HERO_HEALTHY)
	_objectives._on_hero_health_changed(10.0, 100.0)
	assert_int(_objectives.get_status()).is_equal(Status.OPEN)
	_objectives._on_wave_started(1, 8, 1.0)
	_objectives._on_hero_health_changed(50.0, 100.0)
	assert_int(_objectives.get_status()).is_equal(Status.OPEN)
	_objectives._on_hero_health_changed(90.0, 100.0)
	assert_int(_objectives.get_progress()).is_equal(50)
	_objectives._on_hero_health_changed(49.0, 100.0)
	assert_int(_objectives.get_status()).is_equal(Status.FAILED)


func test_objectives_a_destroyed_tower_breaks_no_tower_lost_but_a_sold_one_does_not() -> void:
	_launch(MissionObjectives.NO_TOWER_LOST)
	_place(1, "Archer")
	_place(2, "Archer")
	_objectives._on_tower_removed(1, Vector2i.ZERO, "", "")
	assert_int(_objectives.get_status()).is_equal(Status.OPEN)
	_objectives._on_tower_destroyed(2, Vector2i.ZERO, "", [], "")
	assert_int(_objectives.get_status()).is_equal(Status.FAILED)


func test_objectives_a_met_one_pays_once_and_brings_the_next() -> void:
	_launch(MissionObjectives.EARLY_CALLS)
	for i: int in 3:
		_objectives._on_wave_called_early(i + 2, 5.0, 1.0)
	_objectives._judge_victory()
	_objectives._judge_victory()
	assert_int(_gold.get_balance()).is_equal(60)
	assert_str(_select.get_objective(MAP)).is_equal(String(MissionObjectives.FEW_TOWERS))


func test_objectives_a_missed_one_pays_nothing_and_stays() -> void:
	_launch(MissionObjectives.EARLY_CALLS)
	_objectives._on_wave_called_early(2, 5.0, 1.0)
	_objectives._judge_victory()
	assert_int(_objectives.get_status()).is_equal(Status.FAILED)
	assert_int(_gold.get_balance()).is_equal(0)
	assert_str(_select.get_objective(MAP)).is_equal(String(MissionObjectives.EARLY_CALLS))


## The real order: the last hero kill wins the mission before it is counted.
func test_objectives_the_winning_kill_still_counts() -> void:
	add_child(_objectives)
	_launch(MissionObjectives.HERO_KILLS)
	for i: int in 14:
		_objectives._on_monster_died(_death("hero"))
	_objectives._on_mission_phase_changed("WAVE_ACTIVE", "MISSION_COMPLETE", 0.0)
	_objectives._on_monster_died(_death("hero"))
	await get_tree().process_frame
	assert_int(_gold.get_balance()).is_equal(60)


func test_objectives_endless_has_none() -> void:
	_launch(MissionObjectives.FEW_TOWERS, PackedStringArray([EndlessWaves.MODIFIER_ID]))
	_objectives._judge_victory()
	assert_int(_gold.get_balance()).is_equal(0)


func test_objectives_retry_starts_over() -> void:
	_launch(MissionObjectives.NO_TOWER_LOST)
	_objectives._on_tower_destroyed(2, Vector2i.ZERO, "", [], "")
	_objectives._on_mission_launched(MAP, PackedStringArray(), 1)
	assert_int(_objectives.get_status()).is_equal(Status.OPEN)
	assert_int(_objectives.get_progress()).is_equal(0)


func test_objectives_reward_grows_with_difficulty() -> void:
	assert_int(_numbers.reward_for(1)).is_equal(60)
	assert_int(_numbers.reward_for(3)).is_equal(120)


func test_objectives_met_count_survives_a_save_and_old_saves_load() -> void:
	_select.record_objective(MAP)
	var data: Dictionary = _select.get_save_data()
	_select.reset_to_defaults()
	assert_int(_select.get_objectives_met(MAP)).is_equal(0)
	assert_bool(_select.restore_save_data(data)).is_true()
	assert_int(_select.get_objectives_met(MAP)).is_equal(1)
	data.erase("objectives_met")
	assert_bool(_select.restore_save_data(data)).is_true()
	assert_int(_select.get_objectives_met(MAP)).is_equal(0)


func test_objective_line_names_the_state_in_words() -> void:
	assert_str(ObjectiveLine.line_text(MissionObjectives.FEW_TOWERS, 3, 5, Status.OPEN)) \
			.contains("at most 5 towers").contains("3/5")
	assert_str(ObjectiveLine.line_text(MissionObjectives.FEW_TOWERS, 6, 5, Status.AT_RISK)).contains("sell")
	assert_str(ObjectiveLine.line_text(MissionObjectives.FEW_TOWERS, 6, 5, Status.FAILED)).contains("Missed")

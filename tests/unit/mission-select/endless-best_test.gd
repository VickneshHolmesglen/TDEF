extends GdUnitTestSuite
## Endless mode (design/quick-specs/endless-mode-2026-12-24.md): when it opens,
## the best wave per map and difficulty, milestone shards and the save record.

const MAP: String = "the_gap"  # 8 waves of its own

var _ms: MissionSelect


func before_test() -> void:
	GInventory.reset_to_defaults()
	_ms = MissionSelect.new()
	_ms._restore_completed = true


func after_test() -> void:
	_ms.free()
	GInventory.reset_to_defaults()


func _arm(best_at_launch: int = 0) -> void:
	_ms._runtime_mission_id = MAP
	_ms._runtime_difficulty_tier = 1
	_ms._runtime_modifiers = PackedStringArray([EndlessWaves.MODIFIER_ID])
	_ms._runtime_endless_best = best_at_launch
	_ms.state = MissionSelect.State.LAUNCHED


func test_endless_opens_per_difficulty_once_cleared() -> void:
	_ms.select_mission(MAP)
	_ms.set_endless(true)
	assert_bool(_ms.is_endless_selected()).is_false()
	_ms.record_completion(MAP, 1, 100.0)
	_ms.set_endless(true)
	assert_bool(_ms.is_endless_selected()).is_true()
	_ms.set_difficulty_tier(2)  # open, but not cleared yet
	assert_bool(_ms.is_endless_selected()).is_false()


func test_endless_best_grows_and_beating_it_is_announced_once() -> void:
	var broken: Array[int] = []
	var on_broken := func(_id: String, waves: int) -> void: broken.append(waves)
	GEventBus.endless_record_broken.connect(on_broken)
	_arm()
	_ms._on_wave_completed(1, 0, false)
	_ms._on_wave_completed(2, 0, false)
	assert_array(broken).is_empty()  # a first run has no record to break
	_arm(2)
	for wave: int in [1, 2, 3, 4]:
		_ms._on_wave_completed(wave, 0, false)
	GEventBus.endless_record_broken.disconnect(on_broken)
	assert_array(broken).contains_exactly([3])
	assert_int(_ms.get_endless_best(MAP, 1)).is_equal(4)
	assert_int(_ms.get_endless_best(MAP, 2)).is_equal(0)


func test_endless_normal_run_records_nothing() -> void:
	_arm()
	_ms._runtime_modifiers = PackedStringArray()
	_ms._on_wave_completed(5, 0, false)
	assert_int(_ms.get_endless_best(MAP, 1)).is_equal(0)


func test_endless_milestones_pay_shards_once_ever() -> void:
	_arm()
	for run: int in 2:
		for wave: int in range(1, 19):  # 8 own waves: 13 and 18 are milestones
			_ms._on_wave_completed(wave, 0, false)
	assert_int(GInventory.count_by_material_id(AscensionRewards.SHARD_ITEM_ID)).is_equal(6)


func test_endless_best_round_trips_and_older_or_odd_saves_load() -> void:
	_arm()
	_ms._on_wave_completed(9, 0, false)
	var data: Dictionary = _ms.get_save_data()
	var restored := MissionSelect.new()
	assert_bool(restored.restore_save_data(data)).is_true()
	assert_int(restored.get_endless_best(MAP, 1)).is_equal(9)
	assert_bool(restored.restore_save_data({"completion_ledger": {}})).is_true()
	assert_int(restored.get_endless_best(MAP, 1)).is_equal(0)
	assert_bool(restored.restore_save_data({"completion_ledger": {}, "endless_best": {MAP: {"x": 3, "1": "nine"}}})).is_true()
	assert_int(restored.get_endless_best(MAP, 1)).is_equal(0)
	restored.free()

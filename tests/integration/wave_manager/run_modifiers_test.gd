extends GdUnitTestSuite
## The two run modifiers of Mission Select (mission-select.md Rule 5): extra waves
## ahead of the boss, and waves that grow faster in health and rewards.

const WAVES_DIR: String = "res://assets/data/waves/"
const GAP_WAVES: String = WAVES_DIR + "the_gap_waves.tres"


class _StubGrid extends RefCounted:
	func get_spawn_cells() -> Array[Vector2i]:
		return [Vector2i(0, 0)]


var _wm: WaveManager
var _spy: EventBusSpy
var _tuning: EndlessTuning
var _values: Dictionary[StringName, float] = {}


func before_test() -> void:
	_tuning = load(EndlessTuning.PATH)
	_wm = WaveManager.new()
	add_child(_wm)
	_wm._grid = _StubGrid.new()
	_values.clear()
	_wm.run_modifier_source = func(id: StringName) -> float: return _values.get(id, 0.0)
	_spy = EventBusSpy.new()
	for watched: Signal in [GEventBus.wave_started, GEventBus.monster_spawn_requested]:
		_spy.watch(watched)


func after_test() -> void:
	_spy.disconnect_all()
	_spy = null
	remove_child(_wm)
	_wm.free()


func _launch(values: Dictionary[StringName, float]) -> void:
	_values = values
	var names := PackedStringArray()
	for id: StringName in values:
		names.append(id)
	_wm._on_mission_launched("the_gap", names, 1)
	_wm._templates_ready = true


func _start_wave(wave_number: int) -> void:
	_wm._phase = WaveManager.Phase.PRE_WAVE
	_wm._wave_index = wave_number - 1
	_wm._transition_to(WaveManager.Phase.WAVE_ACTIVE)


func _last(signal_name: String) -> Array:
	return (_spy.emissions[signal_name] as Array).back()


func test_extended_waves_keep_every_maps_finale_last_and_its_data_untouched() -> void:
	for file: String in DirAccess.get_files_at(WAVES_DIR):
		if not file.trim_suffix(".remap").ends_with("_waves.tres"):
			continue
		var own: WaveConfig = load(WAVES_DIR + file.trim_suffix(".remap"))
		var count: int = own.wave_scripts.size()
		var longer: WaveConfig = RunModifiers.extended(own, 2, _tuning)
		assert_int(longer.wave_scripts.size()).override_failure_message(file).is_equal(count + 2)
		assert_object(longer.wave_scripts.back()).is_same(own.wave_scripts.back())
		assert_int(own.wave_scripts.size()).is_equal(count)
		for wave: int in [count - 1, count]:
			assert_array(longer.wave_scripts[wave].entries).override_failure_message(file).is_not_empty()
			for entry: WaveSpawnEntry in longer.wave_scripts[wave].entries:
				assert_int(GGameDataRegistry.get_monster_resource(entry.monster_id).tier) \
						.override_failure_message("%s: boss in an extra wave" % file).is_less(2)


func test_extra_waves_lengthen_the_mission() -> void:
	_launch({RunModifiers.EXTEND_WAVES: 2.0})
	_start_wave(8)
	assert_int(_last("wave_started")[1]).is_equal(10)
	assert_bool(_wm._is_final_wave()).is_false()
	assert_bool(_wm._build_composition_preview(10).is_empty()).is_false()
	_wm._wave_index = 10
	assert_bool(_wm._is_final_wave()).is_true()


func test_growth_boost_raises_health_and_rewards_together() -> void:
	_launch({RunModifiers.GROWTH_BOOST: 0.05})
	_start_wave(5)
	assert_float(_last("wave_started")[2]).is_equal_approx(pow(1.25, 4.0), 0.001)
	_wm._request_spawn(WaveSpawnEntry.new(&"goblin_runner"), Vector2i.ZERO)
	assert_float((_last("monster_spawn_requested")[0] as MonsterSpawnRequest).hp_mult).is_equal_approx(1.2, 0.001)


func test_growth_boost_survives_a_tarot_card_that_replaces_the_rate() -> void:
	_launch({RunModifiers.GROWTH_BOOST: 0.03})
	_wm._on_mission_modifier_applied("tarot_difficulty_growth_rate", 0.25, "card")
	_start_wave(3)
	assert_float(_last("wave_started")[2]).is_equal_approx(pow(1.28, 2.0), 0.001)


func test_next_launch_without_modifiers_is_back_to_normal() -> void:
	_launch({RunModifiers.EXTEND_WAVES: 2.0, RunModifiers.GROWTH_BOOST: 0.05})
	_launch({})
	_start_wave(8)
	assert_int(_last("wave_started")[1]).is_equal(8)
	assert_float(_last("wave_started")[2]).is_equal_approx(pow(1.2, 7.0), 0.001)

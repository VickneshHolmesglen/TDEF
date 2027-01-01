extends GdUnitTestSuite
## Endless mode (design/quick-specs/endless-mode-2026-12-24.md): waves past the
## map's own, the gate that leaks wear down, and the wave numbers sent out.

const GAP_WAVES: String = "res://assets/data/waves/the_gap_waves.tres"
const GATE: Vector2i = Vector2i(9, 5)


class _StubGrid extends RefCounted:
	func get_spawn_cells() -> Array[Vector2i]:
		return [Vector2i(0, 0)]

	func get_goal_cells() -> Array[Vector2i]:
		return [GATE]


var _wm: WaveManager
var _spy: EventBusSpy
var _guard: SceneTransitionGuard
var _tuning: EndlessTuning
var _gap: WaveConfig


func before_test() -> void:
	_guard = SceneTransitionGuard.new(get_tree())
	await get_tree().process_frame
	_tuning = load(EndlessTuning.PATH)
	_gap = load(GAP_WAVES)
	_wm = WaveManager.new()
	add_child(_wm)
	_wm._grid = _StubGrid.new()
	_spy = EventBusSpy.new()
	for signal_to_watch: Signal in [GEventBus.mission_phase_changed, GEventBus.wave_started, GEventBus.wave_completed,
			GEventBus.endless_gate_changed, GEventBus.monster_spawn_requested]:
		_spy.watch(signal_to_watch)


func after_test() -> void:
	_spy.disconnect_all()
	_spy = null
	remove_child(_wm)
	_wm.free()
	await _guard.release()


func _launch(endless: bool) -> void:
	var modifiers := PackedStringArray([EndlessWaves.MODIFIER_ID]) if endless else PackedStringArray()
	_wm._on_mission_launched("the_gap", modifiers, 1)
	_wm._templates_ready = true


func _last(signal_name: String) -> Array:
	return (_spy.emissions[signal_name] as Array).back()


func _ids(entries: Array[WaveSpawnEntry]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: WaveSpawnEntry in entries:
		ids.append(entry.monster_id)
	return ids


func test_endless_entries_repeat_second_half_with_more_monsters_and_shorter_gaps() -> void:
	# The Gap has 8 waves, so wave 9 is wave 5 again (6 runners + 2 runelings).
	var source: Array[WaveSpawnEntry] = _gap.wave_scripts[4].entries
	var entries: Array[WaveSpawnEntry] = EndlessWaves.entries_for(_gap, 9, EndlessWaves.all_boss_ids(), _tuning)
	assert_int(entries.size()).is_equal(source.size() + int(source.size() * 0.25))
	assert_float(entries.back().pre_delay).is_equal_approx(source.back().pre_delay * 0.9, 0.001)
	# The map's own data is never touched.
	assert_int(_gap.wave_scripts[4].entries.size()).is_equal(8)


func test_endless_boss_waves_start_with_home_boss_then_bring_visitors() -> void:
	var bosses: Array[StringName] = EndlessWaves.all_boss_ids()
	var first: Array[StringName] = _ids(EndlessWaves.entries_for(_gap, 12, bosses, _tuning))
	var second: Array[StringName] = _ids(EndlessWaves.entries_for(_gap, 16, bosses, _tuning))
	var third: Array[StringName] = _ids(EndlessWaves.entries_for(_gap, 20, bosses, _tuning))
	assert_str(String(first.back())).is_equal("goblin_warlord_boss")
	assert_bool(bosses.has(second.back())).is_true()
	assert_str(String(second.back())).is_not_equal("goblin_warlord_boss")
	assert_str(String(third.back())).is_not_equal(String(second.back()))


func test_endless_every_map_builds_waves_with_the_boss_last() -> void:
	var bosses: Array[StringName] = EndlessWaves.all_boss_ids()
	for entry: MissionEntry in GGameDataRegistry.get_all_mission_entries().values():
		var config: WaveConfig = load(entry.wave_config_path)
		assert_int(entry.base_wave_count).is_equal(config.wave_scripts.size())
		for wave: int in range(entry.base_wave_count + 1, entry.base_wave_count + 41):
			var ids: Array[StringName] = _ids(EndlessWaves.entries_for(config, wave, bosses, _tuning))
			assert_bool(ids.is_empty()).is_false()
			for i: int in ids.size():
				assert_object(GGameDataRegistry.get_monster_resource(ids[i])).is_not_null()


func test_endless_run_goes_on_after_the_maps_last_wave() -> void:
	_launch(true)
	_wm._wave_index = 7
	_wm._transition_to(WaveManager.Phase.WAVE_ACTIVE)
	assert_int(_last("wave_started")[0]).is_equal(8)
	assert_int(_last("wave_started")[1]).is_equal(0)  # 0 = no last wave
	_wm._on_boss_died(1, &"goblin_warlord_boss", 8, "killed")
	assert_int(_wm._phase).is_equal(WaveManager.Phase.INTERMISSION)
	# Wave 9 exists, is previewed, and its monsters carry the endless HP factor.
	assert_bool(_wm._build_composition_preview(9).is_empty()).is_false()
	_wm._wave_spawn_entries = []
	_wm._transition_to(WaveManager.Phase.WAVE_ACTIVE)
	assert_int(_wm._wave_spawn_entries.size()).is_equal(10)
	_wm._request_spawn(_wm._wave_spawn_entries[0], Vector2i.ZERO)
	var payload: MonsterSpawnRequest = _last("monster_spawn_requested")[0]
	assert_float(payload.hp_mult).is_equal_approx(1.08, 0.0001)


func test_normal_run_still_ends_at_the_last_wave() -> void:
	_launch(false)
	_wm._wave_index = 7
	_wm._transition_to(WaveManager.Phase.WAVE_ACTIVE)
	assert_int(_last("wave_started")[1]).is_equal(8)
	_wm._on_monster_breached(1, &"goblin_warlord_boss", 2)
	assert_int(_wm._phase).is_equal(WaveManager.Phase.MISSION_COMPLETE)


func test_leaks_wear_the_gate_down_by_tier_until_it_breaks(endless: bool, test_parameters := [[false], [true]]) -> void:
	_launch(endless)
	_wm._transition_to(WaveManager.Phase.WAVE_ACTIVE)
	_wm._enemies_alive = 100
	_wm._on_gate_reached(GATE, 0, false)
	assert_int(_last("endless_gate_changed")[0]).is_equal(24)
	_wm._on_gate_reached(GATE, 1, false)
	assert_int(_last("endless_gate_changed")[0]).is_equal(21)
	for i: int in 7:
		_wm._on_gate_reached(GATE, 1, false)
	assert_int(_last("endless_gate_changed")[0]).is_equal(0)
	assert_int(_wm._phase).is_equal(WaveManager.Phase.DEFEAT)
	assert_bool(_spy.was_emitted("wave_completed")).is_false()  # the wave does not count


func test_boss_leak_that_breaks_the_gate_in_the_last_wave_is_a_defeat() -> void:
	_launch(false)
	_wm._wave_index = 7
	_wm._transition_to(WaveManager.Phase.WAVE_ACTIVE)
	_wm._gate_strength = 10
	_wm._on_gate_reached(GATE, 2, false)
	_wm._on_monster_breached(1, &"goblin_warlord_boss", 2)
	assert_int(_wm._phase).is_equal(WaveManager.Phase.DEFEAT)
	assert_bool(_spy.was_emitted("wave_completed")).is_false()


func test_swarm_members_cost_the_gate_a_third_and_a_thief_back_home_nothing() -> void:
	_launch(false)
	_wm._transition_to(WaveManager.Phase.WAVE_ACTIVE)
	for i: int in 30:
		_wm._on_gate_reached(GATE, 0, true)
	_wm._on_gate_reached(Vector2i.ZERO, 0, false)
	assert_int(_wm._gate_strength).is_equal(15)


func test_escort_and_two_gate_missions_leave_the_gate_alone() -> void:
	for modifier: StringName in [EscortCaravan.MODIFIER_ID, TwoGates.MODIFIER_ID]:
		_wm._on_mission_launched("the_gap", PackedStringArray([modifier]), 1)
		_wm._templates_ready = true
		_wm._transition_to(WaveManager.Phase.WAVE_ACTIVE)
		_wm._on_gate_reached(GATE, 2, false)
		assert_int(_wm._gate_strength).is_equal(25)


func test_endless_retry_restores_the_gate_and_a_normal_launch_leaves_endless() -> void:
	_launch(true)
	_wm._gate_strength = 0
	_launch(true)
	assert_int(_wm._gate_strength).is_equal(25)
	_launch(false)
	assert_bool(_wm._endless).is_false()


func test_chosen_tier_reaches_every_monster_and_never_lowers_an_entry() -> void:
	# Hard, Nightmare and Ascension paid more while every monster kept Normal HP (2027-01-01).
	_wm._on_mission_launched("the_gap", PackedStringArray(), 3)
	_wm._request_spawn(WaveSpawnEntry.new(&"goblin_runner"), Vector2i.ZERO)
	assert_int((_last("monster_spawn_requested")[0] as MonsterSpawnRequest).difficulty_tier).is_equal(3)
	_wm._request_spawn(WaveSpawnEntry.new(&"goblin_runner", 0.0, 5), Vector2i.ZERO)
	assert_int((_last("monster_spawn_requested")[0] as MonsterSpawnRequest).difficulty_tier).is_equal(5)

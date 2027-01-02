extends GdUnitTestSuite

## Saboteur role (2026-12-07, Queue "New monster roles", slice 2: Goblin
## Saboteur). Every sabotage_interval_seconds it throws a jinx bomb at the
## nearest free tower within sabotage_range_cells (MonsterManager ->
## tower_sabotage_sink -> TowerSystem.sabotage_nearest_tower); that tower
## skips its attacks for sabotage_duration_seconds. Stub pattern mirrors
## burrower_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(int(pos.x / 64.0), int(pos.y / 64.0))

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]


var _mm: MonsterManager
var _calls: Array = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_calls = []


func after_test() -> void:
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(_mm)
	_mm.free()


func _saboteur() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"saboteur"
	res.display_name = "Saboteur"
	res.base_hp = 80.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	res.sabotage_interval_seconds = 7.0
	res.sabotage_duration_seconds = 3.5
	res.sabotage_range_cells = 2.0
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


## A sink that records each throw and answers with `answer`.
func _sink(answer: int) -> Callable:
	return func(source: Vector2, range_cells: float, duration: float) -> int:
		_calls.append([source, range_cells, duration])
		return answer


func _tower(ts: TowerSystem, id: int, pos: Vector2) -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = id
	state.world_position = pos
	state.weapon = WeaponComponent.new()
	state.weapon.attack_speed = 1.0
	ts.placed_towers[id] = state
	return state


func test_saboteur_throws_after_interval_with_its_range_and_duration() -> void:
	# Arrange
	var m := _spawn(_saboteur())
	_mm.tower_sabotage_sink = _sink(4)
	# Act + Assert: nothing until the interval runs out
	_mm._pass2c_archetype_behaviours(6.9)
	assert_int(_calls.size()).is_equal(0)
	_mm._pass2c_archetype_behaviours(0.2)
	assert_int(_calls.size()).is_equal(1)
	assert_float(_calls[0][1] as float).is_equal(2.0)
	assert_float(_calls[0][2] as float).is_equal(3.5)
	assert_vector(_calls[0][0] as Vector2).is_equal(m.global_position)
	# A hit restarts the full interval
	assert_float(m.sabotage_cooldown_remaining).is_equal_approx(7.0, 0.0001)


func test_saboteur_with_no_tower_in_reach_looks_again_soon() -> void:
	var m := _spawn(_saboteur())
	_mm.tower_sabotage_sink = _sink(-1)
	_mm._pass2c_archetype_behaviours(7.1)
	assert_int(_calls.size()).is_equal(1)
	assert_float(m.sabotage_cooldown_remaining).is_equal_approx(MonsterManager.SABOTAGE_RETRY_SECONDS, 0.0001)
	_mm._pass2c_archetype_behaviours(MonsterManager.SABOTAGE_RETRY_SECONDS + 0.01)
	assert_int(_calls.size()).is_equal(2)


func test_stunned_saboteur_holds_its_timer() -> void:
	var m := _spawn(_saboteur())
	_mm.tower_sabotage_sink = _sink(4)
	m.stun_remaining = 20.0
	_mm._pass2c_archetype_behaviours(10.0)
	assert_int(_calls.size()).is_equal(0)
	assert_float(m.sabotage_cooldown_remaining).is_equal_approx(7.0, 0.0001)


func test_sabotage_jams_the_nearest_free_tower_in_range() -> void:
	# Arrange: towers at 100 px and 150 px; one far away (range 2 = 180 px)
	var ts := TowerSystem.new()
	var near := _tower(ts, 1, Vector2(100, 0))
	var mid := _tower(ts, 2, Vector2(150, 0))
	var far := _tower(ts, 3, Vector2(400, 0))
	var bus_spy := EventBusSpy.new()
	bus_spy.watch(GEventBus.tower_sabotaged)
	# Act + Assert: nearest first, then the next free one, then nothing in reach
	assert_int(ts.sabotage_nearest_tower(Vector2.ZERO, 2.0, 3.5)).is_equal(1)
	assert_float(near.sabotaged_remaining).is_equal(3.5)
	assert_bool(ts.is_tower_sabotaged(1)).is_true()
	assert_int(ts.sabotage_nearest_tower(Vector2.ZERO, 2.0, 3.5)).is_equal(2)
	assert_float(mid.sabotaged_remaining).is_equal(3.5)
	assert_int(ts.sabotage_nearest_tower(Vector2.ZERO, 2.0, 3.5)).is_equal(-1)
	assert_float(far.sabotaged_remaining).is_equal(0.0)
	var emitted: Array = bus_spy.emissions.get("tower_sabotaged", []) as Array
	assert_int(emitted.size()).is_equal(2)
	assert_int(emitted[0][0] as int).is_equal(1)
	bus_spy.disconnect_all()
	ts.free()


func test_jammed_tower_holds_its_attack_timer_until_the_jam_ends() -> void:
	var ts := TowerSystem.new()
	var state := _tower(ts, 1, Vector2.ZERO)
	state.attack_timer_remaining = 0.5
	state.sabotaged_remaining = 1.0
	ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	ts._tick_combat(0.6)
	assert_float(state.attack_timer_remaining).is_equal(0.5)
	assert_float(state.sabotaged_remaining).is_equal_approx(0.4, 0.0001)
	ts._tick_combat(0.4)
	assert_float(state.sabotaged_remaining).is_equal(0.0)
	ts._tick_combat(0.1)
	assert_float(state.attack_timer_remaining).is_equal_approx(0.4, 0.0001)
	ts.free()


func test_tower_system_jammed_tower_aura_buff_still_runs_out() -> void:
	# Arrange
	var ts := TowerSystem.new()
	var state := _tower(ts, 1, Vector2.ZERO)
	state.sabotaged_remaining = 3.0
	state.damage_buff_remaining = 0.5
	state.damage_buff_fraction = 0.2
	ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	# Act
	ts._tick_combat(0.6)
	# Assert
	assert_float(state.damage_buff_remaining).is_equal(0.0)
	assert_float(state.damage_buff_fraction).is_equal(0.0)
	assert_float(state.sabotaged_remaining).is_equal_approx(2.4, 0.0001)
	ts.free()


func test_wave_end_clears_the_jam() -> void:
	var ts := TowerSystem.new()
	var state := _tower(ts, 1, Vector2.ZERO)
	state.sabotaged_remaining = 2.0
	ts._on_wave_completed(1, 0, false)
	assert_float(state.sabotaged_remaining).is_equal(0.0)
	ts.free()


func test_goblin_saboteur_content_is_valid_and_in_hollow_wave_5() -> void:
	var sab: MonsterResource = load("res://assets/data/monsters/goblin_saboteur.tres")
	assert_array(sab.validate()).is_empty()
	assert_bool(sab.is_saboteur()).is_true()
	assert_int(sab.tier).is_equal(0)
	assert_bool(ResourceLoader.exists("res://assets/art/units3d/goblin_saboteur.glb")).is_true()
	var waves: WaveConfig = load("res://assets/data/waves/the_hollow_waves.tres")
	var ids: Array[StringName] = []
	for entry: WaveSpawnEntry in waves.wave_scripts[4].entries:
		ids.append(entry.monster_id)
	assert_int(ids.count(&"goblin_saboteur")).is_equal(3)


func test_sabotage_validation_rejects_bad_values() -> void:
	var res := _saboteur()
	res.sabotage_duration_seconds = 8.0
	assert_array(res.validate()).is_not_empty()
	res.sabotage_duration_seconds = 3.5
	res.sabotage_range_cells = -1.0
	assert_array(res.validate()).is_not_empty()


func test_sabotage_effect_flies_then_jams_then_frees_itself() -> void:
	var fx := SabotageEffect.new()
	add_child(fx)
	fx.setup(Vector2(-120, 30), 1.0)
	assert_bool(fx.is_jammed_phase()).is_false()
	fx._process(SabotageEffect.FLIGHT_SECONDS + 0.05)
	assert_bool(fx.is_jammed_phase()).is_true()
	fx._process(1.0)
	assert_bool(fx.is_queued_for_deletion()).is_true()
	await get_tree().process_frame


func test_jinx_bomb_cue_is_mapped() -> void:
	var cue_map: AudioCueMap = load("res://assets/data/audio/audio_cue_map.tres")
	var stream: AudioStream = null
	for entry: AudioCueEntry in cue_map.entries:
		if entry.event_name == &"tower_sabotaged":
			stream = entry.stream
	assert_object(stream).is_not_null()


func test_sabotage_effect_tints_tower_while_jammed_and_releases_it() -> void:
	var tower: TowerInstance = load("res://src/core/tower/TowerInstance.tscn").instantiate() as TowerInstance
	add_child(tower)
	var fx := SabotageEffect.new()
	tower.add_child(fx)
	fx.setup(Vector2(-120, 30), 1.0)
	assert_bool(tower.is_jammed()).is_false()
	fx._process(SabotageEffect.FLIGHT_SECONDS + 0.05)
	assert_bool(tower.is_jammed()).is_true()
	fx._process(1.0)
	assert_bool(tower.is_jammed()).is_false()
	await get_tree().process_frame
	tower.free()


func test_sabotage_effect_stop_releases_the_tower_tint() -> void:
	var tower: TowerInstance = load("res://src/core/tower/TowerInstance.tscn").instantiate() as TowerInstance
	add_child(tower)
	var fx := SabotageEffect.new()
	tower.add_child(fx)
	fx.setup(Vector2.ZERO, 2.0)
	fx._process(SabotageEffect.FLIGHT_SECONDS + 0.05)
	fx.stop()
	assert_bool(tower.is_jammed()).is_false()
	await get_tree().process_frame
	tower.free()


func test_tower_instance_jam_holds_are_counted() -> void:
	var tower: TowerInstance = load("res://src/core/tower/TowerInstance.tscn").instantiate() as TowerInstance
	add_child(tower)
	tower.set_jammed(true)
	tower.set_jammed(true)
	tower.set_jammed(false)
	assert_bool(tower.is_jammed()).is_true()
	tower.set_jammed(false)
	tower.set_jammed(false)
	assert_bool(tower.is_jammed()).is_false()
	tower.free()


func test_sabotage_effect_crown_height_defaults_without_a_3d_tower() -> void:
	assert_float(SabotageEffect.crown_y_for(null)).is_equal(SabotageEffect.CROWN_Y)
	var plain := Node2D.new()
	assert_float(SabotageEffect.crown_y_for(plain)).is_equal(SabotageEffect.CROWN_Y)
	plain.free()


func test_exposed_overcharge_draws_sabotage_even_behind_near_tower() -> void:
	var ts: TowerSystem = TowerSystem.new()
	_tower(ts, 1, Vector2(100, 0))
	var boosted: TowerMissionState = _tower(ts, 2, Vector2(145, 0))
	boosted.overcharge_remaining = 3.0
	assert_int(ts.sabotage_nearest_tower(Vector2.ZERO, 2.0, 1.0)).is_equal(2)
	ts.free()


func test_jam_icon_stays_on_the_screen_over_a_tower_on_the_top_row() -> void:
	assert_float(SabotageEffect.icon_height(Transform2D(0.0, Vector2(300, 400)), -90.0)).is_equal(-90.0)
	assert_float(SabotageEffect.icon_height(Transform2D(0.0, Vector2(300, 60)), -90.0)) \
			.is_equal(SabotageEffect.ICON_SCREEN_MARGIN - 60.0)

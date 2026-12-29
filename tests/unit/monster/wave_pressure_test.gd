extends GdUnitTestSuite

## WavePressure (2026-12-30): how hard the monsters on the road press, 0..1.
## Stub pattern mirrors shieldbearer_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * MonsterManager.CELL_SIZE

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / MonsterManager.CELL_SIZE)

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


## A straight lane of 20 cells, longer than WavePressure.NEAR_CELLS.
class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		var path: Array[Vector2i] = []
		for x: int in range(1, 21):
			path.append(Vector2i(x, 0))
		return path


var _mm: MonsterManager
var _pressure: WavePressure
var _sent: Array[float] = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_pressure = WavePressure.new()
	_pressure.monster_manager = _mm
	_pressure.set_process(false)
	add_child(_pressure)
	_sent.clear()
	GEventBus.wave_pressure_changed.connect(_on_pressure)


func after_test() -> void:
	GEventBus.wave_pressure_changed.disconnect(_on_pressure)
	if is_instance_valid(_pressure):
		_pressure.free()
	for entry: Variant in _mm.active_monsters:
		if is_instance_valid(entry):
			(entry as Node).free()
	remove_child(_mm)
	_mm.free()


func _on_pressure(pressure: float) -> void:
	_sent.append(pressure)


func _spawn_at(cell_x: int, tier: int = 0) -> MonsterEntity:
	var res := MonsterResource.new()
	res.monster_id = StringName("tier_%d" % tier)
	res.display_name = "Test"
	res.base_hp = 80.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	res.tier = tier
	_mm._resource_table[res.monster_id] = res
	var m: MonsterEntity = _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)
	m.path_anchor = Vector2(cell_x * MonsterManager.CELL_SIZE, 0.0)
	m.path_step_index = maxi(cell_x - 1, 0)
	return m


func test_empty_road_has_no_pressure() -> void:
	assert_float(_pressure.measure()).is_equal(0.0)


func test_a_monster_counts_more_near_the_gate() -> void:
	var monster: MonsterEntity = _spawn_at(1)
	var far: float = _pressure.measure()
	monster.path_anchor = Vector2(19 * MonsterManager.CELL_SIZE, 0.0)
	monster.path_step_index = 18
	assert_float(far).is_equal_approx(WavePressure.FAR_SHARE / WavePressure.FULL_WEIGHT, 0.0001)
	assert_float(_pressure.measure()).is_greater(far * 2.0)


func test_weight_grows_with_tier_and_nearness() -> void:
	assert_float(WavePressure.monster_weight(0, 0.0)).is_equal_approx(1.0, 0.0001)
	assert_float(WavePressure.monster_weight(1, 0.0)).is_equal_approx(3.0, 0.0001)
	assert_float(WavePressure.monster_weight(2, 0.0)).is_equal_approx(10.0, 0.0001)
	assert_float(WavePressure.monster_weight(0, 6.0)).is_equal_approx(0.7, 0.0001)
	assert_float(WavePressure.monster_weight(0, 500.0)).is_equal_approx(0.4, 0.0001)


func test_a_boss_alone_presses_hard_and_a_crowd_tops_out_at_one() -> void:
	assert_float(WavePressure.pressure_from(999.0, 0.0)).is_equal(1.0)
	_spawn_at(1, 2)
	assert_float(_pressure.measure()).is_equal_approx(2.0 / 3.0, 0.0001)


func test_later_waves_start_higher_and_a_cleared_wave_lets_go() -> void:
	assert_float(WavePressure.wave_start_pressure(1, 8)).is_equal(0.0)
	assert_float(WavePressure.wave_start_pressure(8, 8)).is_equal_approx(WavePressure.LAST_WAVE_START, 0.0001)
	assert_float(WavePressure.wave_start_pressure(9, 0)).is_equal_approx(WavePressure.LAST_WAVE_START, 0.0001)
	assert_float(WavePressure.pressure_from(WavePressure.FULL_WEIGHT / 2.0, 0.3)).is_equal_approx(0.65, 0.0001)
	GEventBus.wave_started.emit(8, 8, 1.0)
	assert_float(_pressure.measure()).is_equal_approx(WavePressure.LAST_WAVE_START, 0.0001)
	GEventBus.wave_completed.emit(8, 0, false)
	assert_float(_pressure.measure()).is_equal(0.0)


func test_dead_and_freed_monsters_do_not_count() -> void:
	_spawn_at(1).lifecycle_state = MonsterEntity.State.DEAD
	_spawn_at(1).free()
	assert_float(_pressure.measure()).is_equal(0.0)


func test_announces_only_changes_a_few_times_a_second_and_clears_on_exit() -> void:
	_spawn_at(1)
	_pressure._process(0.016)
	_pressure._process(0.016)  # too soon
	_pressure._process(1.0)  # nothing changed
	assert_int(_sent.size()).is_equal(1)
	_pressure.free()
	assert_array(_sent).has_size(2)
	assert_float(_sent[1]).is_equal(0.0)

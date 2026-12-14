extends GdUnitTestSuite

## Healer aura (2026-12-15, Queue "Goblin Mender's heal shows as a visible
## aura and a priority-target marker"). A healer shows its heal circle with a
## charge toward the next pulse, plays a wave on each pulse, dims while
## stunned and hides when dead or buried. Stub pattern mirrors
## shieldbearer_test.gd.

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


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)


func after_test() -> void:
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(_mm)
	_mm.free()


func _healer_res() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"mender"
	res.display_name = "Mender"
	res.base_hp = 70.0
	res.base_speed = 1.1
	res.drop_table_id = &"goblin_drops"
	res.heal_radius_cells = 2
	res.heal_fraction = 0.08
	res.heal_interval_seconds = 3.0
	return res


func _runner_res() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"runner"
	res.display_name = "Runner"
	res.base_hp = 80.0
	res.base_speed = 1.6
	res.drop_table_id = &"goblin_drops"
	return res


func _spawn_at(res: MonsterResource, x: float) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	var m: MonsterEntity = _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)
	m.path_anchor = Vector2(x, 0.0)
	m.global_position = Vector2(x, 0.0)
	return m


func test_healer_aura_shows_radius_and_charge_toward_next_pulse() -> void:
	# Arrange: half-way through a 3 s interval.
	var mender := _spawn_at(_healer_res(), 100.0)
	mender.heal_cooldown_remaining = 1.5
	# Act
	_mm._sync_heal_visuals(mender)
	# Assert
	assert_int(mender.monster_instance.get_heal_aura_radius()).is_equal(2)
	assert_float(mender.monster_instance.get_heal_charge()).is_equal_approx(0.5, 0.001)


func test_healer_aura_hides_when_dead_or_burrowed() -> void:
	# Arrange
	var mender := _spawn_at(_healer_res(), 100.0)
	mender.burrowed = true
	# Act + Assert: buried, then dead.
	_mm._sync_heal_visuals(mender)
	assert_int(mender.monster_instance.get_heal_aura_radius()).is_equal(0)
	mender.burrowed = false
	_mm._sync_heal_visuals(mender)
	assert_int(mender.monster_instance.get_heal_aura_radius()).is_equal(2)
	mender.lifecycle_state = MonsterEntity.State.DEAD
	_mm._sync_heal_visuals(mender)
	assert_int(mender.monster_instance.get_heal_aura_radius()).is_equal(0)


func test_heal_pulse_plays_wave_on_healer_and_glow_on_wounded() -> void:
	# Arrange: a wounded runner inside the circle.
	var mender := _spawn_at(_healer_res(), 100.0)
	var runner := _spawn_at(_runner_res(), 140.0)
	runner.current_hp = runner.scaled_hp * 0.5
	assert_bool(mender.monster_instance.is_heal_wave_playing()).is_false()
	# Act
	_mm._heal_pulse(mender)
	# Assert: the wave plays, the runner healed, and the wave runs out.
	assert_bool(mender.monster_instance.is_heal_wave_playing()).is_true()
	assert_float(runner.current_hp).is_greater(runner.scaled_hp * 0.5)
	mender.monster_instance.advance_animation(MonsterInstance.HEAL_WAVE_SECONDS + 0.05)
	assert_bool(mender.monster_instance.is_heal_wave_playing()).is_false()


func test_non_healer_has_no_aura() -> void:
	# Arrange
	var runner := _spawn_at(_runner_res(), 100.0)
	# Act: a full visual-sync pass covers every monster.
	_mm._pass3c_visual_sync(0.016)
	# Assert
	assert_int(runner.monster_instance.get_heal_aura_radius()).is_equal(0)


func test_set_heal_aura_clamps_charge() -> void:
	# Arrange
	var mender := _spawn_at(_healer_res(), 100.0)
	# Act
	mender.monster_instance.set_heal_aura(2, 1.7, true)
	# Assert
	assert_float(mender.monster_instance.get_heal_charge()).is_equal(1.0)
	mender.monster_instance.set_heal_aura(2, -0.3, false)
	assert_float(mender.monster_instance.get_heal_charge()).is_equal(0.0)

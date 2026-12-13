extends GdUnitTestSuite

## Barricade hold (backlog 2026-12-14): MonsterManager.apply_block stops a
## monster's movement while a barricade holds it, then it walks on.
## Fixture copied from lead_prediction_test.gd.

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


func _spawn(res: MonsterResource, cell: Vector2i) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, cell, 1, 1)


func _plain(id: StringName) -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = id
	res.display_name = String(id)
	res.base_hp = 100.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	return res


func _walking(path: Array[Vector2i]) -> MonsterEntity:
	var m := _spawn(_plain(&"walker"), Vector2i(0, 0))
	m.current_path = path
	m.path_step_index = 0
	m.lifecycle_state = MonsterEntity.State.ACTIVE
	_mm._entity_lookup[m.entity_id] = m
	return m

func test_monster_manager_apply_block_stops_movement_until_it_lapses() -> void:
	# Arrange
	var entity: MonsterEntity = _walking([Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)])
	var walking_speed: float = _mm._effective_speed(entity)
	# Act
	_mm.apply_block(entity.entity_id, 0.2)
	var start: Vector2 = entity.global_position
	_mm._advance_entity(entity, 0.1)
	# Assert: held in place, and the lead prediction agrees.
	assert_float(walking_speed).is_greater(0.0)
	assert_float(_mm._effective_speed(entity)).is_equal(0.0)
	assert_vector(entity.global_position).is_equal(start)
	assert_vector(_mm.predict_monster_world_position(entity.entity_id, 1.0)).is_equal(start)
	# Act: the hold runs out.
	entity.blocked_remaining = 0.0
	# Assert
	assert_float(_mm._effective_speed(entity)).is_equal(walking_speed)


func test_monster_manager_apply_block_never_shortens_a_hold() -> void:
	# Arrange
	var entity: MonsterEntity = _walking([Vector2i(1, 0), Vector2i(2, 0)])
	# Act
	_mm.apply_block(entity.entity_id, 0.5)
	_mm.apply_block(entity.entity_id, 0.2)
	_mm.apply_block(-99, 1.0)
	# Assert
	assert_float(entity.blocked_remaining).is_equal_approx(0.5, 0.0001)

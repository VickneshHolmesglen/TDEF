extends GdUnitTestSuite

## Leading shots (backlog 2026-12-14): MonsterManager.predict_monster_world_position
## walks a monster's remaining route at its effective speed, so lobbed tower
## shells can aim where it will be. Fixture mirrors dash_haste_test.gd.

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


func test_predict_unknown_id_returns_inf() -> void:
	assert_vector(_mm.predict_monster_world_position(9999, 0.5)).is_equal(Vector2.INF)


func test_predict_on_straight_lane_matches_real_movement() -> void:
	# Arrange
	var m := _walking([Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)])
	var speed_px: float = _mm._effective_speed(m) * MonsterManager.CELL_SIZE
	# Act
	var predicted: Vector2 = _mm.predict_monster_world_position(m.entity_id, 0.5)
	_mm._advance_entity(m, 0.5)
	# Assert: half a second of walking, and the monster really ends up there
	assert_float(predicted.x).is_equal_approx(speed_px * 0.5, 0.01)
	assert_vector(predicted).is_equal_approx(m.global_position, Vector2(0.5, 0.5))


func test_predict_follows_the_route_round_a_corner() -> void:
	# Arrange: right one cell, then down
	var m := _walking([Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2)])
	m.scaled_speed = 3.0  # 1.5 cells in 0.5 s
	# Act
	var predicted: Vector2 = _mm.predict_monster_world_position(m.entity_id, 0.5)
	# Assert: one cell along x, then half a cell down the new leg (plus the
	# monster's own sideways lane offset, which the prediction keeps)
	var lane_offset: Vector2 = m.global_position - m.path_anchor
	assert_vector(predicted).is_equal_approx(Vector2(64.0, 32.0) + lane_offset, Vector2(0.01, 0.01))


func test_predict_stops_at_the_goal() -> void:
	var m := _walking([Vector2i(1, 0), Vector2i(2, 0)])
	m.scaled_speed = 10.0
	var lane_offset: Vector2 = m.global_position - m.path_anchor
	assert_vector(_mm.predict_monster_world_position(m.entity_id, 1.0)).is_equal_approx(
			Vector2(128.0, 0.0) + lane_offset, Vector2(0.01, 0.01))


func test_predict_stunned_monster_stays_put() -> void:
	var m := _walking([Vector2i(1, 0), Vector2i(2, 0)])
	m.stun_remaining = 1.0
	assert_vector(_mm.predict_monster_world_position(m.entity_id, 0.5)).is_equal(m.global_position)


func test_predict_slowed_monster_leads_less() -> void:
	var m := _walking([Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)])
	var full: Vector2 = _mm.predict_monster_world_position(m.entity_id, 0.5)
	var slow := ActiveSlowEffect.new()
	slow.speed_multiplier = 0.5
	slow.remaining_duration = 2.0
	m.active_slow_effects.append(slow)
	var slowed: Vector2 = _mm.predict_monster_world_position(m.entity_id, 0.5)
	assert_float(slowed.x).is_equal_approx(full.x * 0.5, 0.01)

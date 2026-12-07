## Wave start (2026-12-07): spawn portals open on wave_started, flare as each
## wave monster steps out, close on wave_completed and snap shut on Retry.
extends GdUnitTestSuite

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0 + 32.0, float(cell.y) * 64.0 + 32.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(int(pos.x / 64.0), int(pos.y / 64.0))

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []

	func get_spawn_cells() -> Array[Vector2i]:
		return [Vector2i(0, 2), Vector2i(0, 5)]


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)]


var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	var res := MonsterResource.new()
	res.monster_id = &"goblin"
	res.display_name = "Goblin"
	res.base_hp = 100.0
	res.base_speed = 1.0
	_mm._resource_table = {&"goblin": res}


func after_test() -> void:
	_mm.clear_all_entities()
	remove_child(_mm)
	_mm.free()


func test_spawn_portal_wave_started_opens_one_portal_per_spawn_cell() -> void:
	# Arrange: no portal before any wave.
	assert_object(_mm.get_spawn_portal(Vector2i(0, 2))).is_null()
	# Act
	_mm._on_wave_started(1, 5, 1.0)
	# Assert
	for cell: Vector2i in [Vector2i(0, 2), Vector2i(0, 5)]:
		var portal: SpawnPortal = _mm.get_spawn_portal(cell)
		assert_object(portal).is_not_null()
		assert_bool(portal.is_open()).is_true()
		assert_bool(portal.visible).is_true()
		assert_vector(portal.position).is_equal(Vector2(32.0, float(cell.y) * 64.0 + 32.0))


func test_spawn_portal_reused_across_waves() -> void:
	_mm._on_wave_started(1, 5, 1.0)
	var first: SpawnPortal = _mm.get_spawn_portal(Vector2i(0, 2))
	_mm._on_wave_completed(1, 0, false)
	_mm._on_wave_started(2, 5, 1.0)
	assert_object(_mm.get_spawn_portal(Vector2i(0, 2))).is_same(first)
	assert_bool(first.is_open()).is_true()


func test_spawn_portal_wave_completed_closes_portals() -> void:
	_mm._on_wave_started(1, 5, 1.0)
	_mm._on_wave_completed(1, 0, false)
	var portal: SpawnPortal = _mm.get_spawn_portal(Vector2i(0, 2))
	assert_bool(portal.is_open()).is_false()
	# The closing animation runs on, then the portal hides itself.
	await await_millis(int(SpawnPortal.CLOSE_SECONDS * 1000.0) + 150)
	assert_bool(portal.visible).is_false()
	assert_float(portal.get_openness()).is_equal_approx(0.0, 0.001)


func test_spawn_portal_mission_launch_snaps_shut() -> void:
	_mm._on_wave_started(1, 5, 1.0)
	_mm._on_mission_launched("the_gap", PackedStringArray(), 1)
	var portal: SpawnPortal = _mm.get_spawn_portal(Vector2i(0, 2))
	assert_bool(portal.is_open()).is_false()
	assert_bool(portal.visible).is_false()


func test_spawn_portal_wave_spawn_steps_out_and_flares_portal() -> void:
	_mm._on_wave_started(1, 5, 1.0)
	var portal: SpawnPortal = _mm.get_spawn_portal(Vector2i(0, 2))
	# Act
	var entity: MonsterEntity = _mm.spawn_monster(&"goblin", Vector2i(0, 2), 1, 1)
	# Assert: the portal flares and the body springs in from small.
	assert_float(portal.get_pulse()).is_greater(0.5)
	if not ReduceMotion.enabled():
		assert_float(entity.monster_instance.scale.x).is_less(0.5)
	await await_millis(int(MonsterInstance.SPLIT_POP_SECONDS * 1000.0) + 150)
	assert_float(entity.monster_instance.scale.x).is_equal_approx(1.0, 0.01)


func test_spawn_portal_no_portal_means_no_pop() -> void:
	# A spawn outside any opened portal (QA drivers, tests) appears at full size.
	var entity: MonsterEntity = _mm.spawn_monster(&"goblin", Vector2i(3, 3), 1, 1)
	assert_float(entity.monster_instance.scale.x).is_equal_approx(1.0, 0.001)

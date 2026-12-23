extends GdUnitTestSuite
## Endless mode (design/quick-specs/endless-mode-2026-12-24.md): the spawn
## request's hp_mult toughens monsters and a new mission clears it.


class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / 64.0)

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]


func test_endless_hp_mult_applies_to_spawns_until_the_next_mission() -> void:
	# Arrange
	var mm := MonsterManager.new()
	add_child(mm)
	mm._grid = _StubGrid.new()
	mm._pathfinding = _StubPathfinding.new()
	mm._is_wave_active = true
	mm.set_physics_process(false)
	var res := MonsterResource.new()
	res.monster_id = &"brute"
	res.tier = 2  # bosses never roll an affix, so the HP is exact
	res.base_hp = 100.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	mm._resource_table = {&"brute": res}
	var request := WaveSpawnEntry.new(&"brute").to_payload(1, 1.0, Vector2i.ZERO, false)
	request.hp_mult = 2.0
	# Act + Assert
	mm._on_monster_spawn_requested(request)
	assert_float(mm.active_monsters.back().scaled_hp).is_equal_approx(200.0, 0.01)
	mm._on_mission_launched("the_gap", PackedStringArray(), 1)
	mm._is_wave_active = true
	var plain: MonsterEntity = mm.spawn_monster(&"brute", Vector2i.ZERO, 1, 1)
	assert_float(plain.scaled_hp).is_equal_approx(100.0, 0.01)
	mm.clear_all_entities()
	remove_child(mm)
	mm.free()

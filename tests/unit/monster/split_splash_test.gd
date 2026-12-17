extends GdUnitTestSuite

## Splitter slime family (2026-12-18, Queue "Splitter slime family: splits
## into smaller slimes on death, twice"). The family already shipped (Great Bog
## Slime -> Bog Slime -> Bog Slimelet); this covers the readability pass: the
## brood springs in from a small size and the death burst adds a goo splash.
## Stub pattern mirrors necromancer_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(roundi(pos.x / 64.0), roundi(pos.y / 64.0))

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]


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



const DeathVfxScene: PackedScene = preload("res://src/scenes/MonsterDeathVFX.tscn")


func _res(id: StringName, split_into: StringName = &"", count: int = 0) -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = id
	res.display_name = String(id)
	res.base_hp = 100.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	res.split_into_monster_id = split_into
	res.split_count = count
	_mm._resource_table[id] = res
	return res


func test_split_brood_springs_in_from_a_small_size() -> void:
	# Arrange
	_res(&"slimelet")
	_res(&"slime", &"slimelet", 2)
	var parent: MonsterEntity = _mm.spawn_monster(&"slime", Vector2i(0, 0), 1, 1)
	# Act
	_mm._emit_death(parent, &"tower")
	_mm.active_monsters.erase(parent)
	_mm._pending_deaths.clear()
	_mm._spawn_pending_splits()
	# Assert
	var brood: Array[MonsterEntity] = []
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e) and e.resource.monster_id == &"slimelet":
			brood.append(e)
	assert_int(brood.size()).is_equal(2)
	for e: MonsterEntity in brood:
		var inst: MonsterInstance = e.monster_instance
		assert_object(inst).is_not_null()
		assert_float(inst.get_body_scale()).is_equal(1.0)
		if not ReduceMotion.enabled():
			assert_float(inst.scale.x).is_less(1.0)
	if is_instance_valid(parent):
		parent.free()


func test_split_is_splitter_monster_reads_the_resource() -> void:
	# Arrange
	_res(&"slimelet")
	_res(&"slime", &"slimelet", 2)
	# Act / Assert
	assert_bool(_mm.is_splitter_monster(&"slime")).is_true()
	assert_bool(_mm.is_splitter_monster(&"slimelet")).is_false()
	assert_bool(_mm.is_splitter_monster(&"unknown")).is_false()


func test_split_death_vfx_goo_splat_only_for_splitters() -> void:
	# Arrange
	var splat: MonsterDeathVFX = auto_free(DeathVfxScene.instantiate()) as MonsterDeathVFX
	var plain: MonsterDeathVFX = auto_free(DeathVfxScene.instantiate()) as MonsterDeathVFX
	add_child(splat)
	add_child(plain)
	# Act
	splat.configure(&"bog_slime", 0, true)
	plain.configure(&"goblin_runner", 0)
	# Assert
	assert_bool(splat.has_goo_splat()).is_true()
	assert_float(splat.get_lifetime()).is_equal(MonsterDeathVFX.GOO_SECONDS)
	assert_bool(plain.has_goo_splat()).is_false()
	assert_float(plain.get_lifetime()).is_equal(0.4)


func test_split_shipped_slime_family_splits_twice() -> void:
	# Arrange
	var great: MonsterResource = load("res://assets/data/monsters/bog_slime_great.tres") as MonsterResource
	var slime: MonsterResource = load("res://assets/data/monsters/bog_slime.tres") as MonsterResource
	var slimelet: MonsterResource = load("res://assets/data/monsters/bog_slimelet.tres") as MonsterResource
	# Assert
	assert_str(String(great.split_into_monster_id)).is_equal("bog_slime")
	assert_str(String(slime.split_into_monster_id)).is_equal("bog_slimelet")
	assert_bool(slimelet.is_splitter()).is_false()

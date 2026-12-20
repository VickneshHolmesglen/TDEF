extends GdUnitTestSuite

## Shardback role (2026-12-20, Queue "Give each map that reuses the common
## roster one monster of its own", slice 2: The Shardplain's Shardback). Each
## tower or hero hit grows a crystal (up to shard_max_stacks) and every crystal
## cuts later hits by shard_stack_reduction; one sheds per shard_decay_seconds
## without a hit; a hit of shard_shatter_fraction of max HP shatters them all
## and lands in full. Damage over time is not cut. Stubs mirror curler_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / 64.0)

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []

	func remove_tower(_tower_id: int) -> void:
		pass


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]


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


func _shardback() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"shardback_test"
	res.display_name = "Shardback"
	res.base_hp = 1000.0
	res.base_speed = 1.0
	res.drop_table_id = &"brute_drops"
	res.shard_stack_reduction = 0.08
	res.shard_max_stacks = 5
	res.shard_decay_seconds = 0.8
	res.shard_shatter_fraction = 0.15
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


## One hit of `amount` (0 = tower, 1 = hero), resolved through Pass 1.
func _hit(m: MonsterEntity, amount: int, source_type: int = 0) -> float:
	var hp: float = m.current_hp
	var dmg := MonsterDamageTaken.new()
	dmg.entity_id = m.entity_id
	dmg.amount = amount
	dmg.source_type = source_type
	_mm._on_monster_damage_taken(dmg)
	_mm._pass1_damage()
	return hp - m.current_hp


func test_shardback_rapid_hits_grow_crystals_that_cut_later_hits() -> void:
	# Arrange
	var m := _spawn(_shardback())
	# Act / Assert: 0, 1, 2, 3, 4, 5 crystals cut each hit by 8 % more, capped at 5
	var taken: Array[float] = []
	for i: int in 7:
		taken.append(_hit(m, 50, i % 2))
	assert_float(taken[0]).is_equal_approx(50.0, 0.001)
	assert_float(taken[1]).is_equal_approx(46.0, 0.001)
	assert_float(taken[4]).is_equal_approx(34.0, 0.001)
	assert_float(taken[5]).is_equal_approx(30.0, 0.001)
	assert_float(taken[6]).is_equal_approx(30.0, 0.001)
	assert_int(_mm.shard_stacks(m.entity_id)).is_equal(5)


func test_shardback_heavy_hit_shatters_crystals_and_lands_in_full() -> void:
	# Arrange: five crystals
	var m := _spawn(_shardback())
	for i: int in 5:
		_hit(m, 20)
	assert_int(m.shard_stacks).is_equal(5)
	var heavy: int = int(ceil(0.15 * m.scaled_hp))
	# Act
	var taken: float = _hit(m, heavy)
	# Assert
	assert_float(taken).is_equal_approx(float(heavy), 0.001)
	assert_int(m.shard_stacks).is_equal(0)


func test_shardback_crystals_shed_one_per_decay_without_hits() -> void:
	var m := _spawn(_shardback())
	for i: int in 3:
		_hit(m, 20)
	_mm._pass2c_archetype_behaviours(0.5)
	assert_int(m.shard_stacks).is_equal(3)
	_mm._pass2c_archetype_behaviours(0.31)
	assert_int(m.shard_stacks).is_equal(2)
	_mm._pass2c_archetype_behaviours(0.81)
	_mm._pass2c_archetype_behaviours(0.81)
	assert_int(m.shard_stacks).is_equal(0)


func test_shardback_damage_over_time_is_not_cut() -> void:
	var m := _spawn(_shardback())
	m.shard_stacks = 5
	var hp: float = m.current_hp
	_mm._apply_status_damage(m, 50.0, &"poison")
	assert_float(hp - m.current_hp).is_equal_approx(50.0, 0.001)


func test_shardback_other_monsters_grow_no_crystals() -> void:
	var res := _shardback()
	res.shard_max_stacks = 0
	var m := _spawn(res)
	_hit(m, 50)
	assert_float(_hit(m, 50)).is_equal_approx(50.0, 0.001)
	assert_int(m.shard_stacks).is_equal(0)


func test_shardback_validation_rejects_bad_values() -> void:
	var res := _shardback()
	assert_array(res.validate()).is_empty()
	res.shard_max_stacks = 20
	assert_int(res.validate().size()).is_equal(1)
	res.shard_max_stacks = 5
	res.shard_decay_seconds = 0.0
	assert_int(res.validate().size()).is_equal(1)


func test_shardback_instance_shows_one_crystal_per_stack_and_shatters() -> void:
	var inst := MonsterManager.MONSTER_INSTANCE_SCENE.instantiate() as MonsterInstance
	add_child(inst)
	inst.set_shard_stacks(4)
	assert_int(inst.get_shard_stacks()).is_equal(4)
	inst.play_shard_shatter()
	assert_int(inst.get_shard_stacks()).is_equal(0)
	inst.free()


func test_shardback_shipped_has_a_model_and_walks_the_shardplain() -> void:
	var res := load("res://assets/data/monsters/shardback.tres") as MonsterResource
	assert_object(res).is_not_null()
	assert_bool(res.is_shardback()).is_true()
	assert_array(res.validate()).is_empty()
	assert_bool(UnitModel3D.has_model(&"shardback")).is_true()
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_shardplain_waves.tres")
	assert_int(waves.count("&\"shardback\"")).is_equal(3)

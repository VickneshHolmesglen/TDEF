extends GdUnitTestSuite

## Prismhorn (2026-12-22, Queue "A boss for every map that lacks one",
## slice 9: The Shardplain). The Shardplain's own boss, built from existing
## roles: like its Shardback herd it grows a crystal per hit that cuts later
## hits (shardback role, up to 8 x 6 %), one heavy blow of 5 % max HP shatters
## them, and phase 2 at half HP brings four Shardbacks. Stubs mirror
## boulderback_test.gd.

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


const BOSS_PATH: String = "res://assets/data/monsters/prismhorn_boss.tres"

var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["prismhorn_boss", "shardback"]:
		var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
		_mm._resource_table[res.monster_id] = res
	_mm.set_physics_process(false)


func after_test() -> void:
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm._pending_deaths.clear()
	remove_child(_mm)
	_mm.free()


func _spawn_boss() -> MonsterEntity:
	var boss: MonsterEntity = _mm.spawn_monster(&"prismhorn_boss", Vector2i(0, 0), 1, 1, 1.0, false)
	boss.lifecycle_state = MonsterEntity.State.ACTIVE
	return boss


## One tower hit of `amount`, resolved through Pass 1 (as in shardback_test.gd).
func _hit(m: MonsterEntity, amount: int) -> void:
	var dmg := MonsterDamageTaken.new()
	dmg.entity_id = m.entity_id
	dmg.amount = amount
	dmg.source_type = 0
	_mm._on_monster_damage_taken(dmg)
	_mm._pass1_damage()


func _count(id: StringName) -> int:
	var n: int = 0
	for m: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(m) and m.lifecycle_state != MonsterEntity.State.DEAD \
				and m.resource.monster_id == id:
			n += 1
	return n


func test_prismhorn_shipped_data_is_a_valid_shardback_boss() -> void:
	# Arrange + Act
	var res := load(BOSS_PATH) as MonsterResource
	# Assert
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.is_shardback()).is_true()
	assert_str(String(res.drop_table_id)).is_equal("warlord_drops")
	assert_str(String(res.phase2_summon_id)).is_equal("shardback")
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_prismhorn_rapid_hits_grow_crystals_that_cut_damage() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	# Act: 8 small hits build the full crown, the 9th is cut by 48 %
	for i: int in 8:
		_hit(boss, 10)
	var hp: float = boss.current_hp
	_hit(boss, 25)
	# Assert
	assert_int(boss.shard_stacks).is_equal(8)
	assert_float(hp - boss.current_hp).is_equal_approx(13.0, 0.001)


func test_prismhorn_heavy_blow_shatters_the_crown_and_lands_in_full() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	for i: int in 5:
		_hit(boss, 10)
	var heavy: int = ceili(0.05 * boss.scaled_hp) + 1
	var hp: float = boss.current_hp
	# Act
	_hit(boss, heavy)
	# Assert
	assert_int(boss.shard_stacks).is_equal(0)
	assert_float(hp - boss.current_hp).is_equal_approx(float(heavy), 0.001)


func test_prismhorn_phase_two_brings_four_shardbacks() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	# Act
	_mm._apply_status_damage(boss, boss.scaled_hp * 0.55, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"shardback")).is_equal(4)


func test_prismhorn_has_a_model_and_is_the_shardplain_boss() -> void:
	assert_bool(UnitModel3D.has_model(&"prismhorn_boss")).is_true()
	assert_int(UnitModel3D.GAIT_STYLE_BY_MODEL[&"prismhorn_boss"]).is_equal(UnitModel3D.GaitStyle.STOMP)
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_shardplain_waves.tres")
	assert_int(waves.count("&\"prismhorn_boss\"")).is_equal(1)
	assert_int(waves.count("&\"goblin_warlord_boss\"")).is_equal(0)

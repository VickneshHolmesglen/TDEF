extends GdUnitTestSuite

## Hollowbark Elder (2026-12-22, Queue "A boss for every map that lacks one",
## slice 6: The Hollow). The Hollow's own boss, built from existing roles:
## it raises fallen monsters nearby like a Goblin Necromancer, and phase 2 at
## half HP ("Call of the Hollow") brings two Forest Trolls.
## Stubs mirror cairn_ogre_test.gd / necromancer_test.gd.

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


const BOSS_PATH: String = "res://assets/data/monsters/hollowbark_elder_boss.tres"

var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["hollowbark_elder_boss", "forest_troll_elite", "goblin_runner"]:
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


func _spawn(id: StringName) -> MonsterEntity:
	var m: MonsterEntity = _mm.spawn_monster(id, Vector2i(0, 0), 1, 1, 1.0, false)
	m.lifecycle_state = MonsterEntity.State.ACTIVE
	return m


func _count(id: StringName, affix: StringName = &"") -> int:
	var n: int = 0
	for m: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(m) and m.lifecycle_state != MonsterEntity.State.DEAD \
				and m.resource.monster_id == id and (affix == &"" or m.affix == affix):
			n += 1
	return n


func test_hollowbark_elder_shipped_data_is_a_valid_raising_boss() -> void:
	# Arrange + Act
	var res := load(BOSS_PATH) as MonsterResource
	# Assert
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.is_necromancer()).is_true()
	assert_int(res.raise_count).is_equal(2)
	assert_str(String(res.phase2_summon_id)).is_equal("forest_troll_elite")
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_hollowbark_elder_raises_fallen_monsters_after_its_interval() -> void:
	# Arrange: two runners fall next to the Elder
	_spawn(&"hollowbark_elder_boss")
	for i: int in 2:
		var runner: MonsterEntity = _spawn(&"goblin_runner")
		_mm._emit_death(runner, &"tower")
		_mm.active_monsters.erase(runner)
		_mm._pending_deaths.clear()
	# Act
	_mm._pass2c_archetype_behaviours(6.9)
	_mm._spawn_pending_splits()
	var risen_early: int = _count(&"goblin_runner", MonsterManager.AFFIX_RISEN)
	_mm._pass2c_archetype_behaviours(0.2)
	_mm._spawn_pending_splits()
	# Assert
	assert_int(risen_early).is_equal(0)
	assert_int(_count(&"goblin_runner", MonsterManager.AFFIX_RISEN)).is_equal(2)
	assert_int(_mm.get_corpse_count()).is_equal(0)


func test_hollowbark_elder_phase_two_brings_two_forest_trolls() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn(&"hollowbark_elder_boss")
	# Act
	_mm._apply_status_damage(boss, boss.scaled_hp * 0.55, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"forest_troll_elite")).is_equal(2)


func test_hollowbark_elder_has_a_model_and_is_the_hollow_boss() -> void:
	assert_bool(UnitModel3D.has_model(&"hollowbark_elder_boss")).is_true()
	assert_int(UnitModel3D.GAIT_STYLE_BY_MODEL[&"hollowbark_elder_boss"]).is_equal(UnitModel3D.GaitStyle.STOMP)
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_hollow_waves.tres")
	assert_int(waves.count("&\"hollowbark_elder_boss\"")).is_equal(1)
	assert_int(waves.count("&\"rift_sentinel_boss\"")).is_equal(0)

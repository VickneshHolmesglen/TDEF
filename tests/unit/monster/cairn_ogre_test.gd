extends GdUnitTestSuite

## Cairn Ogre (2026-12-21, Queue "A boss for every map that lacks one",
## slice 2: The Foothills). The Foothills' own boss, built from existing roles:
## it slams towers in reach like a Wallbreaker (siege role), and phase 2 at
## half HP blows a Siege Horn that brings three Goblin Wallbreakers.
## Stubs mirror mire_matriarch_test.gd / siege_breaker_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / 64.0)

	var towers: Array[int] = []

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return towers

	func get_tower_center(_id: int) -> Vector2:
		return Vector2(64.0, 0.0)

	func remove_tower(_tower_id: int) -> void:
		pass


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]


const BOSS_PATH: String = "res://assets/data/monsters/cairn_ogre_boss.tres"

var _mm: MonsterManager
var _slams: Array = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["cairn_ogre_boss", "goblin_wallbreaker"]:
		var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
		_mm._resource_table[res.monster_id] = res
	_mm.set_physics_process(false)
	_slams.clear()


func after_test() -> void:
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm._pending_deaths.clear()
	remove_child(_mm)
	_mm.free()


func _spawn_boss() -> MonsterEntity:
	var boss: MonsterEntity = _mm.spawn_monster(&"cairn_ogre_boss", Vector2i(0, 0), 1, 1, 1.0, false)
	boss.lifecycle_state = MonsterEntity.State.ACTIVE
	return boss


func _count(id: StringName) -> int:
	var n: int = 0
	for m: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(m) and m.lifecycle_state != MonsterEntity.State.DEAD \
				and m.resource.monster_id == id:
			n += 1
	return n


func test_cairn_ogre_shipped_data_is_a_valid_siege_boss() -> void:
	# Arrange + Act
	var res := load(BOSS_PATH) as MonsterResource
	# Assert
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.is_siege_breaker()).is_true()
	assert_str(String(res.phase2_summon_id)).is_equal("goblin_wallbreaker")
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_cairn_ogre_slams_a_tower_in_reach_after_its_interval() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	(_mm._grid as _StubGrid).towers = [7]
	_mm.tower_siege_sink = func(tower_id: int, damage: float, source: Vector2) -> bool:
		_slams.append([tower_id, damage, source])
		return true
	# Act
	_mm._pass2c_archetype_behaviours(4.9)
	var slams_before: int = _slams.size()
	_mm._pass2c_archetype_behaviours(0.2)
	var winding_up: float = boss.siege_windup_remaining
	_mm._pass2c_archetype_behaviours(MonsterManager.SIEGE_HOLD_SECONDS)
	# Assert
	assert_int(slams_before).is_equal(0)
	assert_float(winding_up).is_greater(0.0)
	assert_float(boss.blocked_remaining).is_greater(0.0)
	assert_int(_slams.size()).is_equal(1)
	assert_int(_slams[0][0] as int).is_equal(7)
	assert_float(_slams[0][1] as float).is_equal(45.0)


func test_cairn_ogre_phase_two_brings_three_wallbreakers() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	# Act
	_mm._apply_status_damage(boss, boss.scaled_hp * 0.55, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"goblin_wallbreaker")).is_equal(3)


func test_cairn_ogre_has_a_model_and_is_the_foothills_boss() -> void:
	assert_bool(UnitModel3D.has_model(&"cairn_ogre_boss")).is_true()
	assert_int(UnitModel3D.GAIT_STYLE_BY_MODEL[&"cairn_ogre_boss"]).is_equal(UnitModel3D.GaitStyle.STOMP)
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_foothills_waves.tres")
	assert_int(waves.count("&\"cairn_ogre_boss\"")).is_equal(1)
	assert_int(waves.count("&\"goblin_warlord_boss\"")).is_equal(0)

extends GdUnitTestSuite

## Pyrewing (2026-12-22, Queue "A boss for every map that lacks one",
## slice 7: The Ashfields). The Ashfields' own boss, built from existing roles:
## a flying boss (straight line over the maze, BALLISTIC shots miss it) whose
## wingbeats haste nearby monsters like a Goblin Drummer; phase 2 at half HP
## ("Ashstorm") brings six Ashwing Moths. Stubs mirror hollowbark_elder_test.gd.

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

	func get_goal_cells() -> Array[Vector2i]:
		return [Vector2i(3, 0)]


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]


const BOSS_PATH: String = "res://assets/data/monsters/pyrewing_boss.tres"

var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["pyrewing_boss", "ashwing_moth", "goblin_runner"]:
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


func test_pyrewing_shipped_data_is_a_valid_flying_haste_boss() -> void:
	# Arrange + Act
	var res := load(BOSS_PATH) as MonsterResource
	# Assert
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.is_flying()).is_true()
	assert_bool(res.is_haster()).is_true()
	assert_str(String(res.phase2_summon_id)).is_equal("ashwing_moth")
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_pyrewing_wingbeat_hastes_nearby_monsters_after_its_interval() -> void:
	# Arrange
	_spawn(&"pyrewing_boss")
	var runner: MonsterEntity = _spawn(&"goblin_runner")
	# Act
	_mm._pass2c_archetype_behaviours(4.9)
	var hasted_early: bool = runner.haste_remaining > 0.0
	_mm._pass2c_archetype_behaviours(0.2)
	# Assert
	assert_bool(hasted_early).is_false()
	assert_float(runner.haste_remaining).is_greater(0.0)
	assert_float(runner.haste_multiplier).is_equal_approx(1.3, 0.001)


func test_pyrewing_phase_two_brings_six_ashwing_moths() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn(&"pyrewing_boss")
	# Act
	_mm._apply_status_damage(boss, boss.scaled_hp * 0.55, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"ashwing_moth")).is_equal(6)


func test_pyrewing_has_a_model_and_is_the_ashfields_boss() -> void:
	assert_bool(UnitModel3D.has_model(&"pyrewing_boss")).is_true()
	assert_int(UnitModel3D.gait_style_for(&"pyrewing_boss", true)).is_equal(UnitModel3D.GaitStyle.FLUTTER)
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_ashfields_waves.tres")
	assert_int(waves.count("&\"pyrewing_boss\"")).is_equal(1)
	assert_int(waves.count("&\"goblin_warlord_boss\"")).is_equal(0)

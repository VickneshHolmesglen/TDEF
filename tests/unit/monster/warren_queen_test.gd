extends GdUnitTestSuite

## Warren Queen (2026-12-22, Queue "A boss for every map that lacks one",
## slice 8: The Broodwarrens). The Broodwarrens' own boss: a ground carrier
## (the carrier role was flyer-only; a BOSS may now carry on foot) that lays a
## Brood Sac on the lane under it every 6 s, 5 times, with no fall-in; phase 2
## at half HP ("Swarm Hatch") brings six Spore Skitterlings. Stubs mirror
## pyrewing_test.gd.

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


const BOSS_PATH: String = "res://assets/data/monsters/warren_queen_boss.tres"

var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["warren_queen_boss", "brood_sac", "spore_skitterling"]:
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


func test_warren_queen_shipped_data_is_a_valid_ground_egg_laying_boss() -> void:
	# Arrange + Act
	var res := load(BOSS_PATH) as MonsterResource
	# Assert
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.is_flying()).is_false()
	assert_bool(res.is_carrier()).is_true()
	assert_str(String(res.carry_monster_id)).is_equal("brood_sac")
	assert_str(String(res.phase2_summon_id)).is_equal("spore_skitterling")
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_monster_resource_ground_carrier_still_invalid_below_boss_tier() -> void:
	# Arrange
	var res := (load(BOSS_PATH) as MonsterResource).duplicate() as MonsterResource
	res.tier = 1
	# Act
	var errors: Array = res.validate()
	# Assert
	assert_bool(errors.any(func(e: String) -> bool: return e.contains("carrier"))).is_true()


func test_warren_queen_lays_a_brood_sac_in_place_after_its_interval() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn(&"warren_queen_boss")
	# Act
	_mm._pass2c_archetype_behaviours(5.9)
	var laid_early: int = _mm._pending_splits.size()
	_mm._pass2c_archetype_behaviours(0.2)
	var pending: Array = _mm._pending_splits.duplicate()
	_mm._spawn_pending_splits()
	# Assert
	assert_int(laid_early).is_equal(0)
	assert_int(pending.size()).is_equal(1)
	assert_bool(pending[0]["dropped"] as bool).is_false()
	assert_int(_count(&"brood_sac")).is_equal(1)
	assert_int(boss.carry_drops_left).is_equal(4)


func test_warren_queen_phase_two_brings_six_skitterlings() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn(&"warren_queen_boss")
	# Act
	_mm._apply_status_damage(boss, boss.scaled_hp * 0.55, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"spore_skitterling")).is_equal(6)


func test_warren_queen_has_a_model_and_is_the_broodwarrens_boss() -> void:
	assert_bool(UnitModel3D.has_model(&"warren_queen_boss")).is_true()
	assert_int(UnitModel3D.gait_style_for(&"warren_queen_boss", false)).is_equal(UnitModel3D.GaitStyle.STOMP)
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_broodwarrens_waves.tres")
	assert_int(waves.count("&\"warren_queen_boss\"")).is_equal(1)
	assert_int(waves.count("&\"goblin_warlord_boss\"")).is_equal(0)

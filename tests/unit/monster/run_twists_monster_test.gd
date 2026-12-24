extends GdUnitTestSuite
## Daily twists (design/quick-specs/daily-twists-2026-12-24.md): the monster half.

var _mm: MonsterManager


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


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm.set_physics_process(false)
	for tier: int in [0, 2]:
		var res := MonsterResource.new()
		res.monster_id = StringName("tier%d" % tier)
		res.tier = tier
		res.base_hp = 100.0
		res.base_speed = 1.0
		res.drop_table_id = &"goblin_drops"
		_mm._resource_table[res.monster_id] = res


func after_test() -> void:
	_mm.clear_all_entities()
	remove_child(_mm)
	_mm.free()


func _spawn(twist: String, tier: int) -> MonsterEntity:
	_mm._on_mission_launched("the_gap", PackedStringArray([twist] if twist != "" else []), 1)
	_mm._is_wave_active = true
	return _mm.spawn_monster(StringName("tier%d" % tier), Vector2i.ZERO, 1, 1)


func test_monster_twist_changes_hp_and_speed_until_the_next_mission() -> void:
	var plain: MonsterEntity = _spawn("", 2)
	assert_float(plain.scaled_hp).is_equal_approx(100.0, 0.01)
	var base_speed: float = plain.scaled_speed
	var colossus: MonsterEntity = _spawn("colossi", 2)
	assert_float(colossus.scaled_hp).is_equal_approx(140.0, 0.01)
	assert_float(colossus.scaled_speed).is_equal_approx(base_speed * 0.8, 0.001)
	assert_float(_spawn("", 2).scaled_hp).is_equal_approx(100.0, 0.01)


func test_monster_trollblood_regrows_ordinary_monsters_but_not_bosses() -> void:
	for tier: int in [0, 2]:
		var entity: MonsterEntity = _spawn("trollblood", tier)
		entity.current_hp = 40.0
		_mm._pass2c_archetype_behaviours(1.0)
		assert_float(entity.current_hp).is_equal_approx(41.8 if tier == 0 else 40.0, 0.01)


func test_monster_champions_gives_first_wave_monsters_affixes() -> void:
	_mm._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_int(_affixed_share()).is_equal(0)
	_mm._on_mission_launched("the_gap", PackedStringArray(["champions"]), 1)
	assert_int(_affixed_share()).is_between(230, 370)


## Affix rolls that hit, out of 1000 ordinary wave 1 monsters.
func _affixed_share() -> int:
	_mm.affix_rng.seed = 7
	var hits: int = 0
	for i: int in 1000:
		if _mm._roll_affix(_mm._resource_table[&"tier0"], false, 1) != &"":
			hits += 1
	return hits

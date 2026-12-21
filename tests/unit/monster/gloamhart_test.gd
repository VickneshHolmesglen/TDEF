extends GdUnitTestSuite

## Gloamhart (2026-12-22, Queue "A boss for every map that lacks one",
## slice 4: The Duskwood). The Duskwood's own boss, built from existing roles:
## a stealthed shadow stag that towers can only target while the Hero is
## within 4 cells (or a Seer's Lantern sees it), and phase 2 at half HP
## ("Nightfall") brings four Shade Stalkers. Stubs mirror boulderback_test.gd.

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


const BOSS_PATH: String = "res://assets/data/monsters/gloamhart_boss.tres"

var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["gloamhart_boss", "shade_stalker"]:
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
	var boss: MonsterEntity = _mm.spawn_monster(&"gloamhart_boss", Vector2i(0, 0), 1, 1, 1.0, false)
	boss.lifecycle_state = MonsterEntity.State.ACTIVE
	return boss


func _count(id: StringName) -> int:
	var n: int = 0
	for m: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(m) and m.lifecycle_state != MonsterEntity.State.DEAD \
				and m.resource.monster_id == id:
			n += 1
	return n


func test_gloamhart_shipped_data_is_a_valid_stealthed_boss() -> void:
	# Arrange + Act
	var res := load(BOSS_PATH) as MonsterResource
	# Assert
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.stealthed).is_true()
	assert_int(res.stealth_reveal_radius_cells).is_equal(4)
	assert_str(String(res.phase2_summon_id)).is_equal("shade_stalker")
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_gloamhart_hidden_without_hero_and_revealed_when_hero_is_near() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	boss.global_position = Vector2.ZERO
	_mm._hero_alive = true
	_mm._hero_cell = Vector2i(0, 0)
	# Act: Hero 6 cells away
	_mm.hero_position_source = func() -> Vector2: return Vector2(6 * 64.0, 0.0)
	_mm._pass2c_archetype_behaviours(0.016)
	var hidden_far: bool = boss.stealth_hidden
	# Act: Hero 3 cells away
	_mm.hero_position_source = func() -> Vector2: return Vector2(3 * 64.0, 0.0)
	_mm._pass2c_archetype_behaviours(0.016)
	# Assert
	assert_bool(hidden_far).is_true()
	assert_bool(boss.stealth_hidden).is_false()


func test_gloamhart_phase_two_brings_four_shade_stalkers() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	# Act
	_mm._apply_status_damage(boss, boss.scaled_hp * 0.55, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"shade_stalker")).is_equal(4)


func test_gloamhart_has_a_model_and_is_the_duskwood_boss() -> void:
	assert_bool(UnitModel3D.has_model(&"gloamhart_boss")).is_true()
	assert_int(UnitModel3D.GAIT_STYLE_BY_MODEL[&"gloamhart_boss"]).is_equal(UnitModel3D.GaitStyle.STOMP)
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_duskwood_waves.tres")
	assert_int(waves.count("&\"gloamhart_boss\"")).is_equal(1)
	assert_int(waves.count("&\"rift_sentinel_boss\"")).is_equal(0)

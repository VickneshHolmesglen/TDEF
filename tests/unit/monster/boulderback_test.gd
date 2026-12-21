extends GdUnitTestSuite

## Boulderback (2026-12-22, Queue "A boss for every map that lacks one",
## slice 3: The Narrows). The Narrows' own boss, built from existing roles: it
## rolls up into a stone ball under burst damage like its Cragcurl herd (curl
## role), and phase 2 at half HP sets off a Rockslide that brings four
## Cragcurls. Stubs mirror cairn_ogre_test.gd / curler_test.gd.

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


const BOSS_PATH: String = "res://assets/data/monsters/boulderback_boss.tres"

var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["boulderback_boss", "cragcurl"]:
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
	var boss: MonsterEntity = _mm.spawn_monster(&"boulderback_boss", Vector2i(0, 0), 1, 1, 1.0, false)
	boss.lifecycle_state = MonsterEntity.State.ACTIVE
	return boss


## One tower hit of `amount`, resolved through Pass 1 (as in curler_test.gd).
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


func test_boulderback_shipped_data_is_a_valid_curling_boss() -> void:
	# Arrange + Act
	var res := load(BOSS_PATH) as MonsterResource
	# Assert
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.is_curler()).is_true()
	assert_str(String(res.phase2_summon_id)).is_equal("cragcurl")
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_boulderback_burst_curls_it_and_halves_the_next_hit() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	var burst: int = ceili(0.1 * boss.scaled_hp) + 1
	# Act
	_hit(boss, burst)
	var hp: float = boss.current_hp
	_hit(boss, 100)
	# Assert
	assert_bool(_mm.is_curled(boss.entity_id)).is_true()
	assert_float(boss.curl_remaining).is_equal_approx(2.5, 0.0001)
	assert_float(hp - boss.current_hp).is_equal_approx(50.0, 0.001)
	assert_float(_mm._effective_speed(boss)).is_equal(0.0)


func test_boulderback_phase_two_brings_four_cragcurls() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	# Act
	_mm._apply_status_damage(boss, boss.scaled_hp * 0.55, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"cragcurl")).is_equal(4)


func test_boulderback_has_a_model_and_is_the_narrows_boss() -> void:
	assert_bool(UnitModel3D.has_model(&"boulderback_boss")).is_true()
	assert_int(UnitModel3D.GAIT_STYLE_BY_MODEL[&"boulderback_boss"]).is_equal(UnitModel3D.GaitStyle.STOMP)
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_narrows_waves.tres")
	assert_int(waves.count("&\"boulderback_boss\"")).is_equal(1)
	assert_int(waves.count("&\"rift_sentinel_boss\"")).is_equal(0)

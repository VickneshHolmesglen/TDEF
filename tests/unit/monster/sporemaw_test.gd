extends GdUnitTestSuite

## Sporemaw (2026-12-22, Queue "A boss for every map that lacks one",
## slice 5: The Coilmarsh). The Coilmarsh's own boss, built from existing
## roles: a fungus-backed bog toad that dives under the mud (burrow role:
## untargetable and faster for 2 s every 6 s, and it can't attack while
## under), and phase 2 at half HP ("Spore Bloom") hatches six Spore
## Skitterlings. Stubs mirror gloamhart_test.gd, plus one tower in reach.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / 64.0)

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return [7]

	func get_tower_center(_tower_id: int) -> Vector2:
		return Vector2(64.0, 0.0)

	func remove_tower(_tower_id: int) -> void:
		pass


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]


const BOSS_PATH: String = "res://assets/data/monsters/sporemaw_boss.tres"

var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["sporemaw_boss", "spore_skitterling"]:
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
	var boss: MonsterEntity = _mm.spawn_monster(&"sporemaw_boss", Vector2i(0, 0), 1, 1, 1.0, false)
	boss.lifecycle_state = MonsterEntity.State.ACTIVE
	boss.global_position = Vector2.ZERO
	return boss


func _count(id: StringName) -> int:
	var n: int = 0
	for m: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(m) and m.lifecycle_state != MonsterEntity.State.DEAD \
				and m.resource.monster_id == id:
			n += 1
	return n


func test_sporemaw_shipped_data_is_a_valid_burrowing_boss() -> void:
	# Arrange + Act
	var res := load(BOSS_PATH) as MonsterResource
	# Assert
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.is_burrower()).is_true()
	assert_str(String(res.phase2_summon_id)).is_equal("spore_skitterling")
	assert_int(res.phase2_summon_count).is_equal(6)
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_sporemaw_dives_under_after_its_surface_interval() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	# Act
	_mm._tick_burrow(boss, boss.resource.burrow_interval_seconds + 0.01)
	# Assert
	assert_bool(boss.burrowed).is_true()


func test_sporemaw_cannot_attack_a_tower_while_underground() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	boss.boss_attack_cooldown_remaining = 0.0
	boss.burrowed = true
	# Act: underground, the boss scan is held
	_mm._pass2_boss_logic(0.016)
	var prepare_underground: float = boss.boss_attack_prepare_remaining
	boss.burrowed = false
	boss.boss_scan_frames_remaining = 0
	_mm._pass2_boss_logic(0.016)
	# Assert
	assert_float(prepare_underground).is_equal(0.0)
	assert_float(boss.boss_attack_prepare_remaining).is_greater(0.0)
	assert_int(boss.boss_locked_target_id).is_equal(7)


func test_sporemaw_phase_two_hatches_six_skitterlings() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss()
	# Act
	_mm._apply_status_damage(boss, boss.scaled_hp * 0.55, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"spore_skitterling")).is_equal(6)


func test_sporemaw_has_a_model_and_is_the_coilmarsh_boss() -> void:
	assert_bool(UnitModel3D.has_model(&"sporemaw_boss")).is_true()
	assert_int(UnitModel3D.GAIT_STYLE_BY_MODEL[&"sporemaw_boss"]).is_equal(UnitModel3D.GaitStyle.STOMP)
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_coilmarsh_waves.tres")
	assert_int(waves.count("&\"sporemaw_boss\"")).is_equal(1)
	assert_int(waves.count("&\"rift_sentinel_boss\"")).is_equal(0)

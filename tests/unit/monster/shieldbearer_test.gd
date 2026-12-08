extends GdUnitTestSuite

## Shield-bearer role (2026-12-07, Queue "New monster roles", slice 3: Goblin
## Shieldbearer). Ground monsters within guard_radius_cells that are further
## back along the lane than the bearer take guard_damage_reduction less tower
## damage. Hero hits ignore the shield; a stunned bearer guards no one.
## Stub pattern mirrors saboteur_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(int(pos.x / 64.0), int(pos.y / 64.0))

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]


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


func _bearer_res() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"bearer"
	res.display_name = "Bearer"
	res.base_hp = 150.0
	res.base_speed = 0.9
	res.drop_table_id = &"goblin_drops"
	res.guard_radius_cells = 1.5
	res.guard_damage_reduction = 0.5
	return res


func _runner_res(flying: bool = false) -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"flyer" if flying else &"runner"
	res.display_name = "Runner"
	res.base_hp = 80.0
	res.base_speed = 1.6
	res.drop_table_id = &"goblin_drops"
	if flying:
		res.movement_type = "flying"
	return res


## Spawns `res` and puts it at world x on the straight test lane (y = 0).
func _spawn_at(res: MonsterResource, x: float) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	var m: MonsterEntity = _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)
	m.path_anchor = Vector2(x, 0.0)
	m.global_position = Vector2(x, 0.0)
	m.path_step_index = clampi(int(ceil(x / 64.0)) - 1, 0, 4)
	return m


func _hit(entity: MonsterEntity, amount: int, source_type: int) -> void:
	var dmg := MonsterDamageTaken.new()
	dmg.entity_id = entity.entity_id
	dmg.amount = amount
	dmg.source_type = source_type
	_mm._pending_damage.append(dmg)
	_mm._pass1_damage()


func test_remaining_path_distance_counts_steps_left() -> void:
	var m := _spawn_at(_runner_res(), 100.0)
	# 28 px to cell (2,0), then 3 more steps of 64 px.
	assert_float(_mm.remaining_path_distance(m)).is_equal_approx(220.0, 0.01)


func test_guards_monsters_behind_within_radius_only() -> void:
	# Arrange
	var bearer := _spawn_at(_bearer_res(), 200.0)
	var behind := _spawn_at(_runner_res(), 120.0)
	var ahead := _spawn_at(_runner_res(), 260.0)
	var far_behind := _spawn_at(_runner_res(), 40.0)
	# Act
	_mm._pass2d_shield_guard()
	# Assert
	assert_float(behind.guard_reduction).is_equal(0.5)
	assert_float(ahead.guard_reduction).is_equal(0.0)
	assert_float(far_behind.guard_reduction).is_equal(0.0)
	assert_float(bearer.guard_reduction).is_equal(0.0)  # never shields itself
	assert_float(_mm.get_guard_reduction(behind.entity_id)).is_equal(0.5)


func test_guarded_monster_takes_half_tower_damage_but_full_hero_damage() -> void:
	_spawn_at(_bearer_res(), 200.0)
	var behind := _spawn_at(_runner_res(), 120.0)
	_mm._pass2d_shield_guard()
	_hit(behind, 40, 0)  # tower
	assert_float(behind.current_hp).is_equal_approx(behind.scaled_hp - 20.0, 0.01)
	_hit(behind, 40, 1)  # hero
	assert_float(behind.current_hp).is_equal_approx(behind.scaled_hp - 60.0, 0.01)


func test_stunned_bearer_and_flyers_get_no_guard() -> void:
	var bearer := _spawn_at(_bearer_res(), 200.0)
	var flyer := _spawn_at(_runner_res(), 140.0)
	flyer.resource = _runner_res(true)  # spawned on the ground stub, then made a flyer
	var walker := _spawn_at(_runner_res(), 130.0)
	_mm._pass2d_shield_guard()
	assert_float(flyer.guard_reduction).is_equal(0.0)
	assert_float(walker.guard_reduction).is_equal(0.5)
	bearer.stun_remaining = 1.0
	_mm._pass2d_shield_guard()
	assert_float(walker.guard_reduction).is_equal(0.0)


func test_guard_clears_when_bearer_dies() -> void:
	var bearer := _spawn_at(_bearer_res(), 200.0)
	var behind := _spawn_at(_runner_res(), 120.0)
	_mm._pass2d_shield_guard()
	bearer.lifecycle_state = MonsterEntity.State.DEAD
	_mm._pass2d_shield_guard()
	assert_float(behind.guard_reduction).is_equal(0.0)


func test_guard_shows_as_a_status_pip() -> void:
	_spawn_at(_bearer_res(), 200.0)
	var behind := _spawn_at(_runner_res(), 120.0)
	_mm._pass2d_shield_guard()
	var bits: int = MonsterManager.status_bits_for(behind)
	assert_array(MonsterInstance.statuses_from_bits(bits)).contains([&"guard"])
	assert_bool(MonsterInstance.STATUS_COLORS.has(&"guard")).is_true()


func test_goblin_shieldbearer_content_is_valid_and_leads_twinpass_wave_2() -> void:
	var res: MonsterResource = load("res://assets/data/monsters/goblin_shieldbearer.tres")
	assert_array(res.validate()).is_empty()
	assert_bool(res.is_shieldbearer()).is_true()
	assert_int(res.tier).is_equal(0)
	assert_bool(ResourceLoader.exists("res://assets/art/units3d/goblin_shieldbearer.glb")).is_true()
	var waves: WaveConfig = load("res://assets/data/waves/the_twinpass_waves.tres")
	var entries: Array = waves.wave_scripts[1].entries
	assert_str(String(entries[0].monster_id)).is_equal("goblin_shieldbearer")
	assert_str(String(entries[1].monster_id)).is_equal("armored_brute")
	assert_str(String(entries[2].monster_id)).is_equal("armored_brute")


func test_guard_validation_rejects_bad_values() -> void:
	var res := _bearer_res()
	res.guard_damage_reduction = 0.95
	assert_array(res.validate()).is_not_empty()
	res.guard_damage_reduction = 0.5
	res.guard_radius_cells = -1.0
	assert_array(res.validate()).is_not_empty()


## 2026-12-09: the guard reads on the map, not only as a pip.
func test_shield_guard_records_source_and_count() -> void:
	# Arrange
	var bearer := _spawn_at(_bearer_res(), 200.0)
	var behind := _spawn_at(_runner_res(), 120.0)
	var ahead := _spawn_at(_runner_res(), 260.0)
	# Act
	_mm._pass2d_shield_guard()
	# Assert
	assert_object(behind.guard_source).is_same(bearer)
	assert_object(ahead.guard_source).is_null()
	assert_int(bearer.guarding_count).is_equal(1)


func test_shield_guard_visuals_show_wall_and_link_then_clear() -> void:
	# Arrange
	var bearer := _spawn_at(_bearer_res(), 200.0)
	var behind := _spawn_at(_runner_res(), 120.0)
	# Act
	_mm._pass2d_shield_guard()
	_mm._sync_guard_visuals(bearer)
	_mm._sync_guard_visuals(behind)
	# Assert: bright wall on the bearer, link from the guarded runner to it.
	assert_int(bearer.monster_instance.get_guard_wall()).is_equal(MonsterInstance.GUARD_WALL_GUARDING)
	assert_float(behind.monster_instance.get_guard_link().x).is_equal_approx(80.0, 0.01)
	assert_float(behind.monster_instance.get_guard_link().y).is_equal_approx(0.0, 0.01)
	# A stunned bearer drops its wall to "down" and the link goes.
	bearer.stun_remaining = 1.0
	_mm._pass2d_shield_guard()
	_mm._sync_guard_visuals(bearer)
	_mm._sync_guard_visuals(behind)
	assert_int(bearer.monster_instance.get_guard_wall()).is_equal(MonsterInstance.GUARD_WALL_DOWN)
	assert_bool(behind.monster_instance.get_guard_link() == Vector2.ZERO).is_true()
	# With no one behind it the wall is idle; dead it is off.
	bearer.stun_remaining = 0.0
	behind.global_position = Vector2(300.0, 0.0)
	behind.path_anchor = Vector2(300.0, 0.0)
	behind.path_step_index = 4
	_mm._pass2d_shield_guard()
	_mm._sync_guard_visuals(bearer)
	assert_int(bearer.monster_instance.get_guard_wall()).is_equal(MonsterInstance.GUARD_WALL_IDLE)
	bearer.lifecycle_state = MonsterEntity.State.DEAD
	_mm._sync_guard_visuals(bearer)
	assert_int(bearer.monster_instance.get_guard_wall()).is_equal(MonsterInstance.GUARD_WALL_OFF)

extends GdUnitTestSuite

## Exercise the real spawn, damage and healing paths. Seeding HP directly in
## the target caches would hide the regression this suite is meant to catch.
class LaneGrid extends RefCounted:
	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(point: Vector2) -> Vector2i:
		return Vector2i(point / 64.0)


class Routes extends RefCounted:
	var cells: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]

	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return cells.duplicate()


var _manager: MonsterManager
var _hero: Hero
var _towers: TowerSystem
var _state: TowerMissionState
var _routes: Routes


func before_test() -> void:
	_manager = MonsterManager.new()
	add_child(_manager)
	_manager.set_physics_process(false)
	_manager._grid = LaneGrid.new()
	_routes = Routes.new()
	_manager._pathfinding = _routes
	_hero = Hero.new()
	_hero._base_stats[&"attack_range"] = 512.0
	_towers = TowerSystem.new()
	_towers._grid = _manager._grid
	_state = TowerMissionState.new()
	_state.focus = FocusComponent.new()
	_state.focus.attack_range_cells = 8
	_state.focus.targeting_mode = "CLOSEST_TO_GOAL"
	_state.weapon = WeaponComponent.new()
	_state.weapon.projectile_type = "BEAM"
	_towers.placed_towers[1] = _state
	_hero.combat_registry = _manager.combat_registry
	_towers.combat_registry = _manager.combat_registry
	_hero.monster_position_source = _manager.get_monster_world_position
	_towers.monster_position_source = _manager.get_monster_world_position
	GEventBus.monster_spawned.connect(_hero._on_monster_spawned)
	GEventBus.monster_spawned.connect(_towers._on_monster_spawned)
	GEventBus.monster_cell_entered.connect(_hero._on_monster_cell_entered)
	GEventBus.monster_cell_entered.connect(_towers._on_monster_cell_entered)


func after_test() -> void:
	_hero.free()
	_towers.free()
	for entity: MonsterEntity in _manager.active_monsters:
		if is_instance_valid(entity):
			entity.free()
	_manager.free()


func _spawn(hp: float) -> MonsterEntity:
	var res: MonsterResource = MonsterResource.new()
	res.monster_id = &"goblin_runner"
	res.base_hp = hp
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	return _manager._spawn_entity(res, Vector2i.ZERO, 1, 1, 1.0)


func _damage(entity: MonsterEntity, amount: int) -> void:
	var hit: MonsterDamageTaken = MonsterDamageTaken.new()
	hit.entity_id = entity.entity_id
	hit.amount = amount
	_manager._pending_damage.append(hit)
	_manager._pass1_damage()


func test_live_hp_changes_after_shield_damage_and_healing() -> void:
	var small: MonsterEntity = _spawn(100.0)
	var large: MonsterEntity = _spawn(500.0)
	large.shield_hp = 50.0
	_damage(large, 50)
	assert_float(large.current_hp).is_equal(500.0)
	_damage(large, 490)
	assert_float(large.current_hp).is_equal(10.0)
	assert_int(_towers._get_best_target(1, "LOWEST_HP")).is_equal(large.entity_id)
	assert_int(_towers._get_best_target(1, "HIGHEST_HP")).is_equal(small.entity_id)
	assert_int(_hero._select_target()).is_equal(large.entity_id)
	small.resource.heal_radius_cells = 3
	small.resource.heal_fraction = 0.5
	_manager._heal_pulse(small)
	assert_float(large.current_hp).is_equal(260.0)
	assert_int(_towers._get_best_target(1, "LOWEST_HP")).is_equal(small.entity_id)
	assert_int(_hero._select_target()).is_equal(small.entity_id)


func test_shorter_route_wins_with_less_progress_and_more_hp() -> void:
	_routes.cells = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]
	var rear: MonsterEntity = _spawn(60.0)
	_manager._advance_entity(rear, 2.1)
	_routes.cells = [Vector2i(1, 0), Vector2i(2, 0)]
	var front: MonsterEntity = _spawn(150.0)
	assert_int(_towers._find_target(_state)).is_equal(front.entity_id)
	assert_int(_towers._get_best_target(1, "FURTHEST_FROM_GOAL")).is_equal(rear.entity_id)
	assert_int(_hero._select_target()).is_equal(front.entity_id)


func test_partial_cell_progress_changes_priority_without_a_cell_event() -> void:
	var rear: MonsterEntity = _spawn(50.0)
	var front: MonsterEntity = _spawn(80.0)
	_manager._advance_entity(front, 0.5)
	assert_int(_hero._select_target()).is_equal(front.entity_id)
	assert_int(_towers._find_target(_state)).is_equal(front.entity_id)
	front.burrowed = true
	assert_int(_towers._find_target(_state)).is_equal(rear.entity_id)
	assert_int(_hero._select_target()).is_equal(rear.entity_id)


func test_expired_entries_are_ignored_even_before_cache_cleanup() -> void:
	var expired: MonsterEntity = _spawn(20.0)
	var live: MonsterEntity = _spawn(100.0)
	expired.lifecycle_state = MonsterEntity.State.DEAD
	assert_int(_towers._get_best_target(1, "LOWEST_HP")).is_equal(live.entity_id)
	assert_int(_hero._select_target()).is_equal(live.entity_id)
	_manager._entity_lookup.clear()
	assert_int(_towers._find_target(_state)).is_equal(-1)
	assert_int(_hero._select_target()).is_equal(-1)


func test_diagonal_route_uses_world_distance_for_future_segments() -> void:
	_routes.cells = [Vector2i(1, 0), Vector2i(2, 1)]
	var flyer: MonsterEntity = _spawn(100.0)
	assert_float(_manager.remaining_path_distance(flyer)).is_equal_approx(64.0 * (1.0 + sqrt(2.0)), 0.01)


func test_replacing_route_with_same_length_invalidates_distances() -> void:
	var unit: MonsterEntity = _spawn(100.0)
	assert_float(_manager.remaining_path_distance(unit)).is_equal(192.0)
	unit.current_path = [Vector2i(1, 0), Vector2i(2, 1), Vector2i(3, 1)]
	assert_float(_manager.remaining_path_distance(unit)).is_equal_approx(128.0 + 64.0 * sqrt(2.0), 0.01)


func test_mode_override_never_changes_the_selected_focus_during_acquisition() -> void:
	var unit: MonsterEntity = _spawn(100.0)
	var seen: Array[String] = []
	_towers.monster_targetable_source = func(_id: int) -> bool:
		seen.append(_state.focus.targeting_mode)
		return true
	assert_int(_towers._get_best_target(1, "HIGHEST_HP")).is_equal(unit.entity_id)
	assert_array(seen).is_equal(["CLOSEST_TO_GOAL"])
	assert_str(_state.focus.targeting_mode).is_equal("CLOSEST_TO_GOAL")


func test_breach_and_retry_reuse_the_registry_without_old_targets() -> void:
	var old: MonsterEntity = _spawn(10.0)
	old.lifecycle_state = MonsterEntity.State.BREACHED
	assert_int(_hero._select_target()).is_equal(-1)
	assert_int(_towers._find_target(_state)).is_equal(-1)
	_manager.clear_all_entities()
	var fresh: MonsterEntity = _spawn(400.0)
	assert_int(_hero._select_target()).is_equal(fresh.entity_id)
	assert_int(_towers._get_best_target(1, "LOWEST_HP")).is_equal(fresh.entity_id)


func test_index_matches_brute_force_at_negative_coordinates_and_after_motion() -> void:
	var expected: Array[int] = []
	var center: Vector2 = Vector2(-192, 0)
	for i: int in range(30):
		var enemy: MonsterEntity = _spawn(100.0)
		enemy.global_position = Vector2(i * 32 - 480, 0)
		if center.distance_squared_to(enemy.global_position) <= 192.0 * 192.0:
			expected.append(enemy.entity_id)
	assert_bool(_manager.combat_registry.use_index()).is_true()
	assert_array(_manager.combat_registry.nearby(center, 192.0)).is_equal(expected)
	var first: MonsterEntity = _manager._entity_lookup[expected[0]]
	_manager._advance_entity(first, 0.1)
	expected.pop_front()
	assert_array(_manager.combat_registry.nearby(center, 192.0)).is_equal(expected)


func test_mender_holds_pulse_until_an_ally_is_hurt() -> void:
	var healer: MonsterEntity = _spawn(100.0)
	var ally: MonsterEntity = _spawn(100.0)
	healer.resource = load("res://assets/data/monsters/goblin_mender.tres") as MonsterResource
	healer.heal_cooldown_remaining = 0.0
	_manager._pass2c_archetype_behaviours(0.01)
	assert_float(healer.heal_cooldown_remaining).is_equal_approx(0.25, 0.001)
	ally.current_hp = 30.0
	_manager._pass2c_archetype_behaviours(0.25)
	assert_float(ally.current_hp).is_greater(30.0)
	assert_float(healer.heal_cooldown_remaining).is_greater(0.25)

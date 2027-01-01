extends GdUnitTestSuite

## Siege breaker role (2026-12-18, Queue "Siege monster: attacks towers next
## to the path"). Every siege_interval_seconds it slams the nearest tower
## within siege_range_cells for siege_damage HP (MonsterManager ->
## tower_siege_sink -> TowerSystem.siege_tower -> damage_tower) after
## standing still to wind up for MonsterManager.SIEGE_HOLD_SECONDS. Stub pattern mirrors
## saboteur_test.gd.

class _StubGrid extends RefCounted:
	var removed: Array[int] = []

	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(int(pos.x / 64.0), int(pos.y / 64.0))

	var towers: Array[int] = []

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return towers

	func get_tower_center(_id: int) -> Vector2:
		return Vector2(64.0, 0.0)

	func remove_tower(tower_id: int) -> void:
		removed.append(tower_id)


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]


var _mm: MonsterManager
var _calls: Array = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_calls = []


func after_test() -> void:
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(_mm)
	_mm.free()


func _breaker() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"breaker"
	res.display_name = "Breaker"
	res.base_hp = 170.0
	res.base_speed = 0.9
	res.drop_table_id = &"brute_drops"
	res.siege_damage = 25.0
	res.siege_interval_seconds = 3.0
	res.siege_range_cells = 1.5
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


## Puts tower 4 one cell from the spawn.
func _tower_in_reach() -> void:
	(_mm._grid as _StubGrid).towers = [4]


## A sink that records each slam and answers with `landed`.
func _sink(landed: bool = true) -> Callable:
	return func(tower_id: int, damage: float, source: Vector2) -> bool:
		_calls.append([tower_id, damage, source])
		return landed


func _tower(ts: TowerSystem, id: int, pos: Vector2, hp: float = 100.0) -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = id
	state.world_position = pos
	state.foundation = FoundationComponent.new()
	state.power = PowerComponent.new()
	state.weapon = WeaponComponent.new()
	state.max_hp = hp
	state.current_hp = hp
	ts.placed_towers[id] = state
	return state


func test_breaker_winds_up_standing_still_then_slams() -> void:
	# Arrange
	var m := _spawn(_breaker())
	_tower_in_reach()
	_mm.tower_siege_sink = _sink()
	# Act + Assert: nothing until the interval runs out
	_mm._pass2c_archetype_behaviours(2.9)
	assert_int(_calls.size()).is_equal(0)
	assert_float(_mm._effective_speed(m)).is_greater(0.0)
	# It marks the tower and plants its feet; nothing has landed yet
	_mm._pass2c_archetype_behaviours(0.2)
	assert_int(_calls.size()).is_equal(0)
	assert_int(m.siege_target_id).is_equal(4)
	assert_float(m.blocked_remaining).is_equal_approx(MonsterManager.SIEGE_HOLD_SECONDS, 0.0001)
	assert_float(_mm._effective_speed(m)).is_equal(0.0)
	# The blow lands on the marked tower when the wind-up runs out
	_mm._pass2c_archetype_behaviours(MonsterManager.SIEGE_HOLD_SECONDS)
	assert_int(_calls.size()).is_equal(1)
	assert_int(_calls[0][0] as int).is_equal(4)
	assert_float(_calls[0][1] as float).is_equal(25.0)
	assert_vector(_calls[0][2] as Vector2).is_equal(m.global_position)
	# Wind-up + cooldown = the shipped interval, so slams keep their pace
	assert_float(m.siege_cooldown_remaining + MonsterManager.SIEGE_HOLD_SECONDS).is_equal_approx(3.0, 0.0001)


func test_marked_tower_gone_before_the_slam_retries_soon() -> void:
	var m := _spawn(_breaker())
	_tower_in_reach()
	_mm.tower_siege_sink = _sink(false)
	_mm._pass2c_archetype_behaviours(3.1)
	_mm._pass2c_archetype_behaviours(MonsterManager.SIEGE_HOLD_SECONDS)
	assert_float(m.siege_cooldown_remaining).is_equal_approx(MonsterManager.SIEGE_RETRY_SECONDS, 0.0001)


func test_breaker_with_no_tower_in_reach_keeps_walking_and_looks_again() -> void:
	var m := _spawn(_breaker())
	_mm.tower_siege_sink = _sink()
	_mm._pass2c_archetype_behaviours(3.1)
	assert_int(m.siege_target_id).is_equal(-1)
	assert_float(m.blocked_remaining).is_equal(0.0)
	assert_float(m.siege_cooldown_remaining).is_equal_approx(MonsterManager.SIEGE_RETRY_SECONDS, 0.0001)
	_tower_in_reach()
	_mm._pass2c_archetype_behaviours(MonsterManager.SIEGE_RETRY_SECONDS + 0.01)
	assert_int(m.siege_target_id).is_equal(4)


func test_stunned_breaker_holds_its_timer() -> void:
	var m := _spawn(_breaker())
	_tower_in_reach()
	_mm.tower_siege_sink = _sink()
	m.stun_remaining = 20.0
	_mm._pass2c_archetype_behaviours(10.0)
	assert_int(_calls.size()).is_equal(0)
	assert_float(m.siege_cooldown_remaining).is_equal_approx(3.0, 0.0001)


func test_siege_tower_damages_only_the_marked_tower() -> void:
	# Arrange
	var ts := TowerSystem.new()
	var near := _tower(ts, 1, Vector2(60, 0))
	var other := _tower(ts, 2, Vector2(100, 0))
	var far := _tower(ts, 3, Vector2(400, 0))
	var bus_spy := EventBusSpy.new()
	bus_spy.watch(GEventBus.tower_besieged)
	bus_spy.watch(GEventBus.tower_damaged)
	# Act
	var hit: bool = ts.siege_tower(1, 25.0, Vector2.ZERO)
	# Assert
	assert_bool(hit).is_true()
	assert_float(near.current_hp).is_equal(75.0)
	assert_float(other.current_hp).is_equal(100.0)
	assert_float(far.current_hp).is_equal(100.0)
	var besieged: Array = bus_spy.emissions.get("tower_besieged", []) as Array
	assert_int(besieged.size()).is_equal(1)
	assert_int(besieged[0][0] as int).is_equal(1)
	assert_int((bus_spy.emissions.get("tower_damaged", []) as Array).size()).is_equal(1)
	# A tower that is gone can't be hit
	assert_bool(ts.siege_tower(99, 25.0, Vector2.ZERO)).is_false()
	bus_spy.disconnect_all()
	ts.free()


func test_siege_destroys_a_tower_at_zero_hp() -> void:
	var ts := TowerSystem.new()
	var grid := _StubGrid.new()
	ts._grid = grid
	_tower(ts, 7, Vector2(30, 0), 40.0)
	var bus_spy := EventBusSpy.new()
	bus_spy.watch(GEventBus.tower_destroyed)
	assert_bool(ts.siege_tower(7, 25.0, Vector2.ZERO)).is_true()
	assert_bool(ts.placed_towers.has(7)).is_true()
	assert_bool(ts.siege_tower(7, 25.0, Vector2.ZERO)).is_true()
	assert_bool(ts.placed_towers.has(7)).is_false()
	assert_array(grid.removed).contains_exactly([7])
	assert_int((bus_spy.emissions.get("tower_destroyed", []) as Array).size()).is_equal(1)
	assert_bool(ts.damage_tower(7, 10.0)).is_false()
	bus_spy.disconnect_all()
	ts.free()


func test_slam_effect_draws_cracks_chips_and_dust_then_frees() -> void:
	var fx := SiegeSlamEffect.new()
	add_child(fx)
	fx.setup(Vector2(-40, 0), 7)
	assert_int(fx.crack_count()).is_equal(SiegeSlamEffect.CRACKS)
	assert_int(fx.chip_count()).is_equal(SiegeSlamEffect.CHIPS)
	# Drawn dust headless, the painted slam where there is a display (CI).
	assert_bool(fx.has_node("SlamDust") or fx.get_children().any(
			func(child: Node) -> bool: return child is EffekseerEmitter2D)).is_true()
	fx._process(SiegeSlamEffect.LIFETIME + 0.01)
	assert_bool(fx.is_queued_for_deletion()).is_true()


func test_instance_counts_slams() -> void:
	# Not in the tree and no heading yet: the lunge is skipped, the count still goes up.
	var inst: MonsterInstance = auto_free(MonsterInstance.new())
	inst.play_siege_slam()
	assert_int(inst.get_siege_slams()).is_equal(1)


func test_validation_and_shipped_wallbreaker() -> void:
	var bad := _breaker()
	bad.siege_damage = -1.0
	assert_array(bad.validate()).is_not_empty()
	bad = _breaker()
	bad.siege_range_cells = 5.0
	assert_array(bad.validate()).is_not_empty()
	assert_array(_breaker().validate()).is_empty()
	var shipped := load("res://assets/data/monsters/goblin_wallbreaker.tres") as MonsterResource
	assert_object(shipped).is_not_null()
	assert_bool(shipped.is_siege_breaker()).is_true()
	assert_array(shipped.validate()).is_empty()
	assert_bool(UnitModel3D.has_model(&"goblin_wallbreaker")).is_true()
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_foothills_waves.tres")
	assert_int(waves.count("goblin_wallbreaker")).is_equal(2)

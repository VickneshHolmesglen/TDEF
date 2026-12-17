extends GdUnitTestSuite

## Flying carrier (2026-12-18, Queue "Flying carrier: drops monsters
## mid-lane": Ashwing Broodmother). A carrier flyer drops carry_count ground
## monsters onto the lane cell nearest to it every carry_interval_seconds,
## carry_drops times; off the lane it waits. Stub pattern mirrors
## necromancer_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(roundi(pos.x / 64.0), roundi(pos.y / 64.0))

	func get_goal_cells() -> Array[Vector2i]:
		return [Vector2i(5, 0)]

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]


var _mm: MonsterManager
var _drop_events: Array = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_drop_events = []
	GEventBus.carrier_dropped.connect(_on_dropped)


func after_test() -> void:
	GEventBus.carrier_dropped.disconnect(_on_dropped)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(_mm)
	_mm.free()


func _on_dropped(_id: int, count: int, pos: Vector2) -> void:
	_drop_events.append([count, pos])


func _grub() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"grub"
	res.display_name = "Grub"
	res.base_hp = 45.0
	res.base_speed = 2.0
	res.drop_table_id = &"skitterling_drops"
	return res


func _carrier() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"carrier"
	res.display_name = "Carrier"
	res.base_hp = 150.0
	res.base_speed = 1.1
	res.drop_table_id = &"skitterling_drops"
	res.movement_type = "flying"
	res.carry_monster_id = &"grub"
	res.carry_count = 2
	res.carry_drops = 2
	res.carry_interval_seconds = 3.0
	return res


func _spawn_carrier() -> MonsterEntity:
	var grub := _grub()
	_mm._resource_table[grub.monster_id] = grub
	var res := _carrier()
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


func _grubs() -> Array[MonsterEntity]:
	var out: Array[MonsterEntity] = []
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e) and e.resource.monster_id == &"grub":
			out.append(e)
	return out


func test_drop_lands_cargo_on_the_nearest_lane_cell_and_falls_in() -> void:
	# Arrange: the carrier hovers right over lane cell (2, 0)
	var carrier := _spawn_carrier()
	carrier.global_position = Vector2(130.0, 6.0)
	# Act
	var dropped: bool = _mm.drop_cargo(carrier)
	_mm._spawn_pending_splits()
	# Assert
	assert_bool(dropped).is_true()
	assert_int(carrier.carry_drops_left).is_equal(1)
	var grubs := _grubs()
	assert_int(grubs.size()).is_equal(2)
	for g: MonsterEntity in grubs:
		assert_bool(g.resource.is_flying()).is_false()
		assert_int(g.path_step_index).is_equal(2)
		assert_str(String(g.affix)).is_equal("")
		assert_float(g.scaled_hp).is_equal_approx(45.0, 0.01)
		assert_float(g.monster_instance.get_drop_lift()).is_greater(0.0)
	assert_int(_drop_events.size()).is_equal(1)
	assert_int(_drop_events[0][0]).is_equal(2)
	assert_vector(_drop_events[0][1]).is_equal(Vector2(128.0, 0.0))


func test_no_drop_while_off_the_lane() -> void:
	var carrier := _spawn_carrier()
	carrier.global_position = Vector2(128.0, 64.0 * 3.0)
	assert_bool(_mm.drop_cargo(carrier)).is_false()
	_mm._spawn_pending_splits()
	assert_int(_grubs().size()).is_equal(0)
	assert_int(carrier.carry_drops_left).is_equal(2)
	assert_int(_drop_events.size()).is_equal(0)


func test_tick_drops_every_interval_until_empty_and_stun_holds_it() -> void:
	var carrier := _spawn_carrier()
	carrier.global_position = Vector2(64.0, 0.0)
	_mm._tick_carry(carrier, 2.9)
	assert_int(carrier.carry_drops_left).is_equal(2)
	_mm._tick_carry(carrier, 0.2)
	assert_int(carrier.carry_drops_left).is_equal(1)
	# A stunned carrier holds its timer
	carrier.stun_remaining = 1.0
	_mm._tick_carry(carrier, 5.0)
	assert_int(carrier.carry_drops_left).is_equal(1)
	carrier.stun_remaining = 0.0
	_mm._tick_carry(carrier, 3.0)
	_mm._tick_carry(carrier, 3.0)
	_mm._tick_carry(carrier, 3.0)
	assert_int(carrier.carry_drops_left).is_equal(0)
	_mm._spawn_pending_splits()
	assert_int(_grubs().size()).is_equal(4)
	assert_int(_drop_events.size()).is_equal(2)


func test_off_lane_retries_quickly() -> void:
	var carrier := _spawn_carrier()
	carrier.global_position = Vector2(64.0, 64.0 * 3.0)
	_mm._tick_carry(carrier, 3.0)
	assert_float(carrier.carry_cooldown_remaining).is_equal_approx(MonsterManager.CARRY_RETRY_SECONDS, 0.001)
	carrier.global_position = Vector2(64.0, 0.0)
	_mm._tick_carry(carrier, MonsterManager.CARRY_RETRY_SECONDS)
	assert_int(carrier.carry_drops_left).is_equal(1)


func test_killed_carrier_drops_nothing() -> void:
	var carrier := _spawn_carrier()
	_mm._emit_death(carrier, &"tower")
	_mm.active_monsters.erase(carrier)
	_mm._pending_deaths.clear()
	_mm._spawn_pending_splits()
	assert_int(_grubs().size()).is_equal(0)


func test_carrier_never_rolls_splitting() -> void:
	var res := _carrier()
	res.tier = 1
	_mm.affix_rng.seed = 7
	for i: int in 200:
		assert_str(String(_mm._roll_affix(res, false, 9))).is_not_equal("splitting")


func test_validation() -> void:
	var res := _carrier()
	assert_bool(res.is_carrier()).is_true()
	assert_array(res.validate()).is_empty()
	res.movement_type = "ground"
	assert_array(res.validate()).is_not_empty()
	res = _carrier()
	res.carry_monster_id = &"carrier"
	assert_array(res.validate()).is_not_empty()
	res = _carrier()
	res.carry_count = 9
	assert_array(res.validate()).is_not_empty()


func test_shipped_broodmother() -> void:
	var res := load("res://assets/data/monsters/ashwing_broodmother.tres") as MonsterResource
	assert_object(res).is_not_null()
	assert_bool(res.is_carrier()).is_true()
	assert_bool(res.is_flying()).is_true()
	assert_array(res.validate()).is_empty()
	assert_bool(ResourceLoader.exists("res://assets/data/monsters/%s.tres" % res.carry_monster_id)).is_true()
	assert_bool(UnitModel3D.has_model(res.monster_id)).is_true()
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_ashfields_waves.tres")
	assert_bool(waves.contains("&\"ashwing_broodmother\"")).is_true()

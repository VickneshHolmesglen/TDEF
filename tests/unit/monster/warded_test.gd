extends GdUnitTestSuite

## Warded role (2026-12-21, Queue "Give each map that reuses the common roster
## one monster of its own", slice 4: The Gap's Runeling). An intact rune ward
## swallows the next ward_hits tower or hero hits whole; once broken it
## re-forms after ward_regrow_seconds without a hit. Damage over time is not
## stopped. Stubs mirror shardback_test.gd.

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


func _runeling() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"runeling_test"
	res.display_name = "Runeling"
	res.base_hp = 100.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	res.ward_hits = 1
	res.ward_regrow_seconds = 5.0
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


## One hit of `amount` (0 = tower, 1 = hero), resolved through Pass 1.
func _hit(m: MonsterEntity, amount: int, source_type: int = 0) -> float:
	var hp: float = m.current_hp
	var dmg := MonsterDamageTaken.new()
	dmg.entity_id = m.entity_id
	dmg.amount = amount
	dmg.source_type = source_type
	_mm._on_monster_damage_taken(dmg)
	_mm._pass1_damage()
	return hp - m.current_hp


func test_ward_swallows_first_hit_then_hits_land() -> void:
	# Arrange
	var m := _spawn(_runeling())
	assert_int(_mm.ward_remaining(m.entity_id)).is_equal(1)
	# Act / Assert: tower hit swallowed, then hits land in full
	assert_float(_hit(m, 40)).is_equal_approx(0.0, 0.001)
	assert_int(_mm.ward_remaining(m.entity_id)).is_equal(0)
	assert_float(_hit(m, 40)).is_equal_approx(40.0, 0.001)
	assert_float(_hit(m, 30, 1)).is_equal_approx(30.0, 0.001)


func test_ward_swallows_a_hero_hit_too() -> void:
	var m := _spawn(_runeling())
	assert_float(_hit(m, 60, 1)).is_equal_approx(0.0, 0.001)
	assert_float(_hit(m, 60, 1)).is_equal_approx(60.0, 0.001)


func test_ward_two_charges_swallow_two_hits() -> void:
	var res := _runeling()
	res.ward_hits = 2
	var m := _spawn(res)
	assert_float(_hit(m, 10)).is_equal_approx(0.0, 0.001)
	assert_float(_hit(m, 10)).is_equal_approx(0.0, 0.001)
	assert_float(_hit(m, 10)).is_equal_approx(10.0, 0.001)


func test_ward_reforms_only_after_regrow_seconds_unhit() -> void:
	var m := _spawn(_runeling())
	_hit(m, 20)
	_mm._pass2c_archetype_behaviours(4.0)
	assert_int(m.ward_remaining).is_equal(0)
	# A hit restarts the countdown.
	_hit(m, 5)
	_mm._pass2c_archetype_behaviours(4.0)
	assert_int(m.ward_remaining).is_equal(0)
	_mm._pass2c_archetype_behaviours(1.01)
	assert_int(m.ward_remaining).is_equal(1)
	assert_float(_hit(m, 20)).is_equal_approx(0.0, 0.001)


func test_ward_never_reforms_with_zero_regrow() -> void:
	var res := _runeling()
	res.ward_regrow_seconds = 0.0
	var m := _spawn(res)
	_hit(m, 20)
	_mm._pass2c_archetype_behaviours(60.0)
	assert_int(m.ward_remaining).is_equal(0)


func test_ward_does_not_stop_damage_over_time() -> void:
	var m := _spawn(_runeling())
	var hp: float = m.current_hp
	_mm._apply_status_damage(m, 15.0, &"poison")
	assert_float(hp - m.current_hp).is_equal_approx(15.0, 0.001)
	assert_int(m.ward_remaining).is_equal(1)


func test_ward_break_emits_signal() -> void:
	var m := _spawn(_runeling())
	var got: Array[int] = []
	var cb := func(id: int, _pos: Vector2, remaining: int) -> void:
		got.append(id)
		got.append(remaining)
	GEventBus.monster_ward_broken.connect(cb)
	_hit(m, 20)
	_hit(m, 20)
	GEventBus.monster_ward_broken.disconnect(cb)
	assert_array(got).is_equal([m.entity_id, 0])


func test_unwarded_monsters_are_unaffected() -> void:
	var res := _runeling()
	res.ward_hits = 0
	var m := _spawn(res)
	assert_bool(res.is_warded()).is_false()
	assert_float(_hit(m, 20)).is_equal_approx(20.0, 0.001)
	assert_int(_mm.ward_remaining(m.entity_id)).is_equal(0)


func test_ward_validation_rejects_bad_values() -> void:
	var res := _runeling()
	assert_array(res.validate()).is_empty()
	res.ward_hits = 5
	assert_int(res.validate().size()).is_equal(1)
	res.ward_hits = 1
	res.ward_regrow_seconds = -1.0
	assert_int(res.validate().size()).is_equal(1)


func test_ward_instance_shows_ring_and_pops() -> void:
	var inst := MonsterManager.MONSTER_INSTANCE_SCENE.instantiate() as MonsterInstance
	add_child(inst)
	inst.set_ward(1)
	assert_int(inst.get_ward_charges()).is_equal(1)
	inst.play_ward_pop(0)
	assert_int(inst.get_ward_charges()).is_equal(0)
	assert_float(inst.get_ward_pop_t()).is_greater(0.0)
	inst.free()


func test_runeling_shipped_has_a_model_and_walks_the_gap() -> void:
	var res := load("res://assets/data/monsters/runeling.tres") as MonsterResource
	assert_object(res).is_not_null()
	assert_bool(res.is_warded()).is_true()
	assert_array(res.validate()).is_empty()
	assert_bool(UnitModel3D.has_model(&"runeling")).is_true()
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_gap_waves.tres")
	assert_int(waves.count("&\"runeling\"")).is_equal(3)


func test_swallowed_hit_shows_no_damage_number() -> void:
	var m := _spawn(_runeling())
	var amounts: Array[int] = []
	var cb := func(_id: int, _pos: Vector2, amount: int, _crit: bool) -> void:
		amounts.append(amount)
	GEventBus.monster_damage_number_requested.connect(cb)
	_hit(m, 25)
	_hit(m, 25)
	GEventBus.monster_damage_number_requested.disconnect(cb)
	assert_array(amounts).is_equal([25])


func test_damage_number_pop_spawns_a_word() -> void:
	var host := Control.new()
	add_child(host)
	var label := DamageNumberPop.spawn_text(host, Vector2(10, 10), "Warded!", MonsterInstance.WARD_COLOR)
	assert_str(label.text).is_equal("Warded!")
	assert_object(label.modulate).is_equal(MonsterInstance.WARD_COLOR)
	host.free()

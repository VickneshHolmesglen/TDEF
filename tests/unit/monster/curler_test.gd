extends GdUnitTestSuite

## Curler role (2026-12-20, Queue "Give each map that reuses the common roster
## one monster of its own", slice 1: The Narrows' Cragcurl). A burst of damage
## (curl_trigger_fraction of max HP within ~CURL_WINDOW_SECONDS) rolls it up:
## it stops for curl_duration_seconds and hits lose curl_damage_reduction;
## damage over time seeps through. Then curl_cooldown_seconds before the next.
## Stub pattern mirrors siege_breaker_test.gd.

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


func _curler() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"curler"
	res.display_name = "Curler"
	res.base_hp = 1000.0
	res.base_speed = 1.0
	res.drop_table_id = &"brute_drops"
	res.curl_trigger_fraction = 0.2
	res.curl_duration_seconds = 2.0
	res.curl_damage_reduction = 0.6
	res.curl_cooldown_seconds = 4.0
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


## One tower hit of `amount`, resolved through Pass 1.
func _hit(m: MonsterEntity, amount: int, source_type: int = 0) -> void:
	var dmg := MonsterDamageTaken.new()
	dmg.entity_id = m.entity_id
	dmg.amount = amount
	dmg.source_type = source_type
	_mm._on_monster_damage_taken(dmg)
	_mm._pass1_damage()


func test_curler_burst_past_trigger_curls_and_stops() -> void:
	# Arrange
	var m := _spawn(_curler())
	var trigger: float = 0.2 * m.scaled_hp
	# Act: just under the trigger, then over it
	_hit(m, int(trigger) - 10)
	assert_float(m.curl_remaining).is_equal(0.0)
	assert_float(_mm._effective_speed(m)).is_greater(0.0)
	_hit(m, 20)
	# Assert
	assert_float(m.curl_remaining).is_equal_approx(2.0, 0.0001)
	assert_bool(_mm.is_curled(m.entity_id)).is_true()
	assert_float(_mm._effective_speed(m)).is_equal(0.0)


func test_curled_hits_lose_the_reduction_share_from_towers_and_hero() -> void:
	var m := _spawn(_curler())
	m.curl_remaining = 2.0
	var hp: float = m.current_hp
	_hit(m, 100)
	assert_float(hp - m.current_hp).is_equal_approx(40.0, 0.001)
	hp = m.current_hp
	_hit(m, 100, 1)
	assert_float(hp - m.current_hp).is_equal_approx(40.0, 0.001)


func test_damage_over_time_seeps_through_the_curl() -> void:
	var m := _spawn(_curler())
	m.curl_remaining = 2.0
	var hp: float = m.current_hp
	_mm._apply_status_damage(m, 50.0, &"poison")
	assert_float(hp - m.current_hp).is_equal_approx(50.0, 0.001)


func test_curler_unrolls_then_cools_down_before_curling_again() -> void:
	# Arrange: curled by a big hit
	var m := _spawn(_curler())
	_hit(m, int(0.25 * m.scaled_hp))
	assert_bool(_mm.is_curled(m.entity_id)).is_true()
	# Act: the curl runs out
	_mm._pass2c_archetype_behaviours(2.01)
	# Assert: unrolled, cooling down; a burst now does not curl it
	assert_bool(_mm.is_curled(m.entity_id)).is_false()
	assert_float(m.curl_cooldown_remaining).is_equal_approx(4.0, 0.0001)
	_hit(m, int(0.25 * m.scaled_hp))
	assert_bool(_mm.is_curled(m.entity_id)).is_false()
	# After the cooldown a burst curls it again
	_mm._pass2c_archetype_behaviours(4.01)
	_hit(m, int(0.25 * m.scaled_hp))
	assert_bool(_mm.is_curled(m.entity_id)).is_true()


func test_slow_chip_damage_drains_away_and_never_curls() -> void:
	# 10 % of the trigger every 0.5 s drains faster than it fills (a full
	# trigger drains over CURL_WINDOW_SECONDS).
	var m := _spawn(_curler())
	var chip: int = int(0.2 * m.scaled_hp * 0.1)
	for i: int in 30:
		_hit(m, chip)
		_mm._pass2c_archetype_behaviours(0.5)
	assert_bool(_mm.is_curled(m.entity_id)).is_false()


func test_non_curler_is_unaffected() -> void:
	var res := _curler()
	res.curl_trigger_fraction = 0.0
	var m := _spawn(res)
	_hit(m, int(0.5 * m.scaled_hp))
	assert_float(m.curl_remaining).is_equal(0.0)


func test_curl_validation_rejects_out_of_range_values() -> void:
	var res := _curler()
	assert_array(res.validate()).is_empty()
	res.curl_damage_reduction = 0.95
	res.curl_trigger_fraction = 1.5
	res.curl_cooldown_seconds = -1.0
	assert_int(res.validate().size()).is_equal(3)


func test_shipped_cragcurl_curls_has_a_model_and_walks_the_narrows() -> void:
	var res := load("res://assets/data/monsters/cragcurl.tres") as MonsterResource
	assert_object(res).is_not_null()
	assert_bool(res.is_curler()).is_true()
	assert_array(res.validate()).is_empty()
	assert_bool(UnitModel3D.has_model(&"cragcurl")).is_true()
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_narrows_waves.tres")
	assert_int(waves.count("&\"cragcurl\"")).is_equal(3)

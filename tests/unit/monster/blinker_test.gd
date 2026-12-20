extends GdUnitTestSuite

## Blinker role (2026-12-21, Queue "Give each map that reuses the common
## roster one monster of its own", slice 3: The Riftgate's Rift Warper). Every
## blink_interval_seconds it jumps blink_cells ahead along its path; a slow,
## stun or block pins it (retry after BLINK_RETRY_SECONDS); a blink never
## reaches the gate. Stubs mirror shardback_test.gd with a longer lane.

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
		var path: Array[Vector2i] = []
		for x: int in 8:
			path.append(Vector2i(x, 0))
		return path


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


func _warper() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"rift_warper_test"
	res.display_name = "Rift Warper"
	res.base_hp = 100.0
	res.base_speed = 1.0
	res.drop_table_id = &"hound_drops"
	res.blink_cells = 2.0
	res.blink_interval_seconds = 4.0
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


func test_blinker_jumps_two_cells_ahead_when_the_timer_runs_out() -> void:
	# Arrange
	var m := _spawn(_warper())
	var start: Vector2 = m.path_anchor
	# Act / Assert: not yet due
	_mm._pass2c_archetype_behaviours(3.9)
	assert_vector(m.path_anchor).is_equal(start)
	_mm._pass2c_archetype_behaviours(0.2)
	# Assert: 2 cells (128 px) further along the lane, timer reset
	assert_float(m.path_anchor.x - start.x).is_equal_approx(128.0, 0.01)
	assert_float(m.blink_cooldown_remaining).is_equal_approx(4.0, 0.01)


func test_blinker_is_pinned_by_stun_slow_and_block() -> void:
	for pin: int in 3:
		var m := _spawn(_warper())
		var start: Vector2 = m.path_anchor
		match pin:
			0: _mm.apply_stun(m.entity_id, 2.0)
			1: _mm._apply_slow_effect(m.entity_id, 0.3, 2.0)
			2: _mm.apply_block(m.entity_id, 2.0)
		assert_bool(_mm.is_blink_pinned(m)).is_true()
		_mm._pass2c_archetype_behaviours(4.1)
		assert_vector(m.path_anchor).is_equal(start)
		assert_float(m.blink_cooldown_remaining).is_equal_approx(MonsterManager.BLINK_RETRY_SECONDS, 0.01)


func test_blinker_blinks_after_the_pin_wears_off() -> void:
	var m := _spawn(_warper())
	var start: Vector2 = m.path_anchor
	_mm.apply_block(m.entity_id, 0.3)
	_mm._pass2c_archetype_behaviours(4.1)
	m.blocked_remaining = 0.0
	_mm._pass2c_archetype_behaviours(0.6)
	assert_float(m.path_anchor.x - start.x).is_equal_approx(128.0, 0.01)


func test_blink_never_reaches_the_gate() -> void:
	var m := _spawn(_warper())
	var last: int = m.current_path.size() - 1
	m.path_step_index = last - 1
	m.path_anchor = Vector2(m.current_path[last - 2]) * 64.0
	var moved: float = _mm.blink_forward(m, 4.0)
	assert_float(moved).is_equal_approx(64.0, 0.01)
	assert_int(m.path_step_index).is_equal(last)
	assert_int(m.lifecycle_state).is_not_equal(MonsterEntity.State.BREACHED)
	assert_float(_mm.blink_forward(m, 2.0)).is_equal(0.0)


func test_blink_reports_each_cell_it_passes() -> void:
	var m := _spawn(_warper())
	var cells: Array[Vector2i] = []
	var on_cell := func(_id: int, cell: Vector2i, _step: int) -> void: cells.append(cell)
	GEventBus.monster_cell_entered.connect(on_cell)
	m.path_anchor = Vector2.ZERO
	m.path_step_index = 1
	_mm.blink_forward(m, 2.0)
	GEventBus.monster_cell_entered.disconnect(on_cell)
	assert_array(cells).is_equal([Vector2i(1, 0), Vector2i(2, 0)])


func test_non_blinkers_never_blink() -> void:
	var res := _warper()
	res.blink_cells = 0.0
	var m := _spawn(res)
	var start: Vector2 = m.path_anchor
	_mm._pass2c_archetype_behaviours(10.0)
	assert_vector(m.path_anchor).is_equal(start)


func test_blinker_validation_rejects_bad_values() -> void:
	var res := _warper()
	assert_array(res.validate()).is_empty()
	res.blink_cells = 6.0
	assert_int(res.validate().size()).is_equal(1)
	res.blink_cells = -1.0
	assert_int(res.validate().size()).is_equal(1)


func test_blinker_instance_plays_the_rift_tear() -> void:
	var inst := MonsterManager.MONSTER_INSTANCE_SCENE.instantiate() as MonsterInstance
	add_child(inst)
	inst.play_blink(Vector2(-128.0, 0.0))
	assert_float(inst.get_blink_t()).is_greater(0.0)
	inst.free()


func test_rift_warper_shipped_has_a_model_and_walks_the_riftgate() -> void:
	var res := load("res://assets/data/monsters/rift_warper.tres") as MonsterResource
	assert_object(res).is_not_null()
	assert_bool(res.is_blinker()).is_true()
	assert_array(res.validate()).is_empty()
	assert_bool(UnitModel3D.has_model(&"rift_warper")).is_true()
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_riftgate_waves.tres")
	assert_int(waves.count("&\"rift_warper\"")).is_equal(3)

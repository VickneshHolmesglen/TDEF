extends GdUnitTestSuite

## Charger role (2026-12-16, Queue "Charger: winds up visibly, then sprints
## in bursts": Goblin Charger). A dasher with dash_windup_seconds > 0 plants
## its feet (CHARGE_WINDUP_SPEED_MULT) for the wind-up, then bursts; a stun
## during the wind-up cancels that charge. Stub pattern mirrors necromancer_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(roundi(pos.x / 64.0), roundi(pos.y / 64.0))

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]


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


func _charger(windup: float = 0.8) -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"charger"
	res.display_name = "Charger"
	res.base_hp = 100.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	res.dash_speed_multiplier = 3.0
	res.dash_duration_seconds = 0.9
	res.dash_interval_seconds = 3.6
	res.dash_windup_seconds = windup
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


func test_cooldown_starts_a_windup_then_the_burst() -> void:
	var m := _spawn(_charger())
	m.dash_cooldown_remaining = 0.05
	_mm._tick_dash(m, 0.1)
	assert_float(m.windup_remaining).is_equal_approx(0.8, 0.001)
	assert_float(m.dash_remaining).is_equal(0.0)
	_mm._tick_dash(m, 0.5)
	assert_float(m.windup_remaining).is_equal_approx(0.3, 0.001)
	assert_float(m.dash_remaining).is_equal(0.0)
	_mm._tick_dash(m, 0.31)
	assert_float(m.windup_remaining).is_equal(0.0)
	assert_float(m.dash_remaining).is_equal_approx(0.9, 0.001)


func test_windup_plants_then_burst_sprints() -> void:
	var m := _spawn(_charger())
	var base: float = _mm._effective_speed(m)
	m.windup_remaining = 0.5
	assert_float(_mm._effective_speed(m)).is_equal_approx(base * MonsterManager.CHARGE_WINDUP_SPEED_MULT, 0.0001)
	m.windup_remaining = 0.0
	m.dash_remaining = 0.5
	assert_float(_mm._effective_speed(m)).is_equal_approx(base * 3.0, 0.0001)


func test_stun_during_windup_cancels_the_charge() -> void:
	var m := _spawn(_charger())
	m.windup_remaining = 0.4
	m.dash_cooldown_remaining = 3.6
	m.stun_remaining = 0.5
	_mm._tick_dash(m, 0.1)
	assert_float(m.windup_remaining).is_equal(0.0)
	m.stun_remaining = 0.0
	_mm._tick_dash(m, 0.5)
	assert_float(m.dash_remaining).is_equal(0.0)  # waits for the next interval
	assert_float(m.dash_cooldown_remaining).is_equal_approx(3.1, 0.001)


func test_plain_dasher_still_bursts_at_once() -> void:
	var res := _charger(0.0)
	assert_bool(res.is_dasher()).is_true()
	assert_bool(res.is_charger()).is_false()
	var m := _spawn(res)
	m.dash_cooldown_remaining = 0.05
	_mm._tick_dash(m, 0.1)
	assert_float(m.windup_remaining).is_equal(0.0)
	assert_float(m.dash_remaining).is_equal_approx(0.9, 0.001)


func test_instance_shows_windup_and_sprint() -> void:
	var inst: MonsterInstance = auto_free(MonsterInstance.new())
	inst.set_charge(0.25, false)
	assert_float(inst.get_charge_progress()).is_equal_approx(0.25, 0.001)
	assert_bool(inst.is_sprinting()).is_false()
	inst.set_charge(-1.0, true)
	assert_float(inst.get_charge_progress()).is_equal(-1.0)
	assert_bool(inst.is_sprinting()).is_true()
	assert_vector(MonsterInstance.charge_tremble(-1.0, 0.3)).is_equal(Vector2.ZERO)


func test_validate_rejects_bad_windup() -> void:
	var res := _charger()
	assert_array(res.validate()).is_empty()
	res.dash_windup_seconds = -0.1
	assert_array(res.validate()).is_not_empty()
	res.dash_windup_seconds = 4.0
	assert_array(res.validate()).is_not_empty()


func test_shipped_charger_content() -> void:
	var res := load("res://assets/data/monsters/goblin_charger.tres") as MonsterResource
	assert_object(res).is_not_null()
	assert_bool(res.is_charger()).is_true()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(0)
	assert_bool(UnitModel3D.has_model(&"goblin_charger")).is_true()
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_mirefen_waves.tres")
	assert_bool(waves.contains("goblin_charger")).is_true()
	var hound := load("res://assets/data/monsters/rift_hound.tres") as MonsterResource
	assert_bool(hound.is_charger()).is_false()  # the Rift Hound keeps its instant bursts


func test_a_charge_is_announced_as_it_winds_up() -> void:
	var feats: Array[StringName] = []
	var hear: Callable = func(feat: StringName, _at: Vector2) -> void: feats.append(feat)
	GEventBus.monster_feat.connect(hear)
	var m := _spawn(_charger())
	m.dash_cooldown_remaining = 0.05
	_mm._tick_dash(m, 0.1)
	_mm._tick_dash(m, 0.1)
	GEventBus.monster_feat.disconnect(hear)
	assert_array(feats).is_equal([&"charge"] as Array[StringName])

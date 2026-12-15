extends GdUnitTestSuite

## Necromancer role (2026-12-16, Queue "Necromancer: raises fallen monsters
## once": Goblin Necromancer). Killed monsters leave a body for
## CORPSE_LIFETIME_SECONDS; a necromancer raises the nearest ones in reach as
## "risen" copies at raise_hp_fraction of their max HP. Risen bodies leave no
## corpse, so each monster rises at most once. Stub pattern mirrors thief_test.gd.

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
var _raised_events: Array = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_raised_events = []
	GEventBus.monsters_raised.connect(_on_raised)


func after_test() -> void:
	GEventBus.monsters_raised.disconnect(_on_raised)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(_mm)
	_mm.free()


func _on_raised(_id: int, count: int, _pos: Vector2) -> void:
	_raised_events.append(count)


func _grunt() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"grunt"
	res.display_name = "Grunt"
	res.base_hp = 100.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	return res


func _necro() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"necro"
	res.display_name = "Necro"
	res.base_hp = 90.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	res.raise_interval_seconds = 7.0
	res.raise_radius_cells = 3
	res.raise_count = 2
	res.raise_hp_fraction = 0.5
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


## Kills `m` the way a tower would and drops it from the active list.
func _kill(m: MonsterEntity) -> void:
	_mm._emit_death(m, &"tower")
	_mm.active_monsters.erase(m)
	_mm._pending_deaths.clear()


func _risen() -> Array[MonsterEntity]:
	var out: Array[MonsterEntity] = []
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e) and e.affix == MonsterManager.AFFIX_RISEN:
			out.append(e)
	return out


func test_necromancer_raises_nearby_bodies_at_half_hp() -> void:
	# Arrange: two grunts die next to the necromancer
	var necro := _spawn(_necro())
	var a := _spawn(_grunt())
	var b := _spawn(_grunt())
	_kill(a)
	_kill(b)
	assert_int(_mm.get_corpse_count()).is_equal(2)
	# Act
	var raised: int = _mm.raise_corpses(necro)
	_mm._spawn_pending_splits()
	# Assert
	assert_int(raised).is_equal(2)
	var risen := _risen()
	assert_int(risen.size()).is_equal(2)
	assert_float(risen[0].scaled_hp).is_equal_approx(a.scaled_hp * 0.5, 0.01)
	assert_int(risen[0].lifecycle_state).is_equal(MonsterEntity.State.ACTIVE)
	assert_int(_mm.get_corpse_count()).is_equal(0)
	assert_array(_raised_events).is_equal([2])
	assert_str(String(risen[0].monster_instance.get_affix())).is_equal("risen")


func test_risen_monster_leaves_no_body_so_it_rises_only_once() -> void:
	var necro := _spawn(_necro())
	_kill(_spawn(_grunt()))
	_mm.raise_corpses(necro)
	_mm._spawn_pending_splits()
	var risen: MonsterEntity = _risen()[0]
	# Act: the risen copy dies again
	_kill(risen)
	# Assert
	assert_int(_mm.get_corpse_count()).is_equal(0)
	assert_int(_mm.raise_corpses(necro)).is_equal(0)


func test_raise_takes_at_most_raise_count_nearest_bodies() -> void:
	var necro := _spawn(_necro())
	for i: int in 3:
		_kill(_spawn(_grunt()))
	assert_int(_mm.raise_corpses(necro)).is_equal(2)
	assert_int(_mm.get_corpse_count()).is_equal(1)


func test_bodies_out_of_reach_or_too_old_are_not_raised() -> void:
	var necro := _spawn(_necro())
	var far := _spawn(_grunt())
	far.global_position = necro.global_position + Vector2(64.0 * 10.0, 0.0)
	_kill(far)
	assert_int(_mm.raise_corpses(necro)).is_equal(0)
	var near := _spawn(_grunt())
	_kill(near)
	_mm._corpse_clock += MonsterManager.CORPSE_LIFETIME_SECONDS + 0.1
	assert_int(_mm.raise_corpses(necro)).is_equal(0)
	assert_int(_mm.get_corpse_count()).is_equal(0)


func test_necromancer_and_boss_leave_no_body() -> void:
	var necro := _spawn(_necro())
	var boss_res := _grunt()
	boss_res.monster_id = &"bigboss"
	boss_res.tier = 2
	_kill(_spawn(boss_res))
	_kill(_spawn(_necro()))
	assert_int(_mm.get_corpse_count()).is_equal(0)
	assert_int(_mm.raise_corpses(necro)).is_equal(0)


func test_raise_timer_retries_quickly_when_nothing_to_raise_and_stun_holds_it() -> void:
	var necro := _spawn(_necro())
	assert_float(necro.raise_cooldown_remaining).is_equal_approx(7.0, 0.001)
	necro.raise_cooldown_remaining = 0.01
	_mm._tick_raise(necro, 0.1)
	assert_float(necro.raise_cooldown_remaining).is_equal_approx(MonsterManager.RAISE_RETRY_SECONDS, 0.001)
	_kill(_spawn(_grunt()))
	necro.stun_remaining = 1.0
	necro.raise_cooldown_remaining = 0.01
	_mm._tick_raise(necro, 0.1)
	assert_float(necro.raise_cooldown_remaining).is_equal_approx(0.01, 0.001)
	necro.stun_remaining = 0.0
	_mm._tick_raise(necro, 0.1)
	assert_float(necro.raise_cooldown_remaining).is_equal_approx(7.0, 0.001)


func test_risen_rewards_are_reduced_and_never_lure() -> void:
	assert_float(MonsterManager.affix_reward_multiplier(MonsterManager.AFFIX_RISEN)).is_equal(0.25)
	var e := MonsterEntity.new()
	e.resource = _grunt()
	e.resource.menagerie_attraction_drop_chance = 0.05
	e.affix = MonsterManager.AFFIX_RISEN
	assert_float(MonsterManager.lure_chance_for(e)).is_equal(0.0)
	e.free()


func test_validate_rejects_bad_raise_values() -> void:
	var res := _necro()
	assert_array(res.validate()).is_empty()
	res.raise_hp_fraction = 0.0
	assert_array(res.validate()).is_not_empty()
	res.raise_hp_fraction = 0.5
	res.raise_count = -1
	assert_array(res.validate()).is_not_empty()


func test_shipped_necromancer_content() -> void:
	var res := load("res://assets/data/monsters/goblin_necromancer.tres") as MonsterResource
	assert_object(res).is_not_null()
	assert_bool(res.is_necromancer()).is_true()
	assert_array(res.validate()).is_empty()
	assert_bool(UnitModel3D.has_model(&"goblin_necromancer")).is_true()
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_ashfields_waves.tres")
	assert_bool(waves.contains("goblin_necromancer")).is_true()

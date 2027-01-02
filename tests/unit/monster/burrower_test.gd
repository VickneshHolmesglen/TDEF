extends GdUnitTestSuite

## Burrower role (2026-12-07, Queue "New monster roles", slice 1: Goblin
## Sapper). A burrower walks the surface for burrow_interval_seconds, then
## tunnels for burrow_duration_seconds at burrow_speed_multiplier: untargetable
## by towers and the Hero, direct hits miss, DoTs keep ticking. Stub pattern
## mirrors dash_haste_test.gd.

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


func _sapper() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"sapper"
	res.display_name = "Sapper"
	res.base_hp = 100.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	res.burrow_interval_seconds = 3.0
	res.burrow_duration_seconds = 2.0
	res.burrow_speed_multiplier = 1.5
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


func _hit(entity: MonsterEntity, amount: int) -> void:
	var dmg := MonsterDamageTaken.new()
	dmg.entity_id = entity.entity_id
	dmg.amount = amount
	_mm._pending_damage.append(dmg)
	_mm._pass1_damage()


func test_burrower_digs_after_interval_speeds_up_and_resurfaces() -> void:
	# Arrange
	var m := _spawn(_sapper())
	var base: float = _mm._effective_speed(m)
	# Act + Assert: on the surface until the interval runs out
	_mm._pass2c_archetype_behaviours(2.9)
	assert_bool(m.burrowed).is_false()
	_mm._pass2c_archetype_behaviours(0.2)
	assert_bool(m.burrowed).is_true()
	assert_float(_mm._effective_speed(m)).is_equal_approx(base * 1.5, 0.0001)
	# Back up after the 2 s tunnel, at base speed, and digs again 3 s later
	_mm._pass2c_archetype_behaviours(2.05)
	assert_bool(m.burrowed).is_false()
	assert_float(_mm._effective_speed(m)).is_equal_approx(base, 0.0001)
	_mm._pass2c_archetype_behaviours(3.05)
	assert_bool(m.burrowed).is_true()


func test_burrowed_monster_is_untargetable_and_direct_hits_miss() -> void:
	var m := _spawn(_sapper())
	assert_bool(_mm.is_monster_targetable(m.entity_id)).is_true()
	_mm._pass2c_archetype_behaviours(3.1)
	assert_bool(_mm.is_monster_targetable(m.entity_id)).is_false()
	var hp: float = m.current_hp
	_hit(m, 30)
	assert_float(m.current_hp).is_equal(hp)
	# Surfaced: the next hit lands
	_mm._pass2c_archetype_behaviours(2.1)
	_hit(m, 30)
	assert_float(m.current_hp).is_equal_approx(hp - 30.0, 0.001)


func test_burrowed_monster_still_takes_damage_over_time() -> void:
	var m := _spawn(_sapper())
	_mm._pass2c_archetype_behaviours(3.1)
	_mm._apply_dot_effect(m.entity_id, "burn", 0.2, 1.0)
	var hp: float = m.current_hp
	_mm._pass1b_status_effects(1.0)
	assert_float(m.current_hp).is_less(hp)


func test_stun_on_the_surface_holds_the_dig_timer() -> void:
	var m := _spawn(_sapper())
	m.stun_remaining = 10.0
	_mm._pass2c_archetype_behaviours(5.0)
	assert_bool(m.burrowed).is_false()
	assert_float(m.burrow_cooldown_remaining).is_equal_approx(3.0, 0.0001)


func test_unknown_monster_counts_as_targetable() -> void:
	assert_bool(_mm.is_monster_targetable(987654)).is_true()


func test_tower_and_hero_skip_untargetable_monsters() -> void:
	# TowerSystem.can_target asks the injected source.
	var ts := TowerSystem.new()
	var state := TowerMissionState.new()
	state.weapon = WeaponComponent.new()
	assert_bool(ts.can_target(state, {}, 7)).is_true()
	ts.monster_targetable_source = func(_id: int) -> bool: return false
	assert_bool(ts.can_target(state, {}, 7)).is_false()
	ts.free()
	# Hero._is_targetable does the same.
	var hero := Hero.new()
	assert_bool(hero._is_targetable(7)).is_true()
	hero.monster_targetable_source = func(_id: int) -> bool: return false
	assert_bool(hero._is_targetable(7)).is_false()
	hero.free()


func test_goblin_sapper_content_is_valid_and_in_foothills_wave_6() -> void:
	var sapper: MonsterResource = load("res://assets/data/monsters/goblin_sapper.tres")
	assert_array(sapper.validate()).is_empty()
	assert_bool(sapper.is_burrower()).is_true()
	assert_int(sapper.tier).is_equal(0)
	var waves: WaveConfig = load("res://assets/data/waves/the_foothills_waves.tres")
	var ids: Array[StringName] = []
	for entry: WaveSpawnEntry in waves.wave_scripts[5].entries:
		ids.append(entry.monster_id)
	assert_int(ids.count(&"goblin_sapper")).is_equal(3)


func test_burrow_validation_rejects_bad_values() -> void:
	var res := _sapper()
	res.burrow_speed_multiplier = 0.5
	assert_array(res.validate()).is_not_empty()
	res.burrow_speed_multiplier = 1.5
	res.burrow_duration_seconds = -1.0
	assert_array(res.validate()).is_not_empty()


func test_instance_sinks_and_resurfaces() -> void:
	var m := _spawn(_sapper())
	var inst: MonsterInstance = m.monster_instance
	assert_object(inst).is_not_null()
	_mm._pass2c_archetype_behaviours(3.1)
	assert_bool(inst.is_burrowed()).is_true()
	await await_millis(int(MonsterInstance.BURROW_SINK_SECONDS * 1000.0) + 150)
	assert_float(inst.get_burrow_depth()).is_equal_approx(1.0, 0.01)
	_mm._pass2c_archetype_behaviours(2.1)
	assert_bool(inst.is_burrowed()).is_false()
	await await_millis(int(MonsterInstance.BURROW_EMERGE_SECONDS * 1000.0) + 150)
	assert_float(inst.get_burrow_depth()).is_equal_approx(0.0, 0.01)


func test_burrow_mound_radius_has_a_readable_floor_and_scales_up() -> void:
	# Small sprites still get a mound big enough to read at mission zoom.
	assert_float(MonsterInstance.burrow_mound_radius(4.0)) \
			.is_equal(MonsterInstance.BURROW_MOUND_MIN_RADIUS_PX)
	# Larger sprites scale past the floor.
	var big: float = 40.0
	assert_float(MonsterInstance.burrow_mound_radius(big)) \
			.is_equal_approx(big * MonsterInstance.BURROW_MOUND_WIDTH, 0.001)


func test_diving_and_surfacing_are_announced() -> void:
	var feats: Array[StringName] = []
	var hear: Callable = func(feat: StringName, _at: Vector2) -> void: feats.append(feat)
	GEventBus.monster_feat.connect(hear)
	_spawn(_sapper())
	_mm._pass2c_archetype_behaviours(3.05)
	_mm._pass2c_archetype_behaviours(2.05)
	GEventBus.monster_feat.disconnect(hear)
	assert_array(feats).is_equal([&"dive", &"surface"] as Array[StringName])

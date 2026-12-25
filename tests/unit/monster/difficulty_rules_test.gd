extends GdUnitTestSuite
## Hard and Nightmare rules (design/quick-specs/difficulty-rules-2026-12-26.md):
## which ones a map plays under and what they do to its monsters.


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
		return [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]


var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._resource_table = {}
	_mm.set_physics_process(false)


func after_test() -> void:
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm._pending_deaths.clear()
	remove_child(_mm)
	_mm.free()


func _launch(rules: Array[String]) -> void:
	_mm._on_mission_launched("the_gap", PackedStringArray(rules), 2)
	_mm._is_wave_active = true
	_mm._current_wave_index = 1


func _res(id: StringName, tier: int) -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = id
	res.display_name = String(id)
	res.tier = tier
	res.base_hp = 100.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	_mm._resource_table[id] = res
	return res


func _spawn(id: StringName, tier: int = 1) -> MonsterEntity:
	var e: MonsterEntity = _mm.spawn_monster(id, Vector2i(0, 0), 1, tier, 1.0, false)
	e.lifecycle_state = MonsterEntity.State.ACTIVE
	if e.current_path.is_empty():
		e.current_path = [Vector2i(1, 0), Vector2i(2, 0)] as Array[Vector2i]
	return e


func test_difficulty_rules_every_map_has_one_on_hard_and_two_on_nightmare() -> void:
	for entry: MissionEntry in GGameDataRegistry.get_all_mission_entries().values():
		assert_array(entry.difficulty_rules(1)).is_empty()
		assert_array(entry.difficulty_rules(2)).contains_exactly([entry.hard_rule])
		assert_array(entry.difficulty_rules(3)).contains_exactly([entry.hard_rule, entry.nightmare_rule])
		assert_array(entry.difficulty_rules(9)).contains_exactly([entry.hard_rule, entry.nightmare_rule])
		assert_array(entry.validate()).is_empty()


func test_difficulty_rules_entry_rejects_unknown_and_repeated_rules() -> void:
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry("the_gap").duplicate()
	entry.hard_rule = &"no_such_rule"
	assert_int(entry.validate().size()).is_equal(1)
	entry.hard_rule = entry.nightmare_rule
	assert_int(entry.validate().size()).is_equal(1)


func test_difficulty_rules_are_never_rolled_by_the_daily() -> void:
	var twists: RunTwists = RunTwists.load_default()
	var rng := RandomNumberGenerator.new()
	for i: int in 60:
		rng.seed = i
		for id: StringName in twists.roll(rng):
			assert_bool(twists.difficulty.has(id)).is_false()


func test_difficulty_rules_blood_rush_speeds_up_the_badly_hurt_but_not_bosses() -> void:
	_launch(["blood_rush"])
	_res(&"grunt", 0)
	_res(&"king", 2)
	var grunt: MonsterEntity = _spawn(&"grunt")
	var king: MonsterEntity = _spawn(&"king")
	var healthy: float = _mm._effective_speed(grunt)
	assert_float(grunt.scaled_hp).is_equal_approx(90.0, 0.01)
	grunt.current_hp = grunt.scaled_hp * 0.4
	assert_float(_mm._effective_speed(grunt)).is_equal_approx(healthy, 0.001)
	grunt.current_hp = grunt.scaled_hp * 0.39
	assert_float(_mm._effective_speed(grunt)).is_equal_approx(healthy * 1.5, 0.001)
	_mm._pass2c_archetype_behaviours(0.016)
	assert_bool(grunt.monster_instance.is_rushing()).is_true()
	var king_speed: float = _mm._effective_speed(king)
	king.current_hp = 1.0
	assert_float(_mm._effective_speed(king)).is_equal_approx(king_speed, 0.001)


func test_difficulty_rules_restless_dead_rise_once_at_half_health() -> void:
	# Arrange: every ordinary monster rises.
	_launch(["restless_dead"])
	_mm._rule_rise_chance = 1.0
	_res(&"grunt", 0)
	_res(&"elite", 1)
	var grunt: MonsterEntity = _spawn(&"grunt")
	# Act
	_mm._emit_death(grunt, &"tower")
	_mm._pass4_death_and_absorbed_flush()
	# Assert: the risen body has half the health and leaves no corpse of its own
	var risen: MonsterEntity = _mm.active_monsters.back()
	assert_str(String(risen.affix)).is_equal("risen")
	assert_float(risen.current_hp).is_equal_approx(grunt.scaled_hp * 0.5, 0.01)
	assert_int(_mm.get_corpse_count()).is_equal(0)
	_mm._emit_death(risen, &"tower")
	assert_int(_mm._pending_splits.size()).is_equal(0)
	_mm._emit_death(_spawn(&"elite"), &"tower")
	assert_int(_mm._pending_splits.size()).is_equal(0)


func test_difficulty_rules_restless_dead_stay_down_at_wave_end() -> void:
	_launch(["restless_dead"])
	_mm._rule_rise_chance = 1.0
	_res(&"grunt", 0)
	_mm._emit_death(_spawn(&"grunt"), &"wave_end")
	assert_int(_mm._pending_splits.size()).is_equal(0)


func test_difficulty_rules_rune_ward_swallows_one_hit_and_never_reforms() -> void:
	_launch(["rune_wards"])
	_mm._rule_ward_chance = 1.0
	_res(&"grunt", 0)
	_res(&"elite", 1)
	var grunt: MonsterEntity = _spawn(&"grunt")
	assert_int(grunt.ward_remaining).is_equal(1)
	assert_int(_spawn(&"elite").ward_remaining).is_equal(0)
	assert_int(_mm._apply_ward(grunt, 40)).is_equal(0)
	assert_int(_mm._apply_ward(grunt, 40)).is_equal(40)
	_mm._pass2c_archetype_behaviours(60.0)
	assert_int(grunt.ward_remaining).is_equal(0)


func test_difficulty_rules_blood_bond_heals_the_near_but_not_the_far_or_bosses() -> void:
	_launch(["blood_bond"])
	_res(&"grunt", 0)
	_res(&"king", 2)
	var dying: MonsterEntity = _spawn(&"grunt")
	var near: MonsterEntity = _spawn(&"grunt")
	var far: MonsterEntity = _spawn(&"grunt")
	var king: MonsterEntity = _spawn(&"king")
	far.global_position = dying.global_position + Vector2(640.0, 0.0)
	for e: MonsterEntity in [near, far, king]:
		e.current_hp = 10.0
	_mm._emit_death(dying, &"tower")
	assert_float(near.current_hp).is_equal_approx(10.0 + near.scaled_hp * 0.1, 0.01)
	assert_float(far.current_hp).is_equal(10.0)
	assert_float(king.current_hp).is_equal(10.0)


func test_difficulty_rules_end_with_the_next_mission() -> void:
	_launch(["blood_rush", "restless_dead", "rune_wards", "blood_bond"])
	_launch([])
	for value: float in [_mm._rule_rush, _mm._rule_rise_chance, _mm._rule_ward_chance, _mm._rule_bond_heal]:
		assert_float(value).is_equal(0.0)
	assert_float(_mm._twist_hp_mult).is_equal(1.0)

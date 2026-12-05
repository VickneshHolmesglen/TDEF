## Elite affixes (design/quick-specs/elite-affixes-2026-11-04.md): every ELITE
## spawn rolls one; STANDARD spawns roll with a wave-scaled chance.
extends GdUnitTestSuite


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
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)


func after_test() -> void:
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm._pending_deaths.clear()
	remove_child(_mm)
	_mm.free()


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


func _spawn(id: StringName, roll_affix: bool = true) -> MonsterEntity:
	return _mm.spawn_monster(id, Vector2i(0, 0), 1, 1, 1.0, roll_affix)


func test_elite_affix_only_elites_roll_and_splits_do_not() -> void:
	assert_str(String(_mm._roll_affix(_res(&"grunt", 0), false))).is_empty()
	assert_str(String(_mm._roll_affix(_res(&"king", 2), false))).is_empty()
	assert_str(String(_mm._roll_affix(_res(&"elite", 1), true))).is_empty()
	assert_bool(MonsterManager.ELITE_AFFIXES.has(_mm._roll_affix(_res(&"elite2", 1), false))).is_true()


func test_elite_affix_every_affix_is_reachable() -> void:
	_res(&"elite", 1)
	var seen: Dictionary = {}
	_mm.affix_rng.seed = 7
	for i: int in 80:
		seen[_mm._roll_affix(_mm._resource_table[&"elite"], false)] = true
	assert_int(seen.size()).is_equal(MonsterManager.ELITE_AFFIXES.size())


func test_elite_affix_swift_and_fortified_scale_spawn_stats() -> void:
	# Arrange: spawn elites until both stat affixes have appeared.
	_res(&"elite", 1)
	_res(&"grunt", 0)
	var base: MonsterEntity = _spawn(&"grunt")
	assert_str(String(_spawn(&"elite", false).affix)).is_empty()  # direct spawns never roll
	var checked: Dictionary = {}
	_mm.affix_rng.seed = 11
	for i: int in 40:
		var m: MonsterEntity = _spawn(&"elite")
		# Assert per affix
		match m.affix:
			&"swift":
				assert_float(m.scaled_speed).is_equal_approx(base.scaled_speed * MonsterManager.AFFIX_SWIFT_SPEED_MULT, 0.0001)
				checked[&"swift"] = true
			&"fortified":
				assert_float(m.scaled_hp).is_equal_approx(base.scaled_hp * MonsterManager.AFFIX_FORTIFIED_HP_MULT, 0.0001)
				assert_float(m.current_hp).is_equal_approx(m.scaled_hp, 0.0001)
				checked[&"fortified"] = true
			_:
				assert_float(m.scaled_hp).is_equal_approx(base.scaled_hp, 0.0001)
		assert_str(String(m.monster_instance.get_affix())).is_equal(String(m.affix))
		if checked.size() == 2:
			break
	assert_int(checked.size()).is_equal(2)


func test_elite_affix_regenerating_heals_over_time_capped_at_max() -> void:
	# Arrange
	_res(&"elite", 1)
	var m: MonsterEntity = _spawn(&"elite")
	m.affix = &"regenerating"
	m.lifecycle_state = MonsterEntity.State.ACTIVE
	m.current_hp = m.scaled_hp * 0.5
	# Act: 2 s at 1.5 %/s
	_mm._pass2c_archetype_behaviours(2.0)
	# Assert
	assert_float(m.current_hp).is_equal_approx(m.scaled_hp * 0.53, 0.001)
	_mm._pass2c_archetype_behaviours(1000.0)
	assert_float(m.current_hp).is_equal_approx(m.scaled_hp, 0.0001)


func test_elite_affix_vengeful_death_hastes_nearby_monsters_only() -> void:
	# Arrange
	_res(&"elite", 1)
	_res(&"grunt", 0)
	var elite: MonsterEntity = _spawn(&"elite")
	elite.affix = &"vengeful"
	var near: MonsterEntity = _spawn(&"grunt")
	var far: MonsterEntity = _spawn(&"grunt")
	for m: MonsterEntity in [elite, near, far]:
		m.lifecycle_state = MonsterEntity.State.ACTIVE
	elite.global_position = Vector2(100.0, 100.0)
	near.global_position = Vector2(160.0, 100.0)
	far.global_position = Vector2(900.0, 100.0)
	var near_base: float = _mm._effective_speed(near)
	# Act
	_mm._apply_status_damage(elite, 1.0e9, &"tower")
	# Assert
	assert_float(_mm._effective_speed(near)).is_equal_approx(near_base * MonsterManager.AFFIX_VENGEFUL_HASTE_MULT, 0.0001)
	assert_float(far.haste_remaining).is_equal(0.0)


func test_elite_affix_death_event_carries_affix_and_reward_multiplier() -> void:
	# Arrange
	_res(&"elite", 1)
	var elite: MonsterEntity = _spawn(&"elite")
	elite.affix = &"fortified"
	elite.lifecycle_state = MonsterEntity.State.ACTIVE
	# Act
	_mm._apply_status_damage(elite, 1.0e9, &"tower")
	# Assert
	var ev: MonsterDiedEvent = _mm._pending_deaths.back()
	assert_str(String(ev.affix)).is_equal("fortified")
	assert_float(MonsterManager.affix_reward_multiplier(ev.affix)).is_equal(MonsterManager.AFFIX_REWARD_MULT)
	assert_float(MonsterManager.affix_reward_multiplier(&"")).is_equal(1.0)


func _shielded_elite() -> MonsterEntity:
	_res(&"elite", 1)
	# No roll: a random Fortified roll would scale HP to 140.
	var elite: MonsterEntity = _spawn(&"elite", false)
	# Force the affix through the spawn path's own setup.
	elite.affix = &"shielded"
	elite.shield_hp = elite.scaled_hp * MonsterManager.AFFIX_SHIELD_FRACTION
	elite.monster_instance.set_affix(&"shielded")
	elite.monster_instance.set_shield_fraction(1.0)
	elite.lifecycle_state = MonsterEntity.State.ACTIVE
	return elite


func _hit(entity: MonsterEntity, amount: int) -> void:
	var dmg := MonsterDamageTaken.new()
	dmg.entity_id = entity.entity_id
	dmg.amount = amount
	dmg.source_type = 0
	_mm._pending_damage.append(dmg)
	_mm._pass1_damage()
	_mm._pending_damage.clear()


func test_elite_affix_shielded_spawn_gets_ward_of_max_hp_share() -> void:
	# Arrange
	_res(&"elite", 1)
	_mm.affix_rng.seed = 3
	# Act: roll until a shielded elite spawns.
	var found: MonsterEntity = null
	for i: int in 60:
		var m: MonsterEntity = _spawn(&"elite")
		if m.affix == &"shielded":
			found = m
			break
	# Assert
	assert_object(found).is_not_null()
	assert_float(found.shield_hp).is_equal_approx(found.scaled_hp * MonsterManager.AFFIX_SHIELD_FRACTION, 0.0001)
	assert_float(found.current_hp).is_equal_approx(found.scaled_hp, 0.0001)
	assert_float(found.monster_instance.get_shield_fraction()).is_equal(1.0)


func test_elite_affix_shielded_direct_hits_drain_ward_before_hp() -> void:
	# Arrange: 100 HP elite, 35 ward.
	var elite: MonsterEntity = _shielded_elite()
	# Act: 20 is fully soaked.
	_hit(elite, 20)
	# Assert
	assert_float(elite.current_hp).is_equal_approx(100.0, 0.0001)
	assert_float(elite.shield_hp).is_equal_approx(15.0, 0.0001)
	assert_float(elite.monster_instance.get_shield_fraction()).is_equal_approx(15.0 / 35.0, 0.0001)
	# Act: 25 breaks the last 15, 10 carries through to HP.
	_hit(elite, 25)
	# Assert
	assert_float(elite.shield_hp).is_equal(0.0)
	assert_float(elite.current_hp).is_equal_approx(90.0, 0.0001)
	assert_float(elite.monster_instance.get_shield_fraction()).is_equal(0.0)


func test_elite_affix_shielded_dot_ticks_bypass_the_ward() -> void:
	# Arrange
	var elite: MonsterEntity = _shielded_elite()
	# Act
	_mm._apply_status_damage(elite, 12.0, &"tower")
	# Assert
	assert_float(elite.shield_hp).is_equal_approx(35.0, 0.0001)
	assert_float(elite.current_hp).is_equal_approx(88.0, 0.0001)


func test_elite_affix_name_tag_shows_for_affixed_elites_and_standards_not_bosses() -> void:
	# Arrange
	_res(&"elite", 1)
	_res(&"grunt", 0)
	_res(&"king", 2)
	var elite: MonsterEntity = _spawn(&"elite", false)
	var grunt: MonsterEntity = _spawn(&"grunt", false)
	var king: MonsterEntity = _spawn(&"king", false)
	var plate: Label = elite.monster_instance.get_node(^"Nameplate") as Label
	var grunt_plate: Label = grunt.monster_instance.get_node(^"Nameplate") as Label
	# Assert: no affix, no tag on a standard.
	assert_bool(grunt_plate.visible).is_false()
	# Act
	elite.monster_instance.set_affix(&"shielded")
	grunt.monster_instance.set_affix(&"swift")
	king.monster_instance.set_affix(&"shielded")
	# Assert
	assert_str(MonsterInstance.affix_tag_text(&"shielded", "Goblin Brute")).is_equal("Shielded Goblin Brute")
	assert_str(MonsterInstance.affix_tag_text(&"", "Goblin Brute")).is_empty()
	assert_bool(plate.visible).is_true()
	assert_str(plate.text).is_equal("Shielded elite")
	assert_bool(grunt_plate.visible).is_true()
	assert_str(grunt_plate.text).is_equal("Swift grunt")
	assert_str((king.monster_instance.get_node(^"Nameplate") as Label).text).is_equal("king")
	# Act: clearing the affix hides the tag.
	elite.monster_instance.set_affix(&"")
	assert_bool(plate.visible).is_false()


func test_standard_affix_chance_starts_at_wave_three_and_caps() -> void:
	assert_float(MonsterManager.standard_affix_chance(1)).is_equal(0.0)
	assert_float(MonsterManager.standard_affix_chance(2)).is_equal(0.0)
	assert_float(MonsterManager.standard_affix_chance(3)).is_equal_approx(0.04, 0.0001)
	assert_float(MonsterManager.standard_affix_chance(5)).is_equal_approx(0.12, 0.0001)
	assert_float(MonsterManager.standard_affix_chance(8)).is_equal_approx(0.24, 0.0001)
	assert_float(MonsterManager.standard_affix_chance(9)).is_equal_approx(0.25, 0.0001)
	assert_float(MonsterManager.standard_affix_chance(30)).is_equal_approx(0.25, 0.0001)


func test_standard_affix_rolls_at_capped_rate_late_and_never_vampiric() -> void:
	# Arrange
	var grunt: MonsterResource = _res(&"grunt", 0)
	_mm.affix_rng.seed = 11
	var affixed: int = 0
	var seen: Dictionary = {}
	# Act
	for i: int in 1000:
		var affix: StringName = _mm._roll_affix(grunt, false, 12)
		if affix != &"":
			affixed += 1
			seen[affix] = true
	# Assert: about 25%, every pool affix but Vampiric.
	assert_int(affixed).is_between(200, 300)
	assert_bool(seen.has(&"vampiric")).is_false()
	assert_int(seen.size()).is_equal(MonsterManager.ELITE_AFFIXES.size() - 1)


func test_standard_affix_never_rolls_in_the_first_two_waves() -> void:
	var grunt: MonsterResource = _res(&"grunt", 0)
	for i: int in 200:
		assert_str(String(_mm._roll_affix(grunt, false, 2))).is_empty()


func test_affix_natural_splitter_never_rolls_splitting() -> void:
	# Arrange
	var elite: MonsterResource = _res(&"slime", 1)
	elite.split_into_monster_id = &"slimelet"
	elite.split_count = 2
	_mm.affix_rng.seed = 3
	# Act / Assert
	for i: int in 200:
		var affix: StringName = _mm._roll_affix(elite, false, 5)
		assert_bool(affix != &"" and affix != &"splitting").is_true()


func test_standard_affix_wave_spawn_rolls_from_the_payload_wave() -> void:
	# Arrange: a late-wave spawn with a rolled affix carries it on the entity.
	_res(&"grunt", 0)
	_mm.affix_rng.seed = 5
	var affixed: int = 0
	# Act
	for i: int in 40:
		var e: MonsterEntity = _mm.spawn_monster(&"grunt", Vector2i(0, 0), 12, 1, 1.0, true)
		if e.affix != &"":
			affixed += 1
	# Assert
	assert_int(affixed).is_greater(0)
	assert_int(affixed).is_less(40)


func _splitting_elite() -> MonsterEntity:
	_res(&"elite", 1)
	var elite: MonsterEntity = _spawn(&"elite", false)
	elite.affix = &"splitting"
	elite.lifecycle_state = MonsterEntity.State.ACTIVE
	return elite


func _brood_of(parent: MonsterEntity) -> Array[MonsterEntity]:
	var brood: Array[MonsterEntity] = []
	for m: MonsterEntity in _mm.active_monsters:
		if m != parent and is_instance_valid(m) and m.affix == MonsterManager.AFFIX_SPLITLING:
			brood.append(m)
	return brood


func test_elite_affix_splitting_death_releases_two_smaller_copies() -> void:
	# Arrange: 100 HP elite.
	var elite: MonsterEntity = _splitting_elite()
	var step: int = elite.path_step_index
	# Act
	_mm._apply_status_damage(elite, 1.0e9, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	var brood: Array[MonsterEntity] = _brood_of(elite)
	assert_int(brood.size()).is_equal(MonsterManager.AFFIX_SPLIT_COUNT)
	for child: MonsterEntity in brood:
		assert_str(String(child.resource.monster_id)).is_equal("elite")
		assert_float(child.scaled_hp).is_equal_approx(100.0 * MonsterManager.AFFIX_SPLIT_HP_FRACTION, 0.0001)
		assert_float(child.current_hp).is_equal_approx(child.scaled_hp, 0.0001)
		assert_int(child.path_step_index).is_equal(step)
		assert_float(child.monster_instance.get_body_scale()).is_equal(MonsterManager.AFFIX_SPLIT_BODY_SCALE)
		# No ring and no name tag on the brood.
		assert_bool(MonsterInstance.AFFIX_COLORS.has(child.monster_instance.get_affix())).is_false()
		assert_bool((child.monster_instance.get_node(^"Nameplate") as Label).visible).is_false()


func test_elite_affix_splitting_brood_never_splits_again_and_pays_a_quarter() -> void:
	# Arrange
	var elite: MonsterEntity = _splitting_elite()
	_mm._apply_status_damage(elite, 1.0e9, &"tower")
	_mm._spawn_pending_splits()
	var child: MonsterEntity = _brood_of(elite)[0]
	var before: int = _mm.active_monsters.size()
	# Act
	_mm._apply_status_damage(child, 1.0e9, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(_mm._pending_splits.size()).is_equal(0)
	assert_int(_mm.active_monsters.size()).is_less_equal(before)
	var ev: MonsterDiedEvent = _mm._pending_deaths.back()
	assert_float(MonsterManager.affix_reward_multiplier(ev.affix)).is_equal(MonsterManager.SPLITLING_REWARD_MULT)
	assert_float(MonsterManager.affix_reward_multiplier(&"splitting")).is_equal(MonsterManager.AFFIX_REWARD_MULT)


func test_elite_affix_splitting_ring_and_tag() -> void:
	# Arrange
	var elite: MonsterEntity = _splitting_elite()
	# Act
	elite.monster_instance.set_affix(&"splitting")
	# Assert
	assert_str(MonsterInstance.affix_tag_text(&"splitting", "Forest Troll")).is_equal("Splitting Forest Troll")
	assert_bool(MonsterInstance.AFFIX_COLORS.has(&"splitting")).is_true()

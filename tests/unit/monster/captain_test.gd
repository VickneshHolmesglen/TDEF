## Captains (Queue "Mini-bosses in mid-campaign waves", 2026-12-23): a named
## elite that is tougher, always carries an affix, gains a second one at half
## health and pays CAPTAIN_REWARD_MULT with a full drop.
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


const NAME_KEY: StringName = &"CAPTAIN_THE_GAP"

var _mm: MonsterManager
var _spy: EventBusSpy


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_spy = EventBusSpy.new()
	for sig: Signal in [GEventBus.captain_spawned, GEventBus.captain_second_wind,
			GEventBus.captain_slain, GEventBus.boss_hp_changed]:
		_spy.watch(sig)


func after_test() -> void:
	_spy.disconnect_all()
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


func _captain(tier: int = 1) -> MonsterEntity:
	_res(&"brute", tier)
	return _mm.spawn_monster(&"brute", Vector2i.ZERO, 5, 1, 1.0, true, false, NAME_KEY)


func test_captain_spawn_is_tough_slow_named_and_announced() -> void:
	# Arrange
	_res(&"brute", 1)
	var plain: MonsterEntity = _mm.spawn_monster(&"brute", Vector2i.ZERO, 5, 1)
	# Act
	var captain: MonsterEntity = _captain()
	# Assert
	var swift: float = MonsterManager.AFFIX_SWIFT_SPEED_MULT if captain.affix == &"swift" else 1.0
	assert_bool(captain.is_captain()).is_true()
	assert_float(captain.scaled_hp).is_equal_approx(plain.scaled_hp * MonsterManager.CAPTAIN_HP_MULT, 0.001)
	assert_float(captain.scaled_speed).is_equal_approx(plain.scaled_speed * MonsterManager.CAPTAIN_SPEED_MULT * swift, 0.001)
	assert_array(MonsterManager.CAPTAIN_AFFIXES).contains([captain.affix])
	assert_float(captain.monster_instance.get_body_scale()).is_equal(MonsterManager.CAPTAIN_BODY_SCALE)
	assert_int(_spy.count("captain_spawned")).is_equal(1)


func test_captain_name_on_a_non_elite_is_ignored() -> void:
	assert_bool(_captain(0).is_captain()).is_false()
	assert_bool(_captain(2).is_captain()).is_false()
	assert_int(_spy.count("captain_spawned")).is_equal(0)


func test_captain_gains_one_different_affix_at_half_health() -> void:
	for roll: int in 20:
		# Arrange
		_mm.affix_rng.seed = roll
		var captain: MonsterEntity = _captain()
		# Act and assert: above half nothing, at half one new affix, then no more.
		_mm._apply_status_damage(captain, captain.scaled_hp * 0.4, &"tower")
		assert_str(String(captain.second_affix)).is_empty()
		_mm._apply_status_damage(captain, captain.scaled_hp * 0.2, &"tower")
		var second: StringName = captain.second_affix
		assert_array(MonsterManager.CAPTAIN_AFFIXES).contains([second])
		assert_bool(second != captain.affix).is_true()
		assert_bool(captain.has_affix(second) and captain.has_affix(captain.affix)).is_true()
		_mm._apply_status_damage(captain, captain.scaled_hp * 0.1, &"tower")
		assert_str(String(captain.second_affix)).is_equal(String(second))
	assert_int(_spy.count("captain_second_wind")).is_equal(20)
	assert_int(_spy.count("boss_hp_changed")).is_equal(60)


func test_second_wind_power_works_at_once() -> void:
	var seen: Dictionary[StringName, bool] = {}
	for roll: int in 60:
		# Arrange
		_mm.affix_rng.seed = roll
		var captain: MonsterEntity = _captain()
		captain.shield_hp = 0.0
		var speed: float = captain.scaled_speed
		# Act
		_mm._apply_status_damage(captain, captain.scaled_hp * 0.6, &"tower")
		# Assert
		seen[captain.second_affix] = true
		if captain.second_affix == &"swift":
			assert_float(captain.scaled_speed).is_equal_approx(speed * MonsterManager.AFFIX_SWIFT_SPEED_MULT, 0.001)
		elif captain.second_affix == &"shielded":
			assert_float(captain.shield_hp).is_equal_approx(captain.scaled_hp * MonsterManager.AFFIX_SHIELD_FRACTION, 0.001)
		elif captain.second_affix == &"regenerating":
			var hp: float = captain.current_hp
			_mm._pass2c_archetype_behaviours(1.0)
			assert_float(captain.current_hp).is_greater(hp)
	assert_int(seen.size()).is_equal(MonsterManager.CAPTAIN_AFFIXES.size())


func test_captain_kill_is_tagged_announced_and_leaves_no_corpse() -> void:
	# Arrange
	var captain: MonsterEntity = _captain()
	# Act
	_mm._apply_status_damage(captain, captain.scaled_hp * 2.0, &"tower")
	# Assert
	assert_str(String(_mm._pending_deaths[0].affix)).is_equal("captain")
	assert_float(MonsterManager.affix_reward_multiplier(&"captain")).is_equal(MonsterManager.CAPTAIN_REWARD_MULT)
	assert_int(_spy.count("captain_slain")).is_equal(1)
	assert_int(_mm._corpses.size()).is_equal(0)


func test_captain_swept_at_wave_end_is_not_slain() -> void:
	_mm._emit_death(_captain(), &"wave_end")
	assert_int(_spy.count("captain_slain")).is_equal(0)


func test_every_map_has_one_captain_in_a_mid_wave_without_a_boss() -> void:
	for file: String in DirAccess.get_files_at("res://assets/data/waves"):
		if not file.ends_with(".tres"):
			continue
		var config: WaveConfig = load("res://assets/data/waves/" + file) as WaveConfig
		var captains: int = 0
		for w: int in config.wave_scripts.size():
			var wave: WaveScript = config.wave_scripts[w]
			for entry: WaveSpawnEntry in wave.entries:
				if entry.captain_name_key == &"":
					continue
				captains += 1
				assert_int(w + 1).is_between(4, config.wave_scripts.size() - 1)
				assert_int(GGameDataRegistry.get_monster_resource(entry.monster_id).tier).is_equal(1)
				assert_str(tr(entry.captain_name_key)).is_not_equal(String(entry.captain_name_key))
				for other: WaveSpawnEntry in wave.entries:
					assert_int(GGameDataRegistry.get_monster_resource(other.monster_id).tier).is_less(2)
		assert_int(captains).override_failure_message(file).is_equal(1)


func test_captain_name_stays_below_the_boss_bar_at_the_top_of_the_screen() -> void:
	var body: MonsterInstance = _captain().monster_instance
	body.global_position = Vector2(300.0, 400.0)
	body.advance_animation(0.0)
	var usual: float = body._nameplate.position.y
	body.global_position = Vector2(300.0, 20.0)
	body.advance_animation(0.0)
	assert_float((body.get_global_transform_with_canvas() * body._nameplate.position).y) \
			.is_equal_approx(MonsterInstance.TAG_SCREEN_TOP, 0.1)
	body.global_position = Vector2(300.0, 400.0)
	body.advance_animation(0.0)
	assert_float(body._nameplate.position.y).is_equal_approx(usual, 0.01)


func test_overlapping_name_tags_leave_the_captain_and_come_back_with_room() -> void:
	_res(&"grunt", 0)
	var first: MonsterEntity = _mm.spawn_monster(&"grunt", Vector2i.ZERO, 5, 1)
	var second: MonsterEntity = _mm.spawn_monster(&"grunt", Vector2i.ZERO, 5, 1)
	var captain: MonsterEntity = _captain()
	for grunt: MonsterEntity in [first, second]:
		grunt.monster_instance.set_affix(&"swift")
		grunt.monster_instance.global_position = Vector2(300.0, 300.0)
	# The captain's tag floats higher: bring it level with theirs.
	captain.monster_instance.global_position = Vector2(300.0, 300.0)
	captain.monster_instance.global_position.y += first.monster_instance.tag_rect().position.y \
			- captain.monster_instance.tag_rect().position.y
	_mm._declutter_tags()
	assert_bool(captain.monster_instance.is_tag_covered()).is_false()
	assert_bool(first.monster_instance.is_tag_covered()).is_true()
	assert_bool(second.monster_instance.is_tag_covered()).is_true()

	first.monster_instance.global_position.x += 400.0
	second.monster_instance.global_position.x += 400.0
	_mm._declutter_tags()
	assert_bool(first.monster_instance.is_tag_covered()).is_false()
	assert_bool(second.monster_instance.is_tag_covered()).is_true()

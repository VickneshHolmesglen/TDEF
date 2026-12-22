## Golden monster (Queue "Rare golden monster", 2026-12-20): a rare STANDARD
## wave spawn turns golden: faster, frailer, pays GOLDEN_REWARD_MULT and
## always drops loot.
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
var _golden_ids: Array[int] = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_golden_ids = []
	GEventBus.golden_monster_spawned.connect(_on_golden)


func after_test() -> void:
	GEventBus.golden_monster_spawned.disconnect(_on_golden)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm._pending_deaths.clear()
	remove_child(_mm)
	_mm.free()


func _on_golden(entity_id: int, _monster_id: StringName, _pos: Vector2) -> void:
	_golden_ids.append(entity_id)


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


func test_golden_roll_only_standard_spawns_from_wave_two() -> void:
	# Arrange
	var grunt: MonsterResource = _res(&"grunt", 0)
	var elite: MonsterResource = _res(&"elite", 1)
	var boss: MonsterResource = _res(&"boss", 2)
	_mm.golden_rng.seed = 1
	# Act / Assert: wave 1, elites and bosses never turn golden.
	for i: int in 300:
		assert_bool(_mm._roll_golden(grunt, 1)).is_false()
		assert_bool(_mm._roll_golden(elite, 2 + i)).is_false()
		assert_bool(_mm._roll_golden(boss, 2 + i)).is_false()


func test_golden_roll_rate_is_about_two_percent_and_once_per_wave() -> void:
	# Arrange
	var grunt: MonsterResource = _res(&"grunt", 0)
	_mm.golden_rng.seed = 42
	var golden: int = 0
	# Act: one roll per wave over 3000 waves.
	for wave: int in range(2, 3002):
		if _mm._roll_golden(grunt, wave):
			golden += 1
			# Assert: the same wave never rolls a second one.
			for k: int in 50:
				assert_bool(_mm._roll_golden(grunt, wave)).is_false()
	# Assert: 2% of 3000 = 60 (sd ~7.7).
	assert_int(golden).is_between(35, 85)


func test_golden_spawn_is_fast_frail_tagged_and_announced() -> void:
	# Arrange
	_res(&"grunt", 0)
	var plain: MonsterEntity = _mm.spawn_monster(&"grunt", Vector2i(0, 0), 5, 1, 1.0, false)
	_mm.golden_rng.seed = 3
	var found: MonsterEntity = null
	# Act: one rolled spawn per wave until one turns golden.
	for wave: int in range(5, 2005):
		_mm._golden_wave = 0  # same-wave stats as the plain spawn
		var e: MonsterEntity = _mm.spawn_monster(&"grunt", Vector2i(0, 0), 5, 1, 1.0, true)
		if e.affix == MonsterManager.AFFIX_GOLDEN:
			found = e
			break
		_mm.active_monsters.erase(e)
		e.free()
	# Assert
	assert_object(found).is_not_null()
	assert_float(found.scaled_speed).is_equal_approx(plain.scaled_speed * MonsterManager.GOLDEN_SPEED_MULT, 0.0001)
	assert_float(found.scaled_hp).is_equal_approx(plain.scaled_hp * MonsterManager.GOLDEN_HP_MULT, 0.0001)
	assert_float(found.current_hp).is_equal_approx(found.scaled_hp, 0.0001)
	assert_str(String(found.monster_instance.get_affix())).is_equal("golden")
	assert_array(_golden_ids).contains([found.entity_id])


func test_golden_kill_pays_the_golden_reward_multiplier() -> void:
	assert_float(MonsterManager.affix_reward_multiplier(MonsterManager.AFFIX_GOLDEN)).is_equal(MonsterManager.GOLDEN_REWARD_MULT)
	assert_float(MonsterManager.GOLDEN_REWARD_MULT).is_greater(MonsterManager.AFFIX_REWARD_MULT)


func test_golden_kill_always_drops_every_entry() -> void:
	# Arrange: a table that never drops on its own.
	var re := ResourceEconomy.new()
	add_child(re)
	var table := DropTableResource.new()
	table.drop_table_id = &"_golden_test_drops"
	table.base_drop_rate = 0.0
	table.guaranteed_min_quantity = 1
	var entry := DropEntry.new()
	entry.material_id = &"goblin_hide"
	entry.base_quantity = 1
	table.entries = [entry]
	GGameDataRegistry._drop_tables[table.drop_table_id] = table
	var spy := EventBusSpy.new()
	spy.watch(GEventBus.materials_earned)
	var payload := MonsterDiedEvent.new()
	payload.entity_id = 1
	payload.monster_id = &"goblin_runner"
	payload.tier = 0
	payload.drop_table_id = table.drop_table_id
	payload.kill_source = "tower"
	payload.wave_reward_scalar = 1.0
	# Act: a plain kill, then a golden one.
	GEventBus.monster_died.emit(payload)
	var plain_drops: int = spy.count("materials_earned")
	payload.affix = MonsterManager.AFFIX_GOLDEN
	GEventBus.monster_died.emit(payload)
	var golden_drops: int = spy.count("materials_earned") - plain_drops
	payload.affix = MonsterManager.AFFIX_CAPTAIN  # captains share the full drop
	GEventBus.monster_died.emit(payload)
	var captain_drops: int = spy.count("materials_earned") - plain_drops - golden_drops
	# Cleanup
	spy.disconnect_all()
	GGameDataRegistry._drop_tables.erase(table.drop_table_id)
	remove_child(re)
	re.free()
	# Assert
	assert_int(plain_drops).is_equal(0)
	assert_int(golden_drops).is_equal(1)
	assert_int(captain_drops).is_equal(1)

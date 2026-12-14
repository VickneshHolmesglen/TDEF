## Swarm waves (2026-12-15): a WaveSpawnEntry with swarm_count > 0 releases
## that many tiny swarmlings (less HP, smaller body, reduced reward, no affix).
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
	res.menagerie_attraction_drop_chance = 0.05
	_mm._resource_table[id] = res
	return res


func test_swarm_wave_swarmling_is_small_weak_and_never_rolls_an_affix() -> void:
	# Arrange: an ELITE always rolls an affix when roll_affix is true.
	_res(&"bug", 1)

	# Act
	var normal: MonsterEntity = _mm.spawn_monster(&"bug", Vector2i(0, 0), 1, 1, 1.0, false)
	var tiny: MonsterEntity = _mm.spawn_monster(&"bug", Vector2i(0, 0), 1, 1, 1.0, true, true)

	# Assert
	assert_float(tiny.scaled_hp).is_equal_approx(normal.scaled_hp * MonsterManager.SWARMLING_HP_FRACTION, 0.001)
	assert_float(tiny.current_hp).is_equal_approx(tiny.scaled_hp, 0.001)
	assert_str(String(tiny.affix)).is_equal(String(MonsterManager.AFFIX_SWARMLING))
	assert_float(tiny.monster_instance.get_body_scale()).is_equal_approx(MonsterManager.SWARMLING_BODY_SCALE, 0.001)
	assert_str(MonsterInstance.affix_tag_text(tiny.affix, "bug")).is_empty()


func test_swarm_wave_swarmling_pays_a_fraction_of_a_kill_and_lure() -> void:
	# Arrange
	_res(&"bug", 0)
	var tiny: MonsterEntity = _mm.spawn_monster(&"bug", Vector2i(0, 0), 1, 1, 1.0, true, true)
	var normal: MonsterEntity = _mm.spawn_monster(&"bug", Vector2i(0, 0), 1, 1, 1.0, false)

	# Act / Assert
	assert_float(MonsterManager.affix_reward_multiplier(MonsterManager.AFFIX_SWARMLING)).is_equal_approx(
			MonsterManager.SWARMLING_REWARD_MULT, 0.0001)
	assert_float(MonsterManager.lure_chance_for(tiny)).is_equal_approx(0.05 * MonsterManager.SWARMLING_REWARD_MULT, 0.0001)
	assert_float(MonsterManager.lure_chance_for(normal)).is_equal_approx(0.05, 0.0001)


func test_swarm_wave_spawn_request_routes_swarmling_flag() -> void:
	# Arrange
	_res(&"bug", 0)
	var entry := WaveSpawnEntry.new(&"bug")
	entry.swarm_count = 30
	var payload: MonsterSpawnRequest = entry.to_payload(1, 1.0, Vector2i(0, 0), false)

	# Act
	_mm._on_monster_spawn_requested(payload)

	# Assert
	assert_bool(payload.swarmling).is_true()
	assert_int(entry.spawn_count()).is_equal(30)
	assert_int(WaveSpawnEntry.new(&"bug").spawn_count()).is_equal(1)
	assert_bool(WaveSpawnEntry.new(&"bug").to_payload(1, 1.0, Vector2i(0, 0), false).swarmling).is_false()
	assert_int(_mm.active_monsters.size()).is_equal(1)
	assert_str(String(_mm.active_monsters[0].affix)).is_equal(String(MonsterManager.AFFIX_SWARMLING))


func test_swarm_wave_preview_lists_the_swarm_as_its_own_row() -> void:
	# Arrange
	var wm := WaveManager.new()
	var swarm := WaveSpawnEntry.new(&"bug", 2.5)
	swarm.swarm_count = 30
	wm._wave_composition_by_number[5] = [WaveSpawnEntry.new(&"bug"), WaveSpawnEntry.new(&"bug", 1.2), swarm]

	# Act
	var composition: Array[Dictionary] = wm._build_composition_preview(5)

	# Assert
	assert_int(composition.size()).is_equal(2)
	assert_int(composition[0]["count"] as int).is_equal(2)
	assert_bool(composition[0].get("swarm", false)).is_false()
	assert_int(composition[1]["count"] as int).is_equal(30)
	assert_bool(composition[1]["swarm"] as bool).is_true()
	wm.free()


func test_swarm_wave_release_emits_every_member_and_announces_once() -> void:
	# Arrange
	var wm := WaveManager.new()
	add_child(wm)
	wm._phase = WaveManager.Phase.WAVE_ACTIVE
	wm._spawn_active = true
	wm._wave_index = 5
	var requests: Array[MonsterSpawnRequest] = []
	var announced: Array[int] = []
	var on_request := func(p: MonsterSpawnRequest) -> void: requests.append(p)
	var on_swarm := func(_w: int, _id: StringName, count: int) -> void: announced.append(count)
	GEventBus.monster_spawn_requested.connect(on_request)
	GEventBus.swarm_released.connect(on_swarm)
	var entry := WaveSpawnEntry.new(&"bug")
	entry.swarm_count = 6

	# Act
	await wm._release_swarm(entry, Vector2i(0, 0))

	# Assert
	GEventBus.monster_spawn_requested.disconnect(on_request)
	GEventBus.swarm_released.disconnect(on_swarm)
	assert_array(announced).is_equal([6])
	assert_int(requests.size()).is_equal(6)
	for p: MonsterSpawnRequest in requests:
		assert_bool(p.swarmling).is_true()
		assert_int(p.wave_index).is_equal(5)
	remove_child(wm)
	wm.free()


func test_swarm_wave_broodwarrens_wave_five_ships_a_swarm_of_thirty() -> void:
	# Arrange / Act
	var config: WaveConfig = load("res://assets/data/waves/the_broodwarrens_waves.tres") as WaveConfig
	var wave: WaveScript = config.wave_scripts[4]
	var swarms: Array[WaveSpawnEntry] = []
	for entry: WaveSpawnEntry in wave.entries:
		if entry.swarm_count > 0:
			swarms.append(entry)

	# Assert
	assert_int(swarms.size()).is_equal(1)
	assert_int(swarms[0].swarm_count).is_equal(30)
	assert_str(String(swarms[0].monster_id)).is_equal("spore_skitterling")
	assert_array(config.validate()).is_empty()

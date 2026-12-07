## Boss phases (auto-improve backlog "Boss phases", 2026-12-07): a BOSS with a
## phase2_hp_fraction enters phase 2 once when its HP first drops to that share:
## it summons adds, enrages (faster, shorter attack interval) and announces it.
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
var _phase_events: Array[Dictionary] = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_phase_events.clear()
	GEventBus.boss_phase_changed.connect(_on_phase)


func after_test() -> void:
	GEventBus.boss_phase_changed.disconnect(_on_phase)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm._pending_deaths.clear()
	remove_child(_mm)
	_mm.free()


func _on_phase(entity_id: int, monster_id: StringName, phase: int, _pos: Vector2) -> void:
	_phase_events.append({"id": entity_id, "monster": monster_id, "phase": phase})


func _boss(fraction: float = 0.5) -> MonsterEntity:
	var add := MonsterResource.new()
	add.monster_id = &"add"
	add.display_name = "Add"
	add.base_hp = 50.0
	_mm._resource_table[&"add"] = add
	var res := MonsterResource.new()
	res.monster_id = &"king"
	res.display_name = "King"
	res.tier = 2
	res.base_hp = 1000.0
	res.base_speed = 1.0
	res.base_attack_interval = 3.0
	res.phase2_hp_fraction = fraction
	res.phase2_summon_id = &"add"
	res.phase2_summon_count = 4
	res.phase2_speed_mult = 1.3
	res.phase2_attack_interval_mult = 0.6
	_mm._resource_table[&"king"] = res
	var boss: MonsterEntity = _mm.spawn_monster(&"king", Vector2i(0, 0), 1, 1, 1.0, false)
	boss.lifecycle_state = MonsterEntity.State.ACTIVE
	return boss


func _hit(entity: MonsterEntity, amount: int) -> void:
	var dmg := MonsterDamageTaken.new()
	dmg.entity_id = entity.entity_id
	dmg.amount = amount
	dmg.source_type = 0
	_mm._pending_damage.append(dmg)
	_mm._pass1_damage()
	_mm._pending_damage.clear()


func _adds() -> Array[MonsterEntity]:
	var adds: Array[MonsterEntity] = []
	for m: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(m) and m.resource.monster_id == &"add":
			adds.append(m)
	return adds


func test_boss_phases_above_threshold_stays_phase_one() -> void:
	# Arrange
	var boss: MonsterEntity = _boss()
	# Act: down to 51 %
	_hit(boss, 490)
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(1)
	assert_int(_adds().size()).is_equal(0)
	assert_int(_phase_events.size()).is_equal(0)


func test_boss_phases_crossing_half_hp_enters_phase_two_and_summons() -> void:
	# Arrange
	var boss: MonsterEntity = _boss()
	var speed_before: float = _mm._effective_speed(boss)
	# Act: down to 40 %
	_hit(boss, 600)
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_adds().size()).is_equal(4)
	for add: MonsterEntity in _adds():
		assert_float(add.spawn_wave_reward_scalar).is_equal_approx(MonsterManager.PHASE_SUMMON_REWARD_MULT, 0.0001)
	assert_float(_mm._effective_speed(boss)).is_equal_approx(speed_before * 1.3, 0.0001)
	assert_float(_mm._attack_interval(boss)).is_equal_approx(1.8, 0.0001)
	assert_bool(boss.monster_instance.is_enraged()).is_true()
	assert_int(_phase_events.size()).is_equal(1)
	assert_int(_phase_events[0]["id"] as int).is_equal(boss.entity_id)
	assert_str(String(_phase_events[0]["monster"])).is_equal("king")
	assert_int(_phase_events[0]["phase"] as int).is_equal(2)


func test_boss_phases_triggers_only_once() -> void:
	# Arrange
	var boss: MonsterEntity = _boss()
	_hit(boss, 600)
	_mm._spawn_pending_splits()
	# Act: two more hits below the threshold, one via a DoT tick path
	_hit(boss, 100)
	_mm._apply_status_damage(boss, 50.0, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(_adds().size()).is_equal(4)
	assert_int(_phase_events.size()).is_equal(1)


func test_boss_phases_status_damage_can_trigger_the_phase() -> void:
	# Arrange
	var boss: MonsterEntity = _boss()
	# Act
	_mm._apply_status_damage(boss, 700.0, &"tower")
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_phase_events.size()).is_equal(1)


func test_boss_phases_killing_blow_skips_the_phase() -> void:
	# Arrange
	var boss: MonsterEntity = _boss()
	# Act: one hit from full to dead
	_hit(boss, 5000)
	_mm._spawn_pending_splits()
	# Assert
	assert_int(_phase_events.size()).is_equal(0)
	assert_int(_adds().size()).is_equal(0)


func test_boss_phases_zero_fraction_means_no_phase() -> void:
	# Arrange
	var boss: MonsterEntity = _boss(0.0)
	# Act
	_hit(boss, 900)
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(1)
	assert_float(_mm._attack_interval(boss)).is_equal(3.0)
	assert_int(_phase_events.size()).is_equal(0)


func test_boss_phases_shipped_bosses_have_a_second_phase() -> void:
	for id: String in ["goblin_warlord_boss", "rift_sentinel_boss"]:
		var res: MonsterResource = load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
		assert_float(res.phase2_hp_fraction).is_equal(0.5)
		assert_int(res.phase2_summon_count).is_greater(0)
		assert_bool(FileAccess.file_exists("res://assets/data/monsters/%s.tres" % res.phase2_summon_id)).is_true()
		assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)

extends GdUnitTestSuite

## Taunt (GDD hero.md Rule 26e): who is caught, where walkers stop, how attacks
## are re-aimed, the claws and the cooldown.

const CELL: float = 64.0
const HERO_AT: Vector2 = Vector2(3.0 * CELL, CELL)  # beside the lane at cell 3


class _StubGrid extends RefCounted:
	var towers: Array[int] = []

	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * CELL

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i((pos / CELL).round())

	func get_towers_in_range(_cell: Vector2i, _radius: int) -> Array[int]:
		return towers

	func get_tower_center(_id: int) -> Vector2:
		return Vector2(3.0 * CELL, -CELL * 0.5)


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		var path: Array[Vector2i] = []
		for x: int in range(0, 10):
			path.append(Vector2i(x, 0))
		return path


var _mm: MonsterManager
var _grid: _StubGrid
var _hero: Hero
var _taunt: HeroTaunt
var _tuning: HeroTuning
var _spy: EventBusSpy


func before_test() -> void:
	_tuning = HeroTuning.load_default()
	_grid = _StubGrid.new()
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm.set_physics_process(false)
	_mm._grid = _grid
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm._hero_alive = true
	_mm._hero_cell = Vector2i(3, 1)
	_hero = Hero.new()
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero.global_position = HERO_AT
	_hero.apply_placeholder_base_stats()
	_hero._phase = Hero.HeroPhase.COMBAT
	_mm.hero_position_source = func() -> Vector2: return _hero.global_position
	_taunt = HeroTaunt.new()
	_taunt.hero = _hero
	_taunt.monster_manager = _mm
	add_child(_taunt)
	_taunt.set_physics_process(false)
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.hero_taunted)
	_spy.watch(GEventBus.hero_incoming_damage)


func after_test() -> void:
	_spy.disconnect_all()
	_taunt.free()
	_hero.free()
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm.free()


## A monster standing on the lane at `x` cells, walking toward +x.
func _spawn(id: String, x: float) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	var entity: MonsterEntity = _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1, 1.0, false)
	entity.path_anchor = Vector2(x * CELL, 0.0)
	entity.path_step_index = floori(x) + 1
	_mm._sync_flow_position(entity)
	return entity


func _walk(seconds: float) -> void:
	for i: int in roundi(seconds / 0.05):
		_mm._pass3_movement(0.05)


func test_hero_taunt_catches_only_monsters_in_reach_and_starts_the_cooldown() -> void:
	var near: MonsterEntity = _spawn("goblin_runner", 1.5)
	var far: MonsterEntity = _spawn("goblin_runner", 8.0)

	assert_bool(_taunt.try_taunt()).is_true()

	assert_float(near.taunt_remaining).is_equal(_tuning.taunt_duration_s)
	assert_float(far.taunt_remaining).is_equal(0.0)
	assert_int(_spy.count("hero_taunted")).is_equal(1)
	assert_bool(_taunt.try_taunt()).is_false()
	_taunt.tick(_tuning.taunt_cooldown_s)
	assert_bool(_taunt.try_taunt()).is_true()


func test_hero_taunt_refused_and_kept_with_nothing_in_reach() -> void:
	_spawn("goblin_runner", 8.0)
	assert_bool(_taunt.try_taunt()).is_false()
	assert_float(_taunt.get_cooldown_remaining()).is_equal(0.0)


func test_taunt_line_says_when_no_monster_is_near() -> void:
	var line: TauntLine = auto_free(TauntLine.new())
	add_child(line)
	_taunt.try_taunt()
	assert_str(line.text).is_equal(tr(&"HUD_TAUNT_NO_ONE"))
	line._process(TauntLine.REFUSED_SECONDS + 0.1)
	assert_str(line.text).is_equal(tr(&"HUD_TAUNT"))
	remove_child(line)


func test_hero_taunt_leaves_a_burrowed_monster_alone() -> void:
	_spawn("goblin_runner", 2.0).burrowed = true
	assert_bool(_taunt.try_taunt()).is_false()


func test_hero_taunt_walkers_come_up_to_the_hero_and_stop() -> void:
	var walker: MonsterEntity = _spawn("goblin_runner", 1.0)
	_taunt.try_taunt()

	_walk(3.5)

	# It passed cell 1, reached the hero's side at cell 3 and went no further.
	assert_float(walker.path_anchor.x).is_between(2.9 * CELL, 3.3 * CELL)
	assert_bool(_mm.is_held_by_taunt(walker)).is_true()
	walker.taunt_remaining = 0.0
	_walk(0.5)
	assert_float(walker.path_anchor.x).is_greater(3.3 * CELL)


func test_hero_taunt_catches_late_arrivals_for_the_time_left() -> void:
	_spawn("goblin_runner", 2.0)
	var late: MonsterEntity = _spawn("goblin_runner", 8.0)
	_taunt.try_taunt()
	late.global_position = HERO_AT
	_taunt.tick(1.5)
	assert_float(late.taunt_remaining).is_equal_approx(_tuning.taunt_duration_s - 1.5, 0.001)


func test_hero_taunt_does_not_hold_a_boss() -> void:
	var boss: MonsterEntity = _spawn("goblin_warlord_boss", 4.0)
	_taunt.try_taunt()
	assert_float(boss.taunt_remaining).is_greater(0.0)
	assert_bool(_mm.is_held_by_taunt(boss)).is_false()


func test_hero_taunt_turns_a_boss_blow_from_the_tower_onto_the_hero() -> void:
	_grid.towers = [7]
	var boss: MonsterEntity = _spawn("goblin_warlord_boss", 3.0)
	boss.boss_attack_cooldown_remaining = 0.0
	_mm._boss_execute_scan(boss)
	assert_int(boss.boss_locked_target_id).is_equal(7)  # the tower is nearer

	_taunt.try_taunt()
	assert_float(boss.boss_attack_prepare_remaining).is_equal(0.0)
	_mm._boss_execute_scan(boss)

	assert_int(boss.boss_locked_target_id).is_equal(MonsterManager.HERO_TARGET_ID)


func test_hero_taunt_stops_a_wallbreaker_slamming_towers() -> void:
	_grid.towers = [7]
	_mm.tower_siege_sink = func(_id: int, _damage: float, _from: Vector2) -> bool: return true
	var breaker: MonsterEntity = _spawn("goblin_wallbreaker", 3.0)
	breaker.siege_cooldown_remaining = 0.0
	_mm._tick_siege(breaker, 0.1)
	assert_float(breaker.siege_windup_remaining).is_greater(0.0)

	_taunt.try_taunt()
	breaker.siege_cooldown_remaining = 0.0
	_mm._tick_siege(breaker, 0.1)

	assert_float(breaker.siege_windup_remaining).is_equal(0.0)


func test_hero_taunt_wears_off_and_ends_with_the_hero() -> void:
	var walker: MonsterEntity = _spawn("goblin_runner", 2.0)
	_taunt.try_taunt()
	_mm._pass1b_status_effects(_tuning.taunt_duration_s)
	assert_float(walker.taunt_remaining).is_equal(0.0)
	walker.taunt_remaining = 2.0
	_mm._on_hero_died()
	assert_float(walker.taunt_remaining).is_equal(0.0)


func test_hero_taunt_neighbours_claw_together_up_to_the_cap() -> void:
	for i: int in _tuning.taunt_jab_max_attackers + 2:
		_spawn("goblin_runner", 3.0)
	_spawn("goblin_runner", 0.5)  # caught, but out of arm's reach
	_taunt.try_taunt()

	_taunt.tick(_tuning.taunt_jab_interval_s)

	assert_int(_spy.count("hero_incoming_damage")).is_equal(1)
	var ev: HeroIncomingDamageEvent = (_spy.emissions["hero_incoming_damage"] as Array)[0][0]
	assert_float(ev.amount).is_equal_approx(
			_hero.get_max_hp() * _tuning.taunt_jab_share * _tuning.taunt_jab_max_attackers, 0.01)


func test_hero_taunt_dodge_roll_slips_the_claws() -> void:
	_spawn("goblin_runner", 3.0)
	_taunt.try_taunt()
	_hero.try_roll()
	_taunt.tick(_tuning.taunt_jab_interval_s)
	assert_int(_spy.count("hero_incoming_damage")).is_equal(0)


func test_hero_taunt_marks_the_monster_with_a_pip() -> void:
	var walker: MonsterEntity = _spawn("goblin_runner", 2.0)
	_taunt.try_taunt()
	assert_array(MonsterInstance.statuses_from_bits(MonsterManager.status_bits_for(walker))) \
			.contains_exactly([&"taunt"])


func test_hero_taunt_new_mission_makes_it_ready() -> void:
	_spawn("goblin_runner", 2.0)
	_taunt.try_taunt()
	_taunt._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_float(_taunt.get_cooldown_remaining()).is_equal(0.0)


func test_taunt_line_counts_down_then_offers_the_key_again() -> void:
	var line: TauntLine = auto_free(TauntLine.new())
	add_child(line)
	assert_str(line.text).is_equal(tr(&"HUD_TAUNT"))
	line._on_hero_taunted(Vector2.ZERO, 224.0, 4.0, 18.0)
	assert_str(line.text).is_equal(tr(&"HUD_TAUNTING"))
	line._process(4.5)
	assert_str(line.text).is_equal(tr(&"HUD_TAUNT_WAIT") % 14)
	line._process(14.0)
	assert_str(line.text).is_equal(tr(&"HUD_TAUNT"))
	remove_child(line)


func test_taunt_action_is_bound() -> void:
	assert_int(InputMap.action_get_events(&"taunt").size()).is_equal(2)

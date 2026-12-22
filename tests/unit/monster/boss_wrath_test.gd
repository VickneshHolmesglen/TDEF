extends GdUnitTestSuite

## Boss Wrath (2026-12-23, GDD monster.md rule 18b): one long, breakable slam on
## the towers around a nearly dead boss.

class _StubGrid extends RefCounted:
	var towers: Array[int] = [7]

	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / 64.0)

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return towers

	func get_tower_center(id: int) -> Vector2:
		return Vector2(64.0, 0.0) if towers.has(id) else Vector2.INF


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(1, 4)]


var _mm: MonsterManager
var _smashes: int = 0
var _ended: Array[bool] = []
var _hero_hits: Array[float] = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_mm.tower_smash_sink = _on_smash
	_smashes = 0
	_ended.clear()
	_hero_hits.clear()
	GEventBus.boss_wrath_ended.connect(_on_ended)
	GEventBus.hero_incoming_damage.connect(_on_hero_hit)


func after_test() -> void:
	GEventBus.boss_wrath_ended.disconnect(_on_ended)
	GEventBus.hero_incoming_damage.disconnect(_on_hero_hit)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(_mm)
	_mm.free()


func _on_smash(_source: Vector2, _range_cells: float, _fraction: float, _jam: float) -> int:
	_smashes += 1
	return 1


func _on_ended(_entity_id: int, broken: bool) -> void:
	_ended.append(broken)


func _on_hero_hit(ev: HeroIncomingDamageEvent) -> void:
	_hero_hits.append(ev.amount)


func _spawn_boss(id: String, hp_fraction: float) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	var boss: MonsterEntity = _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1, 1.0, false)
	boss.boss_phase = 2
	boss.current_hp = boss.scaled_hp * hp_fraction
	return boss


func test_boss_wrath_waits_for_low_hp_and_a_tower_in_reach() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss("goblin_warlord_boss", 0.3)
	# Act + Assert: too healthy
	_mm._pass2c_archetype_behaviours(0.1)
	assert_float(boss.wrath_remaining).is_equal(0.0)
	# low, but nothing to smash
	boss.current_hp = boss.scaled_hp * 0.25
	(_mm._grid as _StubGrid).towers = []
	_mm._pass2c_archetype_behaviours(0.1)
	assert_bool(boss.wrath_used).is_false()
	# low, with a tower beside it
	(_mm._grid as _StubGrid).towers = [7]
	_mm._pass2c_archetype_behaviours(0.1)
	assert_float(boss.wrath_remaining).is_equal(MonsterManager.WRATH_SECONDS)
	assert_float(_mm._effective_speed(boss)).is_equal(0.0)


func test_boss_wrath_lands_once_and_hits_a_hero_in_the_circle() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss("goblin_warlord_boss", 0.2)
	_mm._hero_alive = true
	_mm._hero_cell = Vector2i(1, 1)
	_mm._pass2c_archetype_behaviours(0.1)
	# Act
	_mm._pass2c_archetype_behaviours(MonsterManager.WRATH_SECONDS)
	_mm._pass2c_archetype_behaviours(1.0)
	_mm._pass2c_archetype_behaviours(MonsterManager.WRATH_SECONDS)
	# Assert
	assert_int(_smashes).is_equal(1)
	assert_array(_ended).contains_exactly([false])
	assert_array(_hero_hits).contains_exactly([boss.resource.base_damage * MonsterManager.WRATH_HERO_DAMAGE_MULT])


func test_boss_wrath_passes_through_a_rolling_hero_but_hits_towers() -> void:
	# Arrange
	_spawn_boss("goblin_warlord_boss", 0.2)
	_mm._hero_alive = true
	_mm._hero_cell = Vector2i(1, 1)
	_mm.hero_invulnerable_source = func() -> bool: return true
	_mm._pass2c_archetype_behaviours(0.1)
	# Act
	_mm._pass2c_archetype_behaviours(MonsterManager.WRATH_SECONDS)
	# Assert
	assert_int(_smashes).is_equal(1)
	assert_array(_hero_hits).is_empty()


func test_boss_wrath_breaks_when_enough_hp_comes_off() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss("goblin_warlord_boss", 0.25)
	_mm._pass2c_archetype_behaviours(0.1)
	# Act + Assert: just short of the break
	boss.current_hp -= boss.scaled_hp * 0.09
	_mm._pass2c_archetype_behaviours(0.1)
	assert_float(boss.wrath_remaining).is_greater(0.0)
	# past it
	boss.current_hp -= boss.scaled_hp * 0.02
	_mm._pass2c_archetype_behaviours(0.1)
	assert_float(boss.wrath_remaining).is_equal(0.0)
	assert_float(boss.stun_remaining).is_equal(MonsterManager.WRATH_STAGGER_SECONDS)
	assert_float(boss.vulnerability_bonus).is_equal(MonsterManager.WRATH_STAGGER_VULNERABILITY)
	assert_array(_ended).contains_exactly([true])
	assert_int(_smashes).is_equal(0)


func test_boss_wrath_breaks_on_a_stun() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_boss("goblin_warlord_boss", 0.2)
	_mm._pass2c_archetype_behaviours(0.1)
	# Act
	_mm.apply_stun(boss.entity_id, 0.2)
	# Assert
	assert_array(_ended).contains_exactly([true])
	assert_float(boss.stun_remaining).is_equal(MonsterManager.WRATH_STAGGER_SECONDS)


func test_boss_wrath_is_the_only_attack_in_flight() -> void:
	# Arrange: the Cairn Ogre also has a siege slam and an ordinary blow
	var ogre: MonsterEntity = _spawn_boss("cairn_ogre_boss", 0.2)
	_mm.tower_siege_sink = func(_id: int, _damage: float, _source: Vector2) -> bool: return true
	ogre.siege_cooldown_remaining = 0.5
	# Act
	_mm._pass2c_archetype_behaviours(0.1)
	_mm._pass2c_archetype_behaviours(1.0)
	_mm._pass2_boss_logic(0.1)
	# Assert
	assert_float(ogre.wrath_remaining).is_greater(0.0)
	assert_int(ogre.siege_target_id).is_equal(-1)
	assert_float(ogre.boss_attack_prepare_remaining).is_equal(0.0)


func test_smash_towers_hits_the_nearest_and_knocks_out_the_rest() -> void:
	# Arrange
	var ts := TowerSystem.new()
	var states: Array[TowerMissionState] = []
	for x: float in [100.0, 60.0, 900.0]:
		var state := TowerMissionState.new()
		state.tower_id = states.size() + 1
		state.world_position = Vector2(x, 0.0)
		state.foundation = FoundationComponent.new()
		state.power = PowerComponent.new()
		state.weapon = WeaponComponent.new()
		state.max_hp = 200.0
		state.current_hp = 200.0
		ts.placed_towers[state.tower_id] = state
		states.append(state)
	# Act
	var caught: int = ts.smash_towers(Vector2.ZERO, 2.5, 0.6, 4.0)
	# Assert
	assert_int(caught).is_equal(2)
	assert_float(states[1].current_hp).is_equal_approx(80.0, 0.001)
	assert_bool(ts.is_tower_sabotaged(2)).is_false()
	assert_float(states[0].current_hp).is_equal(200.0)
	assert_bool(ts.is_tower_sabotaged(1)).is_true()
	assert_bool(ts.is_tower_sabotaged(3)).is_false()
	ts.free()


func test_boss_bar_wrath_gauge_fills_then_clears() -> void:
	# Arrange
	var bar := BossHealthBar.new()
	add_child(bar)
	bar.show_boss("Warlord", 1000.0, [0.5])
	bar.set_hp(250.0, 1000.0)
	# Act + Assert
	assert_float(bar.get_wrath_fraction()).is_equal(-1.0)
	bar.start_wrath(100.0)
	bar.set_hp(200.0, 1000.0)
	assert_float(bar.get_wrath_fraction()).is_equal_approx(0.5, 0.001)
	bar.end_wrath(true)
	assert_float(bar.get_wrath_fraction()).is_equal(1.0)
	bar.hide_bar()
	assert_float(bar.get_wrath_fraction()).is_equal(-1.0)
	bar.queue_free()

extends GdUnitTestSuite

## Throwable bombs (2026-12-24, GDD hero.md Rule 26c): a supply cache gives one,
## a throw needs a wave and a bomb, and the blast hurts, stuns and shoves back
## everything around it.

const CELL := 64.0


class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * CELL

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / CELL)


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]


var _mm: MonsterManager
var _bombs: HeroBombs
var _hero_pos: Vector2 = Vector2.ZERO
var _thrown: Array[Vector2] = []
var _hits: Array[int] = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_hero_pos = Vector2.ZERO
	_bombs = HeroBombs.new()
	_bombs.monster_manager = _mm
	_bombs.cell_size = CELL
	_bombs.hero_position_source = func() -> Vector2: return _hero_pos
	add_child(_bombs)
	_bombs.set_process(false)
	_bombs._phase = "WAVE_ACTIVE"
	_thrown.clear()
	_hits.clear()
	GEventBus.hero_bomb_thrown.connect(_on_thrown)
	GEventBus.hero_bomb_exploded.connect(_on_exploded)


func after_test() -> void:
	GEventBus.hero_bomb_thrown.disconnect(_on_thrown)
	GEventBus.hero_bomb_exploded.disconnect(_on_exploded)
	_bombs.free()
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm.free()


func _on_thrown(_from: Vector2, to: Vector2, _seconds: float, _radius: float) -> void:
	_thrown.append(to)


func _on_exploded(_at: Vector2, _radius: float, hits: int) -> void:
	_hits.append(hits)


func _spawn(id: String, at: Vector2) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	var entity: MonsterEntity = _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1, 1.0, false)
	entity.global_position = at
	return entity


func test_hero_bombs_cache_adds_one_up_to_the_capacity() -> void:
	for i: int in _bombs.bomb.capacity + 2:
		GEventBus.supply_cache_collected.emit(i, Vector2.ZERO, 10, 0)
	assert_int(_bombs.get_count()).is_equal(_bombs.bomb.capacity)


func test_hero_bombs_throw_refused_without_bomb_wave_or_hero() -> void:
	assert_bool(_bombs.throw_at(Vector2(CELL, 0.0))).is_false()
	_bombs.add_bombs(1)
	_bombs._phase = "INTERMISSION"
	assert_bool(_bombs.throw_at(Vector2(CELL, 0.0))).is_false()
	_bombs._phase = "WAVE_ACTIVE"
	_hero_pos = Vector2.INF
	assert_bool(_bombs.throw_at(Vector2(CELL, 0.0))).is_false()
	_hero_pos = Vector2.ZERO
	assert_bool(_bombs.throw_at(_bombs.auto_aim())).is_false()  # nothing in reach to aim at
	assert_int(_bombs.get_count()).is_equal(1)
	assert_array(_thrown).is_empty()


func test_hero_bombs_far_aim_lands_at_full_range() -> void:
	_bombs.add_bombs(1)
	assert_bool(_bombs.throw_at(Vector2(CELL * 20.0, 0.0))).is_true()
	assert_vector(_thrown[0]).is_equal_approx(Vector2(_bombs.bomb.range_cells * CELL, 0.0), Vector2(0.01, 0.01))
	assert_int(_bombs.get_count()).is_equal(0)


func test_hero_bombs_blast_hits_only_monsters_in_radius_after_the_flight() -> void:
	# Arrange
	var near: MonsterEntity = _spawn("armored_brute", Vector2(CELL * 3.0, 10.0))
	var far: MonsterEntity = _spawn("armored_brute", Vector2(CELL * 3.0, CELL * 2.0))
	_bombs.add_bombs(1)
	# Act + Assert: nothing lands while it flies
	_bombs.throw_at(Vector2(CELL * 3.0, 0.0))
	_bombs.tick(_bombs.bomb.flight_seconds * 0.5)
	assert_array(_hits).is_empty()
	_bombs.tick(_bombs.bomb.flight_seconds)
	_mm._pass1_damage()
	assert_array(_hits).contains_exactly([1])
	assert_float(near.current_hp).is_equal_approx(near.scaled_hp - _bombs.bomb.damage_for_wave(1), 0.01)
	assert_float(near.stun_remaining).is_equal_approx(_bombs.bomb.stun_seconds, 0.001)
	assert_float(far.current_hp).is_equal(far.scaled_hp)


func test_hero_bombs_blast_misses_a_burrowed_monster() -> void:
	var entity: MonsterEntity = _spawn("armored_brute", Vector2(CELL, 0.0))
	entity.burrowed = true
	_bombs.add_bombs(1)
	_bombs.throw_at(Vector2(CELL, 0.0))
	_bombs.tick(1.0)
	assert_array(_hits).contains_exactly([0])


func test_hero_bombs_blast_breaks_a_boss_wrath() -> void:
	var boss: MonsterEntity = _spawn("goblin_warlord_boss", Vector2(CELL, 0.0))
	boss.wrath_remaining = 2.0
	_bombs.add_bombs(1)
	_bombs.throw_at(boss.global_position)
	_bombs.tick(1.0)
	assert_float(boss.wrath_remaining).is_equal(0.0)


func test_hero_bombs_auto_aim_picks_the_nearest_monster() -> void:
	_spawn("armored_brute", Vector2(CELL * 5.0, 0.0))
	var near: MonsterEntity = _spawn("armored_brute", Vector2(CELL * 2.0, 0.0))
	assert_vector(_bombs.auto_aim()).is_equal_approx(
			_mm.predict_monster_world_position(near.entity_id, _bombs.bomb.flight_seconds), Vector2(0.01, 0.01))


func test_hero_bombs_new_mission_empties_the_belt() -> void:
	_bombs.add_bombs(2)
	_bombs._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_int(_bombs.get_count()).is_equal(0)


func test_bomb_damage_grows_with_the_wave() -> void:
	var bomb := BombResource.new()
	assert_int(bomb.damage_for_wave(1)).is_equal(120)
	assert_int(bomb.damage_for_wave(6)).is_equal(192)


func test_bomb_belt_shows_only_while_bombs_are_carried() -> void:
	var belt: BombBelt = auto_free(BombBelt.new())
	add_child(belt)
	assert_bool(belt.visible).is_false()
	GEventBus.hero_bombs_changed.emit(2, 3, true)
	assert_bool(belt.visible).is_true()
	assert_int(belt.get_count()).is_equal(2)
	GEventBus.hero_bombs_changed.emit(0, 3, false)
	assert_bool(belt.visible).is_false()
	remove_child(belt)


func test_throw_bomb_action_is_bound() -> void:
	assert_bool(InputMap.has_action(&"throw_bomb")).is_true()
	assert_int(InputMap.action_get_events(&"throw_bomb").size()).is_equal(2)

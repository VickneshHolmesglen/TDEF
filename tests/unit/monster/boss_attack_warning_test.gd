extends GdUnitTestSuite

## Boss attack warnings (2026-12-23, Queue "red ground markings before slams
## and charges"): a boss's blow at a tower winds up for its
## hero_attack_windup_seconds with a red marking under the tower, a stun
## breaks it, and a charging boss marks the route it is about to cover.

const DELTA: float = 1.0 / 60.0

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
	_hits.clear()
	GEventBus.boss_tower_attack_attempted.connect(_on_hit)


func after_test() -> void:
	GEventBus.boss_tower_attack_attempted.disconnect(_on_hit)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(_mm)
	_mm.free()


func _on_hit(_boss_id: int, tower_id: int, _damage: float, _wave: int) -> void:
	_hits.append(tower_id)


func _spawn(id: String) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1, 1.0, false)


func test_boss_blow_winds_up_marked_then_lands_at_the_shipped_pace() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn("goblin_warlord_boss")
	var windup: float = boss.resource.hero_attack_windup_seconds
	# Act: halfway through the wind-up
	_mm._pass2_boss_logic(windup * 0.5)
	_mm._sync_tower_mark(boss, DELTA)
	var half: float = boss.monster_instance.get_tower_mark_progress()
	var hits_half: int = _hits.size()
	_mm._pass2_boss_logic(windup * 0.5)
	_mm._sync_tower_mark(boss, DELTA)
	# Assert
	assert_float(half).is_equal_approx(0.5, 0.001)
	assert_int(hits_half).is_equal(0)
	assert_array(_hits).contains_exactly([7])
	assert_float(boss.monster_instance.get_tower_mark_progress()).is_equal(-1.0)
	assert_float(boss.boss_attack_cooldown_remaining + windup).is_equal_approx(
			boss.resource.base_attack_interval, windup * 0.5 + 0.001)


func test_stun_breaks_the_blow_and_restarts_the_interval() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn("goblin_warlord_boss")
	_mm._pass2_boss_logic(DELTA)
	# Act
	_mm.apply_stun(boss.entity_id, 1.0)
	# Assert
	assert_float(boss.boss_attack_prepare_remaining).is_equal(0.0)
	assert_int(boss.boss_locked_target_id).is_equal(-1)
	assert_float(boss.boss_attack_cooldown_remaining).is_equal(boss.resource.base_attack_interval)
	assert_array(_hits).is_empty()


func test_stun_breaks_a_siege_slam() -> void:
	# Arrange
	var ogre: MonsterEntity = _spawn("cairn_ogre_boss")
	_mm.tower_siege_sink = func(id: int, _damage: float, _source: Vector2) -> bool:
		_hits.append(id)
		return true
	_mm._pass2c_archetype_behaviours(5.1)
	var target: int = ogre.siege_target_id
	# Act
	_mm.apply_stun(ogre.entity_id, 0.2)
	ogre.stun_remaining = 0.0
	_mm._pass2c_archetype_behaviours(1.0)
	# Assert
	assert_int(target).is_equal(7)
	assert_int(ogre.siege_target_id).is_equal(-1)
	assert_array(_hits).is_empty()


func test_only_one_attack_winds_up_at_a_time() -> void:
	# Arrange: the ogre is winding up its siege slam
	var ogre: MonsterEntity = _spawn("cairn_ogre_boss")
	_mm.tower_siege_sink = func(_id: int, _damage: float, _source: Vector2) -> bool: return true
	_mm._pass2c_archetype_behaviours(5.1)
	# Act
	_mm._pass2_boss_logic(DELTA)
	# Assert
	assert_float(ogre.siege_windup_remaining).is_greater(0.0)
	assert_float(ogre.boss_attack_prepare_remaining).is_equal(0.0)


func test_marking_clears_when_the_tower_is_sold() -> void:
	var boss: MonsterEntity = _spawn("goblin_warlord_boss")
	_mm._pass2_boss_logic(DELTA)
	_mm._sync_tower_mark(boss, DELTA)
	var shown: float = boss.monster_instance.get_tower_mark_progress()
	(_mm._grid as _StubGrid).towers.clear()
	_mm._sync_tower_mark(boss, DELTA)
	assert_float(shown).is_greater_equal(0.0)
	assert_float(boss.monster_instance.get_tower_mark_progress()).is_equal(-1.0)


func test_route_ahead_follows_the_corner_for_the_asked_distance() -> void:
	# Arrange: spawned on (0,0); the route turns down at (1,0)
	var boss: MonsterEntity = _spawn("twinhead_warden_boss")
	# Act
	var points: PackedVector2Array = _mm._route_ahead(boss, 96.0)
	# Assert
	assert_array(points).contains_exactly([Vector2.ZERO, Vector2(64, 0), Vector2(64, 32)])


func test_partial_line_cuts_by_length() -> void:
	var line := PackedVector2Array([Vector2.ZERO, Vector2(10, 0), Vector2(10, 10)])
	assert_array(AttackGroundMark.partial_line(line, 0.75)).contains_exactly(
			[Vector2.ZERO, Vector2(10, 0), Vector2(10, 5)])
	assert_array(AttackGroundMark.partial_line(line, 0.0)).contains_exactly([Vector2.ZERO])


func test_breaking_a_blow_is_announced_once() -> void:
	var feats: Array[StringName] = []
	var hear: Callable = func(feat: StringName, _at: Vector2) -> void: feats.append(feat)
	GEventBus.monster_feat.connect(hear)
	var boss: MonsterEntity = _spawn("goblin_warlord_boss")
	_mm.apply_stun(boss.entity_id, 0.1)  # nothing wound up yet
	boss.stun_remaining = 0.0
	_mm._pass2_boss_logic(DELTA)
	_mm.apply_stun(boss.entity_id, 1.0)
	GEventBus.monster_feat.disconnect(hear)
	assert_array(feats).is_equal([&"blow_broken"] as Array[StringName])

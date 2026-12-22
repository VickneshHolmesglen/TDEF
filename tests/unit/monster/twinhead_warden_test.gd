extends GdUnitTestSuite

## Twinhead Warden (2026-12-23, Queue "A boss for every map that lacks one",
## slice 10: The Twinpass). Built from two existing roles: its gate-slab shield
## guards the ground monsters behind it (shield-bearer role, 3 cells, -40 %
## tower damage) and every 8 s it winds up and charges (charger role), leaving
## that escort behind. Phase 2 at half HP brings four Goblin Chargers. Stubs
## mirror prismhorn_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / 64.0)

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []

	func remove_tower(_tower_id: int) -> void:
		pass


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0),
				Vector2i(6, 0), Vector2i(7, 0)]


const BOSS_PATH: String = "res://assets/data/monsters/twinhead_warden_boss.tres"

var _mm: MonsterManager


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["twinhead_warden_boss", "goblin_charger", "iron_colossus_elite"]:
		var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
		_mm._resource_table[res.monster_id] = res
	_mm.set_physics_process(false)


func after_test() -> void:
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm._pending_deaths.clear()
	remove_child(_mm)
	_mm.free()


## Spawns `id` and puts it at world x on the straight test lane (y = 0).
func _spawn_at(id: StringName, x: float) -> MonsterEntity:
	var m: MonsterEntity = _mm.spawn_monster(id, Vector2i(0, 0), 1, 1, 1.0, false)
	m.lifecycle_state = MonsterEntity.State.ACTIVE
	m.path_anchor = Vector2(x, 0.0)
	m.global_position = Vector2(x, 0.0)
	m.path_step_index = clampi(ceili(x / 64.0), 0, 7)
	return m


func _count(id: StringName) -> int:
	var n: int = 0
	for m: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(m) and m.lifecycle_state != MonsterEntity.State.DEAD \
				and m.resource.monster_id == id:
			n += 1
	return n


func test_warden_shipped_data_is_a_valid_guarding_charging_boss() -> void:
	# Arrange + Act
	var res := load(BOSS_PATH) as MonsterResource
	# Assert
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.is_shieldbearer()).is_true()
	assert_bool(res.is_charger()).is_true()
	assert_str(String(res.drop_table_id)).is_equal("warlord_drops")
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_warden_shields_the_escort_behind_it_only() -> void:
	# Arrange: 2 cells behind, 1 cell ahead, 4 cells behind
	var boss: MonsterEntity = _spawn_at(&"twinhead_warden_boss", 320.0)
	var behind: MonsterEntity = _spawn_at(&"iron_colossus_elite", 192.0)
	var ahead: MonsterEntity = _spawn_at(&"iron_colossus_elite", 384.0)
	var straggler: MonsterEntity = _spawn_at(&"iron_colossus_elite", 64.0)
	# Act
	_mm._pass2d_shield_guard()
	# Assert
	assert_float(behind.guard_reduction).is_equal_approx(0.4, 0.001)
	assert_float(ahead.guard_reduction).is_equal(0.0)
	assert_float(straggler.guard_reduction).is_equal(0.0)
	assert_float(boss.guard_reduction).is_equal(0.0)


func test_warden_stun_drops_the_shield_and_cancels_the_charge() -> void:
	# Arrange: the charge is being wound up with an escort behind
	var boss: MonsterEntity = _spawn_at(&"twinhead_warden_boss", 320.0)
	var behind: MonsterEntity = _spawn_at(&"iron_colossus_elite", 192.0)
	boss.dash_cooldown_remaining = 0.05
	_mm._tick_dash(boss, 0.1)
	assert_float(boss.windup_remaining).is_equal_approx(1.0, 0.001)
	# Act
	boss.stun_remaining = 0.5
	_mm._tick_dash(boss, 0.1)
	_mm._pass2d_shield_guard()
	# Assert
	assert_float(boss.windup_remaining).is_equal(0.0)
	assert_float(boss.dash_remaining).is_equal(0.0)
	assert_float(behind.guard_reduction).is_equal(0.0)


func test_warden_charge_bursts_after_its_windup() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_at(&"twinhead_warden_boss", 0.0)
	var walk: float = _mm._effective_speed(boss)
	boss.dash_cooldown_remaining = 0.05
	# Act
	_mm._tick_dash(boss, 0.1)
	_mm._tick_dash(boss, 1.01)
	# Assert
	assert_float(boss.dash_remaining).is_equal_approx(1.2, 0.001)
	assert_float(_mm._effective_speed(boss)).is_equal_approx(walk * 2.2, 0.001)


func test_warden_phase_two_brings_four_chargers() -> void:
	# Arrange
	var boss: MonsterEntity = _spawn_at(&"twinhead_warden_boss", 0.0)
	# Act
	_mm._apply_status_damage(boss, boss.scaled_hp * 0.55, &"tower")
	_mm._spawn_pending_splits()
	# Assert
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"goblin_charger")).is_equal(4)


func test_warden_has_a_model_and_leads_a_shielded_escort_on_the_twinpass() -> void:
	# Arrange + Act
	var waves := load("res://assets/data/waves/the_twinpass_waves.tres") as WaveConfig
	var entries: Array = waves.wave_scripts[8].entries
	# Assert
	assert_bool(UnitModel3D.has_model(&"twinhead_warden_boss")).is_true()
	assert_int(UnitModel3D.GAIT_STYLE_BY_MODEL[&"twinhead_warden_boss"]).is_equal(UnitModel3D.GaitStyle.STOMP)
	assert_str(String(entries[3].monster_id)).is_equal("twinhead_warden_boss")
	assert_str(String(entries[4].monster_id)).is_equal("iron_colossus_elite")
	assert_int(entries[4].spawn_cell_index).is_equal(entries[3].spawn_cell_index)
	for e: WaveSpawnEntry in entries:
		assert_str(String(e.monster_id)).is_not_equal("goblin_warlord_boss")

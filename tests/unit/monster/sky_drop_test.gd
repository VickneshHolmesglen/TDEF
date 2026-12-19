## Sky drops (2026-12-20, Queue "Spawn variety" slice 3): a flyer wave entry
## with surface_fraction > 0 circles out of reach above a point partway along
## its flight line while its shadow grows on the lane, then dives in there.
extends GdUnitTestSuite

const MAPS_WITH_SKY_DROPS: Array[String] = [
	"the_ashfields", "the_broodwarrens", "the_coilmarsh", "the_duskwood",
	"the_mirefen", "the_riftgate", "the_twinpass",
]


class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0 + 32.0, float(cell.y) * 64.0 + 32.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(int(pos.x / 64.0), int(pos.y / 64.0))

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []

	func get_spawn_cells() -> Array[Vector2i]:
		return [Vector2i(0, 2)]

	func get_goal_cells() -> Array[Vector2i]:
		return [Vector2i(20, 2)]


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		var path: Array[Vector2i] = []
		for x: int in range(0, 21):
			path.append(Vector2i(x, 2))
		return path


var _mm: MonsterManager
var _landed: Array[int] = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._resource_table = {}
	_add_resource(&"test_mole", false)
	_add_resource(&"test_bat", true)
	_landed.clear()
	GEventBus.sky_drop_landed.connect(_on_landed)


func after_test() -> void:
	GEventBus.sky_drop_landed.disconnect(_on_landed)
	_mm.clear_all_entities()
	remove_child(_mm)
	_mm.free()


func _on_landed(entity_id: int, _position: Vector2) -> void:
	_landed.append(entity_id)


func _add_resource(monster_id: StringName, flying: bool) -> void:
	var res := MonsterResource.new()
	res.monster_id = monster_id
	res.display_name = String(monster_id)
	res.base_hp = 100.0
	res.base_speed = 1.0
	if flying:
		res.movement_type = "flying"
	_mm._resource_table[monster_id] = res


func _request(monster_id: StringName, fraction: float) -> MonsterEntity:
	var entry := WaveSpawnEntry.new(monster_id)
	entry.surface_fraction = fraction
	_mm._on_monster_spawn_requested(entry.to_payload(1, 1.0, Vector2i(0, 2), false))
	return _mm.active_monsters.back() as MonsterEntity


func test_sky_drop_flyer_waits_overhead_mid_lane_untargetable() -> void:
	var bat: MonsterEntity = _request(&"test_bat", 0.5)
	var expected_step: int = MonsterManager.ambush_surface_step(bat.current_path.size(), 0.5)
	assert_int(expected_step).is_greater(1)
	assert_int(bat.path_step_index).is_equal(expected_step)
	assert_float(bat.ambush_surface_remaining).is_equal(MonsterManager.SKY_DROP_WARN_SECONDS)
	assert_bool(_mm.is_monster_targetable(bat.entity_id)).is_false()
	assert_float(_mm._effective_speed(bat)).is_equal(0.0)
	var instance: MonsterInstance = bat.monster_instance
	assert_bool(instance.is_sky_drop_overhead()).is_true()
	assert_bool(instance.is_burrowed()).is_false()  # no dirt mound for a flyer
	assert_float(instance.get_drop_lift()).is_equal(MonsterInstance.SKY_ENTRANCE_HEIGHT_PX)
	assert_int(instance.get_spawn_entrance()).is_equal(MonsterInstance.SpawnEntrance.SKY)


func test_sky_drop_shadow_grows_during_warning() -> void:
	var bat: MonsterEntity = _request(&"test_bat", 0.5)
	await get_tree().create_timer(MonsterManager.SKY_DROP_WARN_SECONDS * 0.6).timeout
	var mid: float = bat.monster_instance.get_sky_drop_shadow()
	assert_float(mid).is_greater(0.05)
	assert_float(mid).is_less(1.0)


func test_sky_drop_dives_in_after_warning() -> void:
	var bat: MonsterEntity = _request(&"test_bat", 0.5)
	_mm._pass2c_archetype_behaviours(MonsterManager.SKY_DROP_WARN_SECONDS * 0.5)
	assert_array(_landed).is_empty()
	assert_bool(_mm.is_monster_targetable(bat.entity_id)).is_false()
	_mm._pass2c_archetype_behaviours(MonsterManager.SKY_DROP_WARN_SECONDS * 0.6)
	assert_array(_landed).contains_exactly([bat.entity_id])
	assert_bool(_mm.is_monster_targetable(bat.entity_id)).is_true()
	assert_float(_mm._effective_speed(bat)).is_greater(0.0)
	assert_bool(bat.monster_instance.is_sky_drop_overhead()).is_false()
	await get_tree().create_timer(MonsterInstance.SKY_ENTRANCE_SECONDS + 0.3).timeout
	assert_float(bat.monster_instance.get_drop_lift()).is_equal_approx(0.0, 0.01)
	assert_float(bat.monster_instance.get_sky_drop_shadow()).is_equal_approx(0.0, 0.01)


func test_sky_drop_needs_a_flyer() -> void:
	var mole: MonsterEntity = _request(&"test_mole", 0.0)
	assert_bool(_mm.start_sky_drop(mole, 0.5)).is_false()
	assert_float(mole.ambush_surface_remaining).is_equal(0.0)
	var bat: MonsterEntity = _request(&"test_bat", 0.0)
	assert_bool(bat.monster_instance.is_sky_drop_overhead()).is_false()
	assert_int(bat.path_step_index).is_less(2)


func test_sky_drop_shipped_waves_put_two_diving_moths_on_each_flyer_map() -> void:
	for map_id: String in MAPS_WITH_SKY_DROPS + ["the_gap", "the_foothills"]:
		var config: WaveConfig = load("res://assets/data/waves/%s_waves.tres" % map_id) as WaveConfig
		var count: int = 0
		for wave: WaveScript in config.wave_scripts:
			for entry: WaveSpawnEntry in wave.entries:
				if entry.surface_fraction > 0.0 and entry.monster_id == &"ashwing_moth":
					count += 1
					assert_float(entry.surface_fraction).is_equal(0.5)
					assert_int(entry.swarm_count).is_equal(0)
		var expected: int = 2 if map_id in MAPS_WITH_SKY_DROPS else 0
		assert_int(count).override_failure_message("%s sky drops" % map_id).is_equal(expected)

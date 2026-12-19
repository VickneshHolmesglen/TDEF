## Ambush burrowers (2026-12-19, Queue "Spawn variety" slice 2): a wave entry
## with surface_fraction > 0 digs under the first stretch of its lane, tremors
## for MonsterManager.AMBUSH_TREMOR_SECONDS at its surfacing spot (held,
## untargetable) and then bursts out partway down the route.
extends GdUnitTestSuite

const MAPS_WITH_AMBUSHERS: Array[String] = [
	"the_ashfields", "the_broodwarrens", "the_coilmarsh", "the_duskwood", "the_foothills",
	"the_hollow", "the_mirefen", "the_narrows", "the_riftgate", "the_shardplain", "the_twinpass",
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
var _surfaced: Array[int] = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._resource_table = {}
	_add_resource(&"test_mole", false)
	_add_resource(&"test_bat", true)
	_surfaced.clear()
	GEventBus.burrower_surfaced.connect(_on_surfaced)


func after_test() -> void:
	GEventBus.burrower_surfaced.disconnect(_on_surfaced)
	_mm.clear_all_entities()
	remove_child(_mm)
	_mm.free()


func _on_surfaced(entity_id: int, _position: Vector2) -> void:
	_surfaced.append(entity_id)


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


func test_ambush_surface_step_picks_share_of_route_inside_the_ends() -> void:
	assert_int(MonsterManager.ambush_surface_step(21, 0.35)).is_equal(7)
	assert_int(MonsterManager.ambush_surface_step(21, 0.0)).is_equal(0)
	assert_int(MonsterManager.ambush_surface_step(2, 0.5)).is_equal(0)
	# Capped at AMBUSH_MAX_FRACTION and never the gate cell.
	assert_int(MonsterManager.ambush_surface_step(21, 5.0)).is_equal(16)
	assert_int(MonsterManager.ambush_surface_step(3, 0.8)).is_equal(1)


func test_ambush_payload_carries_fraction_but_swarms_never_ambush() -> void:
	var entry := WaveSpawnEntry.new(&"test_mole")
	entry.surface_fraction = 0.35
	assert_float(entry.to_payload(1, 1.0, Vector2i.ZERO, false).surface_fraction).is_equal(0.35)
	entry.swarm_count = 10
	assert_float(entry.to_payload(1, 1.0, Vector2i.ZERO, false).surface_fraction).is_equal(0.0)


func test_ambush_spawn_waits_underground_mid_lane_untargetable() -> void:
	var entity: MonsterEntity = _request(&"test_mole", 0.35)
	assert_int(entity.path_step_index).is_equal(7)
	assert_float(entity.global_position.distance_to(Vector2(7 * 64 + 32, 2 * 64 + 32))).is_less(33.0)
	assert_bool(entity.burrowed).is_true()
	assert_bool(_mm.is_monster_targetable(entity.entity_id)).is_false()
	assert_float(_mm._effective_speed(entity)).is_equal(0.0)
	assert_bool(entity.monster_instance.is_burrowed()).is_true()
	assert_float(entity.monster_instance.get_burrow_depth()).is_equal_approx(1.0, 0.001)
	assert_int(entity.monster_instance.get_spawn_entrance()).is_equal(MonsterInstance.SpawnEntrance.BURROW)


func test_ambush_spawn_surfaces_after_tremor() -> void:
	var entity: MonsterEntity = _request(&"test_mole", 0.35)
	_mm._pass2c_archetype_behaviours(MonsterManager.AMBUSH_TREMOR_SECONDS * 0.5)
	assert_bool(entity.burrowed).is_true()
	assert_array(_surfaced).is_empty()
	_mm._pass2c_archetype_behaviours(MonsterManager.AMBUSH_TREMOR_SECONDS * 0.6)
	assert_bool(entity.burrowed).is_false()
	assert_bool(_mm.is_monster_targetable(entity.entity_id)).is_true()
	assert_float(_mm._effective_speed(entity)).is_greater(0.0)
	assert_array(_surfaced).contains_exactly([entity.entity_id])
	assert_bool(entity.monster_instance.is_burrowed()).is_false()


func test_ambush_flyers_never_tremor_and_zero_fraction_walks_out() -> void:
	# A flyer with a fraction sky-drops instead (sky_drop_test.gd): no mound.
	var bat: MonsterEntity = _request(&"test_bat", 0.35)
	assert_bool(bat.monster_instance.is_burrowed()).is_false()
	assert_int(bat.monster_instance.get_spawn_entrance()).is_equal(MonsterInstance.SpawnEntrance.SKY)
	var walker: MonsterEntity = _request(&"test_mole", 0.0)
	assert_bool(walker.burrowed).is_false()
	assert_int(walker.path_step_index).is_less(2)


func test_ambush_shipped_waves_put_two_ground_ambushers_on_each_map() -> void:
	for map_id: String in MAPS_WITH_AMBUSHERS + ["the_gap"]:
		var config: WaveConfig = load("res://assets/data/waves/%s_waves.tres" % map_id) as WaveConfig
		var count: int = 0
		for wave: WaveScript in config.wave_scripts:
			for entry: WaveSpawnEntry in wave.entries:
				if entry.surface_fraction > 0.0 and entry.monster_id != &"ashwing_moth":
					count += 1
					assert_float(entry.surface_fraction).is_between(0.2, 0.5)
					assert_int(entry.swarm_count).is_equal(0)
					var res: MonsterResource = load("res://assets/data/monsters/%s.tres" % entry.monster_id) as MonsterResource
					assert_bool(res != null and not res.is_flying()).override_failure_message(
							"%s: ambusher %s must be a ground monster" % [map_id, entry.monster_id]).is_true()
		var expected: int = 2 if map_id in MAPS_WITH_AMBUSHERS else 0
		assert_int(count).override_failure_message("%s ambushers" % map_id).is_equal(expected)

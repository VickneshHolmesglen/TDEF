extends GdUnitTestSuite

## Rolling boulders map hazard (map-hazards spec 2026-12-25): it rolls on the
## lane's longest straight stretch after a warning, hits each walker once and
## the hero too, and a dodge roll passes through it.

const CELL := 64.0
const LANE_ROW := 5

var _mm: MonsterManager
var _grid: Grid
var _boulders: RollingBoulders
var _hero_at: Vector2 = Vector2.INF
var _hero_rolling: bool = false
var _hero_hits: Array[float] = []
var _damage: Dictionary[int, int] = {}
var _dodges: int = 0
var _ended: Array[bool] = []


func before_test() -> void:
	var config := GridConfig.new()
	config.cols = 12
	config.rows = 10
	config.cell_size = CELL
	for x: int in config.cols:
		for y: int in config.rows:
			config.cells[Vector2i(x, y)] = Grid.CellType.PATH if y == LANE_ROW else Grid.CellType.PLACEABLE
	_grid = auto_free(Grid.new())
	_grid.initialize(config)
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _grid
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_hero_at = Vector2.INF
	_hero_rolling = false
	_boulders = RollingBoulders.new()
	_boulders.monster_manager = _mm
	_boulders.grid = _grid
	_boulders.lane_source = func() -> Array[Vector2i]: return _straight_lane()
	_boulders.hero_position_source = func() -> Vector2: return _hero_at
	_boulders.hero_max_hp_source = func() -> float: return 200.0
	_boulders.hero_invulnerable_source = func() -> bool: return _hero_rolling
	add_child(_boulders)
	_boulders.set_process(false)
	_hero_hits.clear()
	_damage.clear()
	_dodges = 0
	_ended.clear()
	GEventBus.monster_damage_taken.connect(_on_monster_damage)
	GEventBus.hero_incoming_damage.connect(_on_hero_damage)
	GEventBus.hero_dodged_blow.connect(_on_dodged)
	GEventBus.boulder_ended.connect(_on_ended)


func after_test() -> void:
	GEventBus.monster_damage_taken.disconnect(_on_monster_damage)
	GEventBus.hero_incoming_damage.disconnect(_on_hero_damage)
	GEventBus.hero_dodged_blow.disconnect(_on_dodged)
	GEventBus.boulder_ended.disconnect(_on_ended)
	_boulders.free()
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm.free()


func _on_monster_damage(payload: MonsterDamageTaken) -> void:
	assert_bool(_damage.has(payload.entity_id)).is_false()  # once per boulder
	_damage[payload.entity_id] = payload.amount


func _on_hero_damage(payload: HeroIncomingDamageEvent) -> void:
	_hero_hits.append(payload.amount)


func _on_dodged(_entity_id: int) -> void:
	_dodges += 1


func _on_ended(_at: Vector2, rolled: bool) -> void:
	_ended.append(rolled)


func _straight_lane() -> Array[Vector2i]:
	var lane: Array[Vector2i] = []
	for x: int in 12:
		lane.append(Vector2i(x, LANE_ROW))
	return lane


func _spawn(id: String, cell: Vector2i) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	var route: Array[Vector2i] = _straight_lane()
	var entity: MonsterEntity = _mm.spawn_on_route(res.monster_id, route.slice(cell.x), 1, 1)
	entity.global_position = _grid.cell_to_world(cell)
	return entity


func _roll_to_the_end() -> void:
	for i: int in 400:
		_boulders.tick(0.02)
		if not _ended.is_empty():
			return


func test_boulder_longest_run_picks_the_longest_straight_without_the_ends() -> void:
	# Arrange: 4 right, 6 down, 3 right (corners shared), portal first.
	var lane: Array[Vector2i] = []
	for x: int in 5:
		lane.append(Vector2i(x, 0))
	for y: int in range(1, 7):
		lane.append(Vector2i(4, y))
	for x: int in range(5, 8):
		lane.append(Vector2i(x, 6))

	# Act / Assert: the corner cells belong to the run.
	var run: Array[Vector2i] = RollingBoulders.longest_run(lane, 3, 8)
	assert_int(run.size()).is_equal(7)
	assert_that(run[0]).is_equal(Vector2i(4, 0))
	assert_that(run[6]).is_equal(Vector2i(4, 6))
	# A long run is cut to its middle, and never reaches the portal or the gate.
	var cut: Array[Vector2i] = RollingBoulders.longest_run(_straight_lane(), 3, 8)
	assert_int(cut.size()).is_equal(8)
	assert_int(cut[0].x).is_greater_equal(1)
	assert_int(cut[7].x).is_less_equal(10)


func test_boulder_longest_run_too_winding_or_empty_lane_gives_none() -> void:
	var zigzag: Array[Vector2i] = []
	for i: int in 8:
		zigzag.append(Vector2i((i + 1) / 2, i / 2))
	assert_array(RollingBoulders.longest_run(zigzag, 3, 8)).is_empty()
	var none: Array[Vector2i] = []
	assert_array(RollingBoulders.longest_run(none, 3, 8)).is_empty()


func test_boulder_waits_for_hazard_map_wave_two_and_monsters() -> void:
	GEventBus.wave_started.emit(2, 8, 1.0)
	assert_int(_boulders.get_state()).is_equal(RollingBoulders.State.IDLE)
	_boulders.hazard_enabled = true
	GEventBus.wave_started.emit(1, 8, 1.0)
	assert_int(_boulders.get_state()).is_equal(RollingBoulders.State.IDLE)
	GEventBus.wave_started.emit(2, 8, 1.0)
	_boulders.tick(_boulders.boulder.first_delay + 0.1)
	assert_int(_boulders.get_state()).is_equal(RollingBoulders.State.WAITING)
	_spawn("goblin_runner", Vector2i(2, LANE_ROW))
	_boulders.tick(RollingBoulders.RETRY_SECONDS + 0.1)
	assert_int(_boulders.get_state()).is_equal(RollingBoulders.State.WARNING)


func test_boulder_hits_nothing_during_the_warning() -> void:
	_boulders.start()
	_hero_at = _boulders.get_boulder_position()
	_boulders.tick(_boulders.boulder.warning_seconds - 0.1)
	assert_array(_hero_hits).is_empty()


func test_boulder_hurts_stuns_and_shoves_walkers_once() -> void:
	var runner: MonsterEntity = _spawn("goblin_runner", Vector2i(5, LANE_ROW))
	runner.path_step_index = 0
	_boulders.start()
	_roll_to_the_end()

	assert_int(_damage[runner.entity_id]).is_equal(roundi(runner.scaled_hp * 0.35))
	assert_float(runner.stun_remaining).is_greater(0.0)
	assert_array(_ended).contains_exactly([true])
	assert_int(_boulders.get_state()).is_equal(RollingBoulders.State.WAITING)


func test_boulder_spares_flyers_and_never_stuns_a_boss() -> void:
	var moth: MonsterEntity = _spawn("ashwing_moth", Vector2i(5, LANE_ROW))
	var boss: MonsterEntity = _spawn("goblin_warlord_boss", Vector2i(4, LANE_ROW))
	_boulders.start()
	_roll_to_the_end()

	assert_bool(_damage.has(moth.entity_id)).is_false()
	assert_int(_damage[boss.entity_id]).is_equal(roundi(boss.scaled_hp * 0.03))
	assert_float(boss.stun_remaining).is_equal(0.0)


func test_boulder_hurts_the_hero_once() -> void:
	_hero_at = _grid.cell_to_world(Vector2i(5, LANE_ROW))
	_boulders.start()
	_roll_to_the_end()
	assert_array(_hero_hits).contains_exactly([200.0 * _boulders.boulder.hero_damage_share])


func test_boulder_dodge_roll_passes_through() -> void:
	_hero_at = _grid.cell_to_world(Vector2i(5, LANE_ROW))
	_hero_rolling = true
	_boulders.start()
	_roll_to_the_end()
	assert_array(_hero_hits).is_empty()
	assert_int(_dodges).is_equal(1)


func test_boulder_wave_end_breaks_it_up() -> void:
	_boulders.start()
	_boulders.tick(_boulders.boulder.warning_seconds + 0.1)
	GEventBus.wave_completed.emit(2, 0, false)
	assert_int(_boulders.get_state()).is_equal(RollingBoulders.State.IDLE)
	assert_array(_ended).contains_exactly([true])


func test_boulder_hazard_maps_are_named_on_mission_select() -> void:
	for mission_id: String in ["the_foothills", "the_hollow", "the_twinpass"]:
		var entry := load("res://assets/data/missions/entries/%s_entry.tres" % mission_id) as MissionEntry
		assert_str(String(entry.hazard)).is_equal(String(RollingBoulders.HAZARD_ID))
		var key: String = MissionEntry.hazard_key(entry.hazard)
		assert_str(tr(key)).is_not_equal(key)


func test_boulder_takes_the_lane_the_monsters_are_on() -> void:
	var idle: Array[Vector2i] = _straight_lane()
	var used: Array[Vector2i] = []
	for x: int in 12:
		used.append(Vector2i(x, 2))
	assert_array(RollingBoulders.lane_in_use([], idle)).is_equal(idle)
	var walker: MonsterEntity = auto_free(MonsterEntity.new())
	walker.resource = MonsterResource.new()
	walker.lifecycle_state = MonsterEntity.State.ACTIVE
	walker.current_path = used
	var walkers: Array[MonsterEntity] = [walker]
	assert_array(RollingBoulders.lane_in_use(walkers, idle)).is_equal(used)

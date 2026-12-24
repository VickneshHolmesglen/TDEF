extends GdUnitTestSuite

## Lava vents map hazard (map-hazards spec 2026-12-25): fixed vents on the lane
## glow, erupt and leave burning ground that hurts monsters and the hero.

const CELL := 64.0
const LANE_ROW := 5

var _mm: MonsterManager
var _grid: Grid
var _vents: LavaVents
var _hero_at: Vector2 = Vector2.INF
var _hero_rolling: bool = false
var _hero_hits: Array[float] = []
var _damage: Dictionary[int, int] = {}
var _dodges: int = 0
var _reactions: Array[StringName] = []
var _cooled: int = 0


func before_test() -> void:
	var config := GridConfig.new()
	config.cols = 16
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
	_vents = LavaVents.new()
	_vents.monster_manager = _mm
	_vents.grid = _grid
	_vents.lanes_source = func() -> Array: return [_lane()]
	_vents.hero_position_source = func() -> Vector2: return _hero_at
	_vents.hero_max_hp_source = func() -> float: return 200.0
	_vents.hero_invulnerable_source = func() -> bool: return _hero_rolling
	add_child(_vents)
	_vents.set_process(false)
	_vents.set_seed(7)
	_hero_hits.clear()
	_damage.clear()
	_dodges = 0
	_reactions.clear()
	_cooled = 0
	GEventBus.monster_damage_taken.connect(_on_monster_damage)
	GEventBus.hero_incoming_damage.connect(_on_hero_damage)
	GEventBus.hero_dodged_blow.connect(_on_dodged)
	GEventBus.elemental_reaction.connect(_on_reaction)
	GEventBus.lava_vents_cooled.connect(_on_cooled)


func after_test() -> void:
	GEventBus.monster_damage_taken.disconnect(_on_monster_damage)
	GEventBus.hero_incoming_damage.disconnect(_on_hero_damage)
	GEventBus.hero_dodged_blow.disconnect(_on_dodged)
	GEventBus.elemental_reaction.disconnect(_on_reaction)
	GEventBus.lava_vents_cooled.disconnect(_on_cooled)
	_vents.free()
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm.free()


func _on_monster_damage(payload: MonsterDamageTaken) -> void:
	_damage[payload.entity_id] = payload.amount


func _on_hero_damage(payload: HeroIncomingDamageEvent) -> void:
	_hero_hits.append(payload.amount)


func _on_dodged(_entity_id: int) -> void:
	_dodges += 1


func _on_reaction(reaction: StringName, _at: Vector2, _entity_id: int) -> void:
	_reactions.append(reaction)


func _on_cooled(_indices: PackedInt32Array) -> void:
	_cooled += 1


func _lane() -> Array[Vector2i]:
	var lane: Array[Vector2i] = []
	for x: int in 16:
		lane.append(Vector2i(x, LANE_ROW))
	return lane


func _spawn(id: String, at: Vector2) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	var entity: MonsterEntity = _mm.spawn_on_route(res.monster_id, _lane(), 1, 1)
	entity.global_position = at
	return entity


## Lays the vents and warns; returns the centre of one that will erupt.
func _warn() -> Vector2:
	_vents.place_vents()
	_vents.start()
	return _vents.get_active_centers()[0]


func _erupt() -> void:
	_vents.tick(_vents.vent.warning_seconds + 0.01)


func _burn_count(entity: MonsterEntity) -> int:
	return entity.active_status_effects.filter(
			func(e: ActiveStatusEffect) -> bool: return e.effect_type == "burn").size()


func test_lava_pick_cells_spreads_vents_and_spares_the_lane_ends() -> void:
	var cells: Array[Vector2i] = LavaVents.pick_cells([_lane()], 4, 3.0)
	assert_int(cells.size()).is_equal(4)
	for i: int in cells.size():
		assert_int(cells[i].x).is_between(LavaVents.LANE_END_MARGIN, 15 - LavaVents.LANE_END_MARGIN)
		if i > 0:
			assert_int(cells[i].x - cells[i - 1].x).is_greater_equal(3)


func test_lava_pick_cells_shares_vents_between_lanes_and_handles_short_ones() -> void:
	var other: Array[Vector2i] = []
	for x: int in 16:
		other.append(Vector2i(x, 0))
	var cells: Array[Vector2i] = LavaVents.pick_cells([_lane(), other], 4, 3.0)
	assert_int(cells.filter(func(c: Vector2i) -> bool: return c.y == 0).size()).is_equal(2)
	assert_int(cells.size()).is_equal(4)
	assert_array(LavaVents.pick_cells([], 4, 3.0)).is_empty()
	assert_array(LavaVents.pick_cells([_lane().slice(0, 4)], 4, 3.0)).is_empty()


func test_lava_vents_keep_off_the_river() -> void:
	_grid._water[Vector2i(8, LANE_ROW)] = true
	_vents.place_vents()
	assert_int(_vents.get_centers().size()).is_equal(4)
	for center: Vector2 in _vents.get_centers():
		assert_int(absi(_grid.world_to_cell(center).x - 8)).is_greater(1)


func test_lava_waits_for_hazard_map_wave_two_and_monsters() -> void:
	_vents.place_vents()
	GEventBus.wave_started.emit(2, 8, 1.0)
	assert_int(_vents.get_state()).is_equal(LavaVents.State.IDLE)
	_vents.hazard_enabled = true
	GEventBus.wave_started.emit(1, 8, 1.0)
	assert_int(_vents.get_state()).is_equal(LavaVents.State.IDLE)
	GEventBus.wave_started.emit(2, 8, 1.0)
	_vents.tick(_vents.vent.first_delay + 0.1)
	assert_int(_vents.get_state()).is_equal(LavaVents.State.WAITING)
	_spawn("goblin_runner", Vector2.ZERO)
	_vents.tick(LavaVents.RETRY_SECONDS + 0.1)
	assert_int(_vents.get_state()).is_equal(LavaVents.State.WARNING)
	assert_int(_vents.get_active_centers().size()).is_equal(_vents.vent.vents_per_eruption)


func test_lava_hurts_nothing_during_the_warning() -> void:
	_hero_at = _warn()
	_vents.tick(_vents.vent.warning_seconds - 0.1)
	assert_array(_hero_hits).is_empty()


func test_lava_eruption_hurts_and_lights_a_walker_once() -> void:
	var at: Vector2 = _warn()
	var runner: MonsterEntity = _spawn("goblin_runner", at)
	var far: MonsterEntity = _spawn("goblin_runner", at + Vector2(0.0, _vents.get_radius() + 5.0))
	_erupt()
	_vents.tick(0.5)
	_vents.tick(0.5)

	assert_int(_damage[runner.entity_id]).is_equal(maxi(1, roundi(runner.scaled_hp * 0.25)))
	assert_int(_burn_count(runner)).is_equal(1)
	assert_bool(_damage.has(far.entity_id)).is_false()
	assert_int(_burn_count(far)).is_equal(0)


func test_lava_pool_lights_a_walker_who_arrives_later() -> void:
	var at: Vector2 = _warn()
	_erupt()
	var late: MonsterEntity = _spawn("goblin_runner", at)
	_vents.tick(0.1)
	assert_bool(_damage.has(late.entity_id)).is_false()
	assert_int(_burn_count(late)).is_equal(1)


func test_lava_burst_reaches_flyers_but_the_pool_does_not() -> void:
	var at: Vector2 = _warn()
	var moth: MonsterEntity = _spawn("ashwing_moth", at)
	_erupt()
	_vents.tick(0.1)
	assert_bool(_damage.has(moth.entity_id)).is_true()
	assert_int(_burn_count(moth)).is_equal(0)


func test_lava_sets_off_a_poisoned_monster() -> void:
	var at: Vector2 = _warn()
	var brute: MonsterEntity = _spawn("armored_brute", at)
	_mm.apply_dot(brute.entity_id, "poison", 0.1, 5.0)
	_erupt()
	_vents.tick(0.1)
	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_COMBUST])


func test_lava_burns_the_hero_until_he_steps_out() -> void:
	_hero_at = _warn()
	_erupt()
	assert_array(_hero_hits).contains_exactly([200.0 * _vents.vent.hero_burst_share])
	_vents.tick(_vents.vent.hero_tick_seconds + 0.01)
	assert_int(_hero_hits.size()).is_equal(2)
	assert_float(_hero_hits[1]).is_equal_approx(200.0 * _vents.vent.hero_tick_share, 0.001)
	_hero_at = Vector2.ZERO
	_vents.tick(1.0)
	assert_int(_hero_hits.size()).is_equal(2)


func test_lava_dodge_roll_avoids_the_eruption() -> void:
	_hero_at = _warn()
	_hero_rolling = true
	_erupt()
	assert_array(_hero_hits).is_empty()
	assert_int(_dodges).is_equal(1)


func test_lava_cools_after_its_time_or_when_the_wave_ends() -> void:
	_warn()
	_erupt()
	_vents.tick(_vents.vent.pool_seconds + 0.1)
	assert_int(_vents.get_state()).is_equal(LavaVents.State.WAITING)
	assert_int(_cooled).is_equal(1)
	_vents.start()
	GEventBus.wave_completed.emit(2, 0, false)
	assert_int(_vents.get_state()).is_equal(LavaVents.State.IDLE)
	assert_int(_cooled).is_equal(2)
	assert_int(_vents.get_centers().size()).is_equal(4)  # the vents stay


func test_lava_hazard_maps_are_named_on_mission_select() -> void:
	for mission_id: String in ["the_ashfields", "the_riftgate"]:
		var entry := load("res://assets/data/missions/entries/%s_entry.tres" % mission_id) as MissionEntry
		assert_str(String(entry.hazard)).is_equal(String(LavaVents.HAZARD_ID))
		var key: String = MissionEntry.hazard_key(entry.hazard)
		assert_str(tr(key)).is_not_equal(key)

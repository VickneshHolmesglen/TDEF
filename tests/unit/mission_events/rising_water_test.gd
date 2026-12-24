extends GdUnitTestSuite

## Rising water map hazard (map-hazards spec 2026-12-25): the rivers flood the
## cells beside them; walkers wade, fires go out, swimmers speed up.
## Uses the GGrid autoload, which the monsters read their footing from.

const RIVER_X := 6
const LANE_ROW := 5
const DRY := Vector2i(10, LANE_ROW)
const BANK := Vector2i(7, LANE_ROW)
const HILL := Vector2i(5, 2)

var _mm: MonsterManager
var _water: RisingWater
var _warned: Array[int] = []
var _risen: int = 0
var _receded: int = 0
var _doused: Array[Vector2] = []


func before_test() -> void:
	var config := GridConfig.new()
	config.cols = 16
	config.rows = 10
	config.cell_size = 64.0
	for x: int in config.cols:
		for y: int in config.rows:
			config.cells[Vector2i(x, y)] = Grid.CellType.PATH if y == LANE_ROW else Grid.CellType.PLACEABLE
	for y: int in config.rows:
		config.water[Vector2i(RIVER_X, y)] = true
	config.heights[HILL] = 1
	GGrid.initialize(config)
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = GGrid
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_water = RisingWater.new()
	_water.monster_manager = _mm
	add_child(_water)
	_water.set_process(false)
	_water.set_seed(7)
	_warned.clear()
	_doused.clear()
	_risen = 0
	_receded = 0
	GEventBus.flood_warned.connect(_on_warned)
	GEventBus.flood_risen.connect(_on_risen)
	GEventBus.flood_receded.connect(_on_receded)
	GEventBus.flood_doused.connect(_on_doused)


func after_test() -> void:
	if is_instance_valid(_water):
		_water.free()
	GEventBus.flood_warned.disconnect(_on_warned)
	GEventBus.flood_risen.disconnect(_on_risen)
	GEventBus.flood_receded.disconnect(_on_receded)
	GEventBus.flood_doused.disconnect(_on_doused)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm.free()
	GGrid.initialize(GridConfig.new())


func _on_warned(cells: Array[Vector2i], _seconds: float) -> void:
	_warned.append(cells.size())


func _on_risen(_seconds: float) -> void:
	_risen += 1


func _on_receded() -> void:
	_receded += 1


func _on_doused(at: Vector2) -> void:
	_doused.append(at)


func _spawn(id: String, cell: Vector2i) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	var lane: Array[Vector2i] = []
	for x: int in 16:
		lane.append(Vector2i(x, LANE_ROW))
	var entity: MonsterEntity = _mm.spawn_on_route(res.monster_id, lane, 1, 1)
	entity.path_anchor = GGrid.cell_to_world(cell)
	entity.global_position = entity.path_anchor
	return entity


func _flood() -> void:
	_water.start()
	_water.tick(_water.water.warning_seconds)


func test_flood_covers_the_river_and_the_ground_beside_it() -> void:
	var cells: Array[Vector2i] = RisingWater.cells_to_flood(GGrid, RisingWater.find_rivers(GGrid)[0])
	assert_array(cells).contains([Vector2i(RIVER_X, 0), Vector2i(5, LANE_ROW), BANK])
	assert_array(cells).not_contains([HILL, DRY, Vector2i(8, LANE_ROW)])
	assert_int(cells.size()).is_equal(3 * 10 - 1)


func test_flood_counts_only_after_the_warning_and_ends_dry() -> void:
	_water.start()
	assert_int(_warned.size()).is_equal(1)
	assert_bool(GGrid.is_wading(BANK)).is_false()
	_water.tick(_water.water.warning_seconds)
	assert_int(_risen).is_equal(1)
	assert_bool(GGrid.is_wading(BANK)).is_true()
	assert_bool(GGrid.is_water(BANK)).is_false()  # building rules don't change
	_water.tick(_water.water.flood_seconds)
	assert_int(_receded).is_equal(1)
	assert_bool(GGrid.is_wading(BANK)).is_false()
	assert_bool(GGrid.is_wading(Vector2i(RIVER_X, 0))).is_true()  # the river stays
	assert_int(_water.get_state()).is_equal(RisingWater.State.WAITING)


func test_flood_slows_walkers_speeds_swimmers_and_spares_flyers() -> void:
	var tuning: TerrainTuning = TerrainTuning.load_default()
	var walker: MonsterEntity = _spawn("goblin_runner", BANK)
	var swimmer: MonsterEntity = _spawn("bog_lurker_elite", BANK)
	var flyer: MonsterEntity = _spawn("ashwing_moth", BANK)
	var dry: Array[float] = []
	for e: MonsterEntity in [walker, swimmer, flyer]:
		dry.append(_mm._effective_speed(e))
	_flood()
	assert_float(_mm._effective_speed(walker)).is_equal_approx(dry[0] * tuning.water_monster_speed_mult, 0.001)
	assert_float(_mm._effective_speed(swimmer)).is_equal_approx(dry[1] * tuning.flood_swimmer_speed_mult, 0.001)
	assert_float(_mm._effective_speed(flyer)).is_equal_approx(dry[2], 0.001)


func test_swimmer_still_slows_at_a_ford_without_a_flood() -> void:
	var swimmer: MonsterEntity = _spawn("bog_lurker_elite", DRY)
	var dry: float = _mm._effective_speed(swimmer)
	swimmer.path_anchor = GGrid.cell_to_world(Vector2i(RIVER_X, LANE_ROW))
	assert_float(_mm._effective_speed(swimmer)).is_equal_approx(
			dry * TerrainTuning.load_default().water_monster_speed_mult, 0.001)


func test_flood_puts_out_burns_but_not_poison_and_puffs_once() -> void:
	var wet: MonsterEntity = _spawn("goblin_runner", BANK)
	var dry: MonsterEntity = _spawn("goblin_runner", DRY)
	_mm.apply_dot(wet.entity_id, "poison", 0.1, 3.0)
	for e: MonsterEntity in [wet, dry]:
		_mm.apply_dot(e.entity_id, "burn", 0.1, 3.0)
	_flood()
	_water.tick(0.1)
	assert_int(wet.active_status_effects.size()).is_equal(1)
	assert_str(wet.active_status_effects[0].effect_type).is_equal("poison")
	assert_int(dry.active_status_effects.size()).is_equal(1)
	_mm.apply_dot(wet.entity_id, "burn", 0.1, 3.0)
	_water.tick(0.1)
	assert_int(wet.active_status_effects.size()).is_equal(1)
	assert_array(_doused).contains_exactly([wet.global_position])


func test_flood_waits_for_hazard_map_wave_two_and_monsters() -> void:
	_water._on_wave_started(2, 9, 1.0)
	assert_int(_water.get_state()).is_equal(RisingWater.State.IDLE)
	_water.hazard_enabled = true
	_water._on_wave_started(1, 9, 1.0)
	assert_int(_water.get_state()).is_equal(RisingWater.State.IDLE)
	_water._on_wave_started(2, 9, 1.0)
	_water.tick(_water.water.first_delay)
	assert_int(_water.get_state()).is_equal(RisingWater.State.WAITING)  # nobody to flood yet
	_spawn("goblin_runner", DRY)
	_water.tick(RisingWater.RETRY_SECONDS)
	assert_int(_water.get_state()).is_equal(RisingWater.State.WARNING)


func test_flood_withdraws_when_the_wave_ends_or_the_mission_closes() -> void:
	_flood()
	_water._on_wave_completed(2, 0, false)
	assert_bool(GGrid.is_flooded(BANK)).is_false()
	assert_int(_receded).is_equal(1)
	_flood()
	_water.free()
	assert_bool(GGrid.is_flooded(BANK)).is_false()


func test_only_one_of_two_rivers_rises_at_a_time() -> void:
	var config := GridConfig.new()
	for y: int in 12:
		for x: int in 16:
			config.cells[Vector2i(x, y)] = Grid.CellType.PLACEABLE
		config.water[Vector2i(3 + y % 2, y)] = true  # winds, still one river
		config.water[Vector2i(12, y)] = true
	GGrid.initialize(config)
	assert_int(RisingWater.find_rivers(GGrid).size()).is_equal(2)
	var seen: Dictionary[bool, bool] = {}
	for _i: int in 12:
		_flood()
		var west: bool = GGrid.is_flooded(Vector2i(2, 0))
		assert_bool(GGrid.is_flooded(Vector2i(11, 0))).is_equal(not west)
		seen[west] = true
		_water.cancel()
	assert_int(seen.size()).is_equal(2)  # either one can be next


func test_flood_needs_a_river() -> void:
	GGrid.initialize(GridConfig.new())
	assert_bool(_water.start()).is_false()
	assert_int(_warned.size()).is_equal(0)


func test_flood_visual_field_reaches_exactly_the_flooded_cells() -> void:
	var rivers: Array[Vector2i] = [Vector2i(2, 2)]
	var image: Image = RisingWaterVisual.spread_image(rivers, Rect2i(0, 0, 5, 5))
	var per: int = RisingWaterVisual.TEXELS_PER_CELL
	for y: int in image.get_height():
		for x: int in image.get_width():
			var cell := Vector2i(x / per, y / per)
			var off: Vector2i = (cell - Vector2i(2, 2)).abs()
			var drawn: bool = image.get_pixel(x, y).r * RisingWaterVisual.FAR_CELLS < 1.0
			if maxi(off.x, off.y) > 1:
				assert_bool(drawn).is_false()
			elif mini(off.x, off.y) == 0:  # corner cells are only rounded off
				assert_bool(drawn).is_true()


func test_flood_visual_rises_withdraws_and_frees_itself() -> void:
	var fx := RisingWaterVisual.new()
	add_child(fx)
	fx.set_process(false)
	fx.setup(RisingWater.cells_to_flood(GGrid, RisingWater.find_rivers(GGrid)[0]), GGrid, Callable())
	fx.warn(2.0)
	fx._process(2.0)
	assert_float(fx.get_level()).is_between(0.5, 0.95)  # short of the line
	fx.rise()
	fx._process(1.0)
	assert_float(fx.get_level()).is_greater_equal(1.0)
	fx.recede()
	fx._process(3.0)
	assert_bool(fx.is_queued_for_deletion()).is_true()


func test_flood_hazard_is_named_on_mission_select() -> void:
	var entry := load("res://assets/data/missions/entries/the_mirefen_entry.tres") as MissionEntry
	assert_str(String(entry.hazard)).is_equal(String(RisingWater.HAZARD_ID))
	var key: String = MissionEntry.hazard_key(entry.hazard)
	assert_str(tr(key)).is_not_equal(key)
	assert_str(tr("HUD_TOAST_FLOOD_WARNED")).is_not_equal("HUD_TOAST_FLOOD_WARNED")

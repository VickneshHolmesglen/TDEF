extends GdUnitTestSuite

## Rings round wading bodies (2026-12-30): WadingRipples follows whoever stands in
## a river or a flood, monsters and friends alike.

const PROFILE_PATH := "res://assets/data/hd2d/the_gap_scenery.tres"
const STEP: float = 1.0 / 60.0
const CELL: float = 64.0
## Columns 8 to 12 of the test map are a river.
const IN_RIVER := Vector2(10.5 * CELL, 5.5 * CELL)
const ON_LAND := Vector2(3.5 * CELL, 5.5 * CELL)

var _ripples: WadingRipples
var _monsters: Array[MonsterEntity] = []
var _friends: Array[Vector2] = []


func before_test() -> void:
	var cfg := GridConfig.new()
	cfg.cols = 20
	cfg.rows = 10
	cfg.cell_size = CELL
	for row: int in cfg.rows:
		for col: int in cfg.cols:
			cfg.cells[Vector2i(col, row)] = Grid.CellType.PATH
	cfg.cells[Vector2i(0, 5)] = Grid.CellType.SPAWN
	cfg.cells[Vector2i(19, 5)] = Grid.CellType.GOAL
	for row: int in cfg.rows:
		for col: int in range(8, 13):
			cfg.water[Vector2i(col, row)] = true
	GGrid.initialize(cfg)
	var scenery: Hd2dScenery = auto_free(Hd2dScenery.new())
	scenery.profile = load(PROFILE_PATH) as Hd2dSceneryProfile
	scenery.set_terrain(TerrainSurface.from_config(cfg, TerrainTuning.load_default()))
	add_child(scenery)
	_monsters = []
	_friends = []
	_ripples = WadingRipples.new()
	_ripples.setup(scenery, func() -> Array[MonsterEntity]: return _monsters,
			func() -> Array[Vector2]: return _friends)
	_ripples.set_process(false)


func after_test() -> void:
	var dry: Array[Vector2i] = []
	GGrid.set_flooded_cells(dry)


func _monster(id: int, at: Vector2) -> MonsterEntity:
	var entity: MonsterEntity = auto_free(MonsterEntity.new())
	entity.entity_id = id
	entity.resource = MonsterResource.new()
	entity.position = at
	add_child(entity)
	_monsters.append(entity)
	return entity


func _wait(seconds: float) -> void:
	for i: int in roundi(seconds / STEP):
		_ripples._process(STEP)


func test_a_wading_monster_leaves_a_row_of_rings_that_fade_on_land() -> void:
	var entity: MonsterEntity = _monster(1, IN_RIVER - Vector2(CELL, 0.0))
	for i: int in 60:
		entity.position.x += CELL * STEP
		_ripples._process(STEP)
	assert_int(_ripples.get_ring_count()).is_greater_equal(4)
	assert_int(_ripples.multimesh.visible_instance_count).is_equal(_ripples.get_ring_count())
	entity.position = ON_LAND
	_wait(WadingRipples.RING_SECONDS + 0.1)
	assert_int(_ripples.get_ring_count()).is_equal(0)


func test_a_body_that_stands_still_sends_out_a_faint_ring_now_and_then() -> void:
	_friends = [IN_RIVER]
	_ripples._process(STEP)
	assert_int(_ripples.get_ring_count()).is_equal(1)  # the step in
	_wait(WadingRipples.CALM_SECONDS + 0.1)
	assert_int(_ripples.get_ring_count()).is_equal(2)
	assert_float(_ripples._rings[1]["strength"]).is_less(_ripples._rings[0]["strength"])


func test_no_rings_on_land_or_from_those_whose_feet_are_not_in_the_water() -> void:
	_monster(1, ON_LAND)
	_monster(2, IN_RIVER).resource.movement_type = &"flying"
	_monster(3, IN_RIVER).burrowed = true
	_monster(4, IN_RIVER).stealth_hidden = true
	_friends = [ON_LAND, Vector2.INF]
	_wait(0.5)
	assert_int(_ripples.get_ring_count()).is_equal(0)


func test_rings_lie_on_the_river_and_on_the_flood() -> void:
	_friends = [IN_RIVER]
	_ripples._process(STEP)
	var river: float = _ripples._scenery.get_terrain().water_level()
	assert_float(_ripples._water_height(IN_RIVER)).is_equal(river)
	var flood: Array[Vector2i] = [GGrid.world_to_cell(ON_LAND)]
	GGrid.set_flooded_cells(flood)
	assert_float(_ripples._water_height(ON_LAND)).is_equal(RisingWaterVisual.SHEET_HEIGHT)


func test_rings_in_a_flood_stay_off_the_dry_road() -> void:
	var flood: Array[Vector2i] = [GGrid.world_to_cell(ON_LAND)]
	GGrid.set_flooded_cells(flood)
	_friends = [ON_LAND, ON_LAND + Vector2(CELL * 0.25, 0.0)]
	_ripples._process(STEP)
	assert_float(_ripples._rings[0]["reach"]).is_equal_approx(CELL * 0.5 - WadingRipples.FLOOD_EDGE_PX, 0.01)
	assert_float(_ripples._rings[1]["reach"]).is_equal_approx(CELL * 0.25 - WadingRipples.FLOOD_EDGE_PX, 0.01)


func test_a_big_crowd_stays_within_the_cap() -> void:
	for i: int in WadingRipples.MAX_RINGS + 20:
		_monster(i, IN_RIVER)
	_wait(0.1)
	assert_int(_ripples.get_ring_count()).is_equal(WadingRipples.MAX_RINGS)


func test_a_new_map_starts_clean() -> void:
	_friends = [IN_RIVER]
	_ripples._process(STEP)
	_ripples.reset()
	assert_int(_ripples.get_ring_count()).is_equal(0)
	assert_int(_ripples.multimesh.visible_instance_count).is_equal(0)


func test_a_monster_freed_while_listed_does_not_stop_the_others() -> void:
	var gone := MonsterEntity.new()
	_monsters.append(gone)
	_monster(2, IN_RIVER)
	gone.free()
	_ripples._process(STEP)
	assert_int(_ripples.get_ring_count()).is_equal(1)

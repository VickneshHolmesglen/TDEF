extends GdUnitTestSuite

## Dust behind running monsters (2026-12-29): MonsterDustTrails goes by the
## ground really covered, not by the monster's kind.

const PROFILE_PATH := "res://assets/data/hd2d/the_gap_scenery.tres"
const STEP: float = 1.0 / 60.0

var _trails: MonsterDustTrails
var _monsters: Array[MonsterEntity] = []


func before_test() -> void:
	var cfg := GridConfig.new()
	cfg.cols = 20
	cfg.rows = 10
	cfg.cell_size = 64.0
	for row: int in cfg.rows:
		for col: int in cfg.cols:
			cfg.cells[Vector2i(col, row)] = Grid.CellType.PATH
	cfg.cells[Vector2i(0, 5)] = Grid.CellType.SPAWN
	cfg.cells[Vector2i(19, 5)] = Grid.CellType.GOAL
	for row: int in cfg.rows:
		cfg.water[Vector2i(12, row)] = true
	GGrid.initialize(cfg)
	var scenery: Hd2dScenery = auto_free(Hd2dScenery.new())
	scenery.profile = load(PROFILE_PATH) as Hd2dSceneryProfile
	add_child(scenery)
	_monsters = []
	_trails = MonsterDustTrails.new()
	_trails.setup(scenery, func() -> Array[MonsterEntity]: return _monsters)
	_trails.set_process(false)


func after_test() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)


func _monster(id: int = 1) -> MonsterEntity:
	var entity: MonsterEntity = auto_free(MonsterEntity.new())
	entity.entity_id = id
	entity.resource = MonsterResource.new()
	entity.position = Vector2(100.0, 300.0 + id)
	add_child(entity)
	_monsters.append(entity)
	return entity


## Moves every monster right for half a second.
func _run(cells_per_second: float) -> void:
	for i: int in 30:
		for entity: MonsterEntity in _monsters:
			entity.position.x += cells_per_second * 64.0 * STEP
		_trails._process(STEP)


func test_a_runner_leaves_clouds_that_fade_when_it_stops() -> void:
	_monster()
	_run(2.0)
	assert_int(_trails.get_puff_count()).is_greater_equal(2)
	assert_int(_trails.multimesh.visible_instance_count).is_equal(_trails.get_puff_count())
	_run(0.0)
	_run(0.0)
	assert_int(_trails.get_puff_count()).is_equal(0)


func test_a_walker_raises_no_dust_until_it_is_hasted() -> void:
	_monster()
	_run(1.0)
	assert_int(_trails.get_puff_count()).is_equal(0)
	_run(1.6)
	assert_int(_trails.get_puff_count()).is_greater(0)


func test_no_dust_from_flyers_burrowers_hidden_monsters_or_in_water() -> void:
	_monster(1).resource.movement_type = &"flying"
	_monster(2).burrowed = true
	_monster(3).stealth_hidden = true
	_monster(4).position.x = 12.0 * 64.0 + 1.0
	for i: int in 25:  # stays inside the one column of water
		for entity: MonsterEntity in _monsters:
			entity.position.x += 2.4
		_trails._process(STEP)
	assert_int(_trails.get_puff_count()).is_equal(0)


func test_a_blink_leaves_no_cloud() -> void:
	var entity: MonsterEntity = _monster()
	_trails._process(STEP)
	entity.position.x += 200.0
	_trails._process(STEP)
	assert_int(_trails.get_puff_count()).is_equal(0)


func test_a_big_crowd_stays_within_the_cap() -> void:
	for i: int in 120:
		_monster(i)
	_run(3.0)
	assert_int(_trails.get_puff_count()).is_equal(MonsterDustTrails.MAX_PUFFS)


func test_reduce_motion_shows_no_dust() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	_monster()
	_run(2.0)
	assert_int(_trails.get_puff_count()).is_equal(0)


func test_a_new_map_starts_clean() -> void:
	_monster()
	_run(2.0)
	_trails.reset()
	assert_int(_trails.get_puff_count()).is_equal(0)
	assert_int(_trails.multimesh.visible_instance_count).is_equal(0)


func test_no_dust_in_the_rain() -> void:
	_trails._scenery.profile = _trails._scenery.profile.duplicate()
	_trails._scenery.profile.weather = "rain"
	_monster()
	_run(2.0)
	assert_int(_trails.get_puff_count()).is_equal(0)


func test_a_monster_freed_while_listed_does_not_stop_the_others() -> void:
	var gone := MonsterEntity.new()
	_monsters.append(gone)
	_monster(2)
	gone.free()
	for i: int in 30:
		_monsters[1].position.x += 2.0 * 64.0 * STEP
		_trails._process(STEP)
	assert_int(_trails.get_puff_count()).is_greater(0)

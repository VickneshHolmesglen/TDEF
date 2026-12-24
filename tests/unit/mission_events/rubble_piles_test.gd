extends GdUnitTestSuite

## Rubble piles (rubble-piles spec 2026-12-25): where they lie, how they block
## building, how blows and bombs clear them, and the cheap foundation left.

const LANE_ROW: int = 5
const PILE := Vector2i(6, 4)

var _grid: Grid
var _piles: RubblePiles
var _numbers: RubbleResource
var _spy: EventBusSpy


func before_test() -> void:
	_numbers = load(RubblePiles.RUBBLE_PATH)
	_grid = Grid.new()
	add_child(_grid)
	_grid.initialize(_config())
	_piles = RubblePiles.new()
	_piles.grid = _grid
	add_child(_piles)
	_spy = EventBusSpy.new()
	for bus_signal: Signal in [GEventBus.rubble_placed, GEventBus.rubble_struck, GEventBus.rubble_cleared,
			GEventBus.hero_rubble_target_changed]:
		_spy.watch(bus_signal)


func after_test() -> void:
	_spy.disconnect_all()
	_piles.free()
	_grid.free()


## A 16x12 field; the lane runs along LANE_ROW with a hook up column 10.
func _config() -> GridConfig:
	var config := GridConfig.new()
	config.cols = 16
	config.rows = 12
	for row: int in 12:
		for col: int in 16:
			config.cells[Vector2i(col, row)] = Grid.CellType.PLACEABLE
	for col: int in range(1, 15):
		config.cells[Vector2i(col, LANE_ROW)] = Grid.CellType.PATH
	for row: int in range(2, LANE_ROW):
		config.cells[Vector2i(10, row)] = Grid.CellType.PATH
	config.cells[Vector2i(0, LANE_ROW)] = Grid.CellType.SPAWN
	config.cells[Vector2i(15, LANE_ROW)] = Grid.CellType.GOAL
	config.water[Vector2i(4, 4)] = true
	config.heights[Vector2i(5, 4)] = 1
	return config


## One pile on PILE, whatever the layout would pick.
func _lay_one() -> void:
	_piles.place(0)
	_piles._blows_left[PILE] = _numbers.blows
	_grid.set_rubble_cells([PILE])


func test_rubble_lies_beside_the_lane_apart_and_clear_of_the_gates() -> void:
	var cells: Array[Vector2i] = RubblePiles.pick_cells(_grid, 3, _numbers)
	assert_int(cells.size()).is_equal(3)
	for cell: Vector2i in cells:
		assert_bool(_grid.is_placeable(cell)).is_true()
		assert_int(_grid.get_height_level(cell)).is_equal(0)
		assert_bool(RubblePiles.SIDES.any(func(side: Vector2i) -> bool:
			return _grid.get_cell_type(cell + side) == Grid.CellType.PATH)).is_true()
		for gate: Vector2i in [Vector2i(0, LANE_ROW), Vector2i(15, LANE_ROW)]:
			assert_float(Vector2(cell).distance_to(gate)).is_greater_equal(_numbers.gate_margin_cells)
		for other: Vector2i in cells:
			if other != cell:
				assert_float(Vector2(cell).distance_to(other)).is_greater_equal(_numbers.spacing_cells)


func test_rubble_takes_the_corner_with_the_most_lane_first_and_repeats_on_retry() -> void:
	var cells: Array[Vector2i] = RubblePiles.pick_cells(_grid, 3, _numbers)
	assert_array([Vector2i(9, 4), Vector2i(11, 4)]).contains([cells[0]])
	assert_array(RubblePiles.pick_cells(_grid, 3, _numbers)).is_equal(cells)


func test_rubble_blocks_building_until_cleared_even_while_the_grid_is_locked() -> void:
	_lay_one()
	var center: Vector2 = _grid.cell_to_world(PILE)
	assert_bool(_grid.is_placeable(PILE)).is_false()
	assert_bool(_grid.is_square_placeable(center + Vector2(20.0, 0.0), Vector2i.ONE)).is_false()
	assert_bool(_grid.get_walkable_cell_map().has(PILE)).is_true()  # paths don't notice
	_grid._state = Grid.GridState.ACTIVE_READONLY
	for i: int in _numbers.blows - 1:
		assert_bool(_piles.strike(PILE)).is_false()
	assert_int(_spy.count("rubble_struck")).is_equal(_numbers.blows - 1)
	assert_bool(_grid.is_rubble(PILE)).is_true()
	assert_bool(_piles.strike(PILE)).is_true()
	assert_int(_spy.count("rubble_cleared")).is_equal(1)
	assert_bool(_grid.is_placeable(PILE)).is_true()
	assert_bool(_grid.is_on_old_foundation(center, Vector2i.ONE)).is_true()
	assert_bool(_grid.is_on_old_foundation(center + Vector2(40.0, 0.0), Vector2i.ONE)).is_false()
	assert_bool(_piles.strike(PILE)).is_false()
	assert_int(_spy.count("rubble_cleared")).is_equal(1)


func test_rubble_reach_is_an_arms_length_and_the_nearest_pile_wins() -> void:
	_lay_one()
	var other: Vector2i = PILE + Vector2i(2, 0)
	_piles._blows_left[other] = _numbers.blows
	var center: Vector2 = _grid.cell_to_world(PILE)
	assert_that(_piles.nearest(center + Vector2(70.0, 0.0))).is_equal(other)
	assert_that(_piles.nearest(center + Vector2(60.0, 0.0))).is_equal(PILE)
	assert_that(_piles.nearest(center - Vector2(90.0, 0.0))).is_equal(RubblePiles.NO_CELL)


func test_rubble_bomb_clears_a_pile_in_its_blast_only() -> void:
	_lay_one()
	var center: Vector2 = _grid.cell_to_world(PILE)
	GEventBus.hero_bomb_exploded.emit(center + Vector2(200.0, 0.0), 120.0, 0)
	assert_array(_piles.get_cells()).is_equal([PILE])
	GEventBus.hero_bomb_exploded.emit(center + Vector2(100.0, 0.0), 120.0, 0)
	assert_array(_piles.get_cells()).is_empty()
	assert_bool(_grid.is_on_old_foundation(center, Vector2i.ONE)).is_true()


func test_rubble_a_new_mission_buries_the_foundations_again() -> void:
	_lay_one()
	_grid.uncover_foundation(PILE)
	_piles.place(2)
	assert_bool(_grid.is_on_old_foundation(_grid.cell_to_world(PILE), Vector2i.ONE)).is_false()
	assert_int(_piles.get_cells().size()).is_equal(2)
	_piles.place(0)
	assert_array(_piles.get_cells()).is_empty()
	for row: int in 12:
		for col: int in 16:
			assert_bool(_grid.is_rubble(Vector2i(col, row))).is_false()


func test_rubble_foundation_price_stacks_with_the_hill_price() -> void:
	assert_int(TowerSystem.terrain_cost(100, 0, true)).is_equal(70)
	assert_int(TowerSystem.terrain_cost(30, 0, true)).is_equal(21)
	assert_int(TowerSystem.terrain_cost(100, 1, true)).is_equal(88)
	assert_int(TowerSystem.terrain_cost(100, 1)).is_equal(125)


func test_rubble_is_hammered_with_the_repair_key_after_damaged_towers() -> void:
	_lay_one()
	var hero := Hero.new()
	add_child(hero)
	hero.set_process(false)
	hero.set_physics_process(false)
	hero.apply_placeholder_base_stats()
	hero._phase = Hero.HeroPhase.COMBAT
	hero.global_position = _grid.cell_to_world(PILE) + Vector2(50.0, 0.0)
	var towers := TowerSystem.new()
	towers._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	var tower := TowerMissionState.new()
	tower.tower_id = 1
	tower.world_position = hero.global_position + Vector2(50.0, 0.0)
	tower.foundation = FoundationComponent.new()
	tower.max_hp = 100.0
	tower.current_hp = 99.0
	towers.placed_towers[1] = tower
	var repair := HeroRepair.new()
	repair.hero = hero
	repair.tower_system = towers
	repair.rubble = _piles
	add_child(repair)
	repair.set_physics_process(false)
	var blow: float = HeroTuning.load_default().repair_blow_s
	repair.tick(blow, true)  # mends the tower first
	assert_that(repair.get_rubble_target()).is_equal(RubblePiles.NO_CELL)
	assert_float(tower.current_hp).is_equal(100.0)
	repair.tick(0.01, false)
	assert_that(repair.get_rubble_target()).is_equal(PILE)  # the hint shows before the key is held
	assert_int(_spy.count("rubble_struck")).is_equal(0)
	towers._current_phase = TowerSystem.Phase.INTERMISSION
	repair.tick(blow, true)
	assert_that(repair.get_rubble_target()).is_equal(RubblePiles.NO_CELL)  # only while a wave runs
	towers._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	for i: int in _numbers.blows:
		assert_bool(_grid.is_rubble(PILE)).is_true()
		repair.tick(blow, true)
	assert_bool(_grid.is_rubble(PILE)).is_false()
	repair.tick(blow, true)
	assert_bool(hero.is_repairing()).is_false()
	repair.free()
	towers.free()
	hero.free()


func test_rubble_maps_have_room_for_every_pile_on_generated_layouts() -> void:
	for mission_id: String in ["the_narrows", "the_broodwarrens", "the_duskwood", "the_coilmarsh", "the_shardplain"]:
		var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
		assert_int(entry.rubble_piles).is_equal(3)
		var total: int = 0
		for seed_value: int in 12:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 1
			var config: GridConfig = MapGenerator.generate(entry.grid_config.cols, entry.grid_config.rows,
					entry.grid_config.cell_size, rng, entry.spawn_count, entry.path_winding, entry.terrain_profile,
					entry.lane_fork)
			_grid.initialize(config)
			var found: int = RubblePiles.pick_cells(_grid, 3, _numbers).size()
			total += found
			assert_int(found) \
					.override_failure_message("%s seed %d" % [mission_id, seed_value + 1]).is_greater_equal(2)
		# Three nearly always; a cramped layout may only fit two.
		assert_int(total).override_failure_message("%s: %d of 36" % [mission_id, total]).is_greater_equal(33)


func test_rubble_texts_are_translated() -> void:
	for key: String in ["MISSION_RUBBLE_PILES", "HUD_TOAST_RUBBLE_PLACED", "RUBBLE_HINT", "RUBBLE_CLEARED"]:
		assert_str(tr(key)).is_not_equal(key)


func test_rubble_visual_shows_the_hint_and_leaves_a_foundation() -> void:
	var fx := RubblePileVisual.new()
	add_child(fx)
	fx.setup(Vector2(100.0, 100.0), Callable())
	fx.show_hint(true)
	assert_bool(fx.is_hint_shown()).is_true()
	fx.strike(3, 10)
	fx.clear()
	assert_bool(fx.is_hint_shown()).is_false()
	fx.show_hint(true)
	assert_bool(fx.is_hint_shown()).is_false()
	for i: int in 12:
		fx._process(0.1)
	assert_bool(fx.is_processing()).is_false()
	fx.free()

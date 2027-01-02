extends GdUnitTestSuite

## The hero strolling the Sanctuary town (TownHeroWalker, 2026-12-01): which
## cells the figure may stand on, lane-first routes, and the dressed model.

const CELL := 40.0

var _scenery: Hd2dScenery
var _walker: TownHeroWalker


func before_test() -> void:
	GInventory.reset_to_defaults()
	_scenery = Hd2dScenery.new()
	add_child(_scenery)
	_walker = TownHeroWalker.new()
	add_child(_walker)


func after_test() -> void:
	_walker.free()
	_scenery.free()
	GInventory.reset_to_defaults()


## 7 x 5 grid, BLOCKED border, grass inside, and a U-shaped lane:
## down column 1, along row 3, up column 5.
func _u_lane_cells() -> Dictionary:
	var cells: Dictionary = {}
	for y in 5:
		for x in 7:
			var border: bool = x == 0 or y == 0 or x == 6 or y == 4
			cells[Vector2i(x, y)] = Grid.CellType.BLOCKED if border else Grid.CellType.PLACEABLE
	for c: Vector2i in [Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3),
			Vector2i(4, 3), Vector2i(5, 3), Vector2i(5, 2), Vector2i(5, 1)]:
		cells[c] = Grid.CellType.PATH
	return cells


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).floor())


func test_walkable_cells_cost_lanes_one_and_grass_more_and_skip_the_border() -> void:
	var walkable: Dictionary[Vector2i, float] = TownHeroWalker.walkable_cells(_u_lane_cells(), CELL, [])
	assert_float(walkable[Vector2i(1, 3)]).is_equal(1.0)
	assert_float(walkable[Vector2i(3, 1)]).is_equal(TownHeroWalker.GRASS_COST)
	assert_bool(walkable.has(Vector2i(0, 0))).is_false()


func test_walkable_cells_drop_cells_whose_figure_overlaps_a_blocker() -> void:
	# Building art just above the centre of cell (3,3): the figure there rises into it.
	var feet: Vector2 = TownHeroWalker.cell_center(Vector2i(3, 3), CELL)
	var art := Rect2(feet + Vector2(-10.0, -30.0), Vector2(20.0, 10.0))
	var walkable: Dictionary[Vector2i, float] = TownHeroWalker.walkable_cells(_u_lane_cells(), CELL, [art])
	assert_bool(walkable.has(Vector2i(3, 3))).is_false()
	assert_bool(walkable.has(Vector2i(1, 3))).is_true()


func test_route_keeps_to_the_lane_over_a_shorter_grass_line() -> void:
	var walkable: Dictionary[Vector2i, float] = TownHeroWalker.walkable_cells(_u_lane_cells(), CELL, [])
	var route: Array[Vector2] = TownHeroWalker.find_route(walkable, Vector2i(1, 1), Vector2i(5, 1), CELL)
	assert_int(route.size()).is_equal(8)  # down, across row 3, up: all lane
	for p: Vector2 in route:
		assert_float(walkable[_cell_of(p)]).is_equal(1.0)
	assert_vector(route[-1]).is_equal(TownHeroWalker.cell_center(Vector2i(5, 1), CELL))


func test_route_detours_over_grass_round_a_blocked_lane_cell() -> void:
	var feet: Vector2 = TownHeroWalker.cell_center(Vector2i(3, 3), CELL)
	var art := Rect2(feet + Vector2(-10.0, -30.0), Vector2(20.0, 10.0))
	var walkable: Dictionary[Vector2i, float] = TownHeroWalker.walkable_cells(_u_lane_cells(), CELL, [art])
	var route: Array[Vector2] = TownHeroWalker.find_route(walkable, Vector2i(1, 3), Vector2i(5, 3), CELL)
	assert_bool(route.is_empty()).is_false()
	for p: Vector2 in route:
		assert_bool(walkable.has(_cell_of(p))).is_true()


func test_lane_targets_list_only_reachable_lane_cells() -> void:
	var walkable: Dictionary[Vector2i, float] = TownHeroWalker.walkable_cells(_u_lane_cells(), CELL, [])
	var targets: Array[Vector2i] = TownHeroWalker.lane_targets(walkable, Vector2i(1, 1))
	assert_int(targets.size()).is_equal(9)
	for c: Vector2i in targets:
		assert_float(walkable[c]).is_equal(1.0)


func test_setup_places_the_dressed_hero_in_the_scenery_at_town_scale() -> void:
	GInventory.equip_item("helmet", GGameDataRegistry.get_item_definition(&"iron_helm"))
	_walker.setup(_scenery, _u_lane_cells(), CELL, [])
	var model: UnitModel3D = _walker.get_model()
	assert_object(model).is_not_null()
	assert_object(model.get_parent()).is_same(_scenery.get_dynamic_root())
	assert_array(model.get_attachments()).contains_exactly_in_any_order(_outfit([&"iron_helm"], ["helmet"]))
	var town_scale: float = UnitModel3D.PX_PER_METRE * CELL / TownHeroWalker.MISSION_CELL
	assert_float(model.scale.x).is_equal_approx(town_scale * UnitModel3D.MODEL_SCALE.get(Hero.MODEL_ID, 1.0), 0.001)


func test_equipping_redresses_the_town_hero() -> void:
	_walker.setup(_scenery, _u_lane_cells(), CELL, [])
	GInventory.equip_item("main_hand", GGameDataRegistry.get_item_definition(&"iron_sword"))
	assert_array(_walker.get_model().get_attachments()).contains_exactly_in_any_order(_outfit([&"iron_sword"], ["main_hand"]))


func test_the_hero_strolls_and_stays_on_walkable_cells() -> void:
	var cells: Dictionary = _u_lane_cells()
	_walker.setup(_scenery, cells, CELL, [])
	var walkable: Dictionary[Vector2i, float] = TownHeroWalker.walkable_cells(cells, CELL, [])
	var start: Vector2 = _walker.get_position_px()
	var moved: bool = false
	for i in 600:  # 10 s at 60 fps: past the longest pause
		_walker._process(1.0 / 60.0)
		moved = moved or not _walker.get_position_px().is_equal_approx(start)
		assert_bool(walkable.has(_cell_of(_walker.get_position_px()))).is_true()
	assert_bool(moved).is_true()


func test_set_blockers_recomputes_the_clear_cells() -> void:
	_walker.setup(_scenery, _u_lane_cells(), CELL, [])
	var feet: Vector2 = TownHeroWalker.cell_center(Vector2i(3, 3), CELL)
	_walker.set_blockers([Rect2(feet + Vector2(-10.0, -30.0), Vector2(20.0, 10.0))])
	assert_bool(_walker._walkable.has(Vector2i(3, 3))).is_false()


func test_nobody_walks_over_a_log_but_lanes_stay_open() -> void:
	var cells: Dictionary = {}
	for x: int in 5:
		cells[Vector2i(x, 0)] = Grid.CellType.PLACEABLE
		cells[Vector2i(x, 1)] = Grid.CellType.PATH
	# A log across two grass cells that only just touches a third, and one on the lane.
	var props: Array[Rect2] = [Rect2(50.0, 15.0, 73.0, 10.0), Rect2(10.0, 50.0, 20.0, 20.0)]
	var clear: Dictionary = TownHeroWalker.without_props(cells, 40.0, props)
	for x: int in 5:
		assert_int(clear[Vector2i(x, 0)]).is_equal(Grid.CellType.BLOCKED if x in [1, 2] else Grid.CellType.PLACEABLE)
		assert_int(clear[Vector2i(x, 1)]).is_equal(Grid.CellType.PATH)
	assert_int(cells[Vector2i(1, 0)]).is_equal(Grid.CellType.PLACEABLE)


## The smith's own outfit without the pieces of `slots`, plus `worn`.
func _outfit(worn: Array[StringName] = [], slots: Array[String] = []) -> Array[StringName]:
	var ids: Array[StringName] = worn.duplicate()
	for slot: String in Hero.MODEL_DEFAULT_GEAR:
		if not slots.has(slot):
			ids.append(Hero.MODEL_DEFAULT_GEAR[slot])
	return ids

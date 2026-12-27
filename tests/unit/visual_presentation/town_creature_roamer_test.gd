extends GdUnitTestSuite

## Menagerie creatures roaming the Sanctuary town (TownCreatureRoamer,
## 2026-12-04): which species show, the area they wander and their models.

const CELL := 40.0

var _scenery: Hd2dScenery
var _roamer: TownCreatureRoamer


func before_test() -> void:
	GMenagerie.reset_to_defaults()
	_scenery = Hd2dScenery.new()
	add_child(_scenery)
	_roamer = TownCreatureRoamer.new()
	add_child(_roamer)


func after_test() -> void:
	_roamer.free()
	_scenery.free()
	GMenagerie.reset_to_defaults()


## 12 x 9 grid, BLOCKED border, grass inside, a lane along row 4.
func _town_cells() -> Dictionary:
	var cells: Dictionary = {}
	for y in 9:
		for x in 12:
			var border: bool = x == 0 or y == 0 or x == 11 or y == 8
			cells[Vector2i(x, y)] = Grid.CellType.BLOCKED if border else Grid.CellType.PLACEABLE
	for x in range(1, 11):
		cells[Vector2i(x, 4)] = Grid.CellType.PATH
	return cells


func _add_creature(species: StringName, state: CreatureInstance.CreatureState) -> void:
	var creature := CreatureInstance.new()
	creature.creature_id = GMenagerie._creatures.size()
	creature.species = species
	creature.state = state
	GMenagerie._creatures.append(creature)


## One creature per species, with ids 0, 1, 2...
func _creatures(species: Array[StringName]) -> Array[CreatureInstance]:
	var out: Array[CreatureInstance] = []
	for s: StringName in species:
		var creature := CreatureInstance.new()
		creature.creature_id = out.size()
		creature.species = s
		out.append(creature)
	return out


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).floor())


func test_habitat_creatures_lists_only_habitat_creatures_with_a_model() -> void:
	_add_creature(&"mossback_toad", CreatureInstance.CreatureState.HABITAT)
	_add_creature(&"aurora_stag", CreatureInstance.CreatureState.RESERVE)
	_add_creature(&"duskfang_fox", CreatureInstance.CreatureState.BREEDING_PEN)
	_add_creature(&"no_such_species", CreatureInstance.CreatureState.HABITAT)
	_add_creature(&"glimmer_hare", CreatureInstance.CreatureState.HABITAT)
	var out: Array[CreatureInstance] = TownCreatureRoamer.habitat_creatures()
	assert_array(out.map(func(c: CreatureInstance) -> StringName: return c.species)).contains_exactly(
			[&"mossback_toad", &"glimmer_hare"])


func test_habitat_creatures_is_capped() -> void:
	for i in TownCreatureRoamer.MAX_ROAMERS + 2:
		_add_creature(&"glimmer_hare", CreatureInstance.CreatureState.HABITAT)
	assert_int(TownCreatureRoamer.habitat_creatures().size()).is_equal(TownCreatureRoamer.MAX_ROAMERS)


func test_roam_area_stays_within_the_radius_and_connected() -> void:
	var walkable: Dictionary[Vector2i, float] = TownHeroWalker.walkable_cells(_town_cells(), CELL, [])
	# Cut column 7 so cells right of it are no longer connected to home.
	for y in 9:
		walkable.erase(Vector2i(7, y))
	var area: Array[Vector2i] = TownCreatureRoamer.roam_area(walkable, Vector2i(5, 4), 3)
	assert_bool(area.is_empty()).is_false()
	assert_bool(area.has(Vector2i(5, 4))).is_true()
	for c: Vector2i in area:
		assert_int(absi(c.x - 5)).is_less_equal(3)
		assert_int(absi(c.y - 4)).is_less_equal(3)
		assert_int(c.x).is_less(7)


func test_setup_places_one_model_per_creature_in_the_dynamic_root() -> void:
	_roamer.setup(_scenery, _town_cells(), CELL, [], Vector2(220, 180), _creatures([&"mossback_toad", &"aurora_stag"]))
	var models: Array[UnitModel3D] = _roamer.get_models()
	assert_int(models.size()).is_equal(2)
	for model: UnitModel3D in models:
		assert_object(model.get_parent()).is_same(_scenery.get_dynamic_root())
	var town_scale: float = UnitModel3D.PX_PER_METRE * CELL / TownHeroWalker.MISSION_CELL * TownCreatureRoamer.CREATURE_SCALE
	assert_float(models[1].scale.x).is_equal_approx(town_scale, 0.001)


func test_creatures_wander_inside_their_area() -> void:
	var cells: Dictionary = _town_cells()
	_roamer.setup(_scenery, cells, CELL, [], Vector2(220, 180), _creatures([&"glimmer_hare"]))
	var walkable: Dictionary[Vector2i, float] = TownHeroWalker.walkable_cells(cells, CELL, [])
	var area: Array[Vector2i] = TownCreatureRoamer.roam_area(walkable, Vector2i(5, 4), TownCreatureRoamer.ROAM_RADIUS)
	var start: Vector2 = _roamer.get_positions_px()[0]
	var moved: bool = false
	for i in 900:  # 15 s at 60 fps: past the longest pause
		_roamer._process(1.0 / 60.0)
		var p: Vector2 = _roamer.get_positions_px()[0]
		moved = moved or not p.is_equal_approx(start)
		assert_bool(area.has(_cell_of(p))).is_true()
	assert_bool(moved).is_true()


func test_set_creatures_replaces_the_models_and_keeps_an_unchanged_list() -> void:
	_roamer.setup(_scenery, _town_cells(), CELL, [], Vector2(220, 180), _creatures([&"glimmer_hare"]))
	var first: UnitModel3D = _roamer.get_models()[0]
	_roamer.set_creatures(_creatures([&"glimmer_hare"]))
	assert_object(_roamer.get_models()[0]).is_same(first)
	_roamer.set_creatures(_creatures([&"glimmer_hare", &"duskfang_fox"]))
	assert_int(_roamer.get_models().size()).is_equal(2)
	_roamer.set_creatures(_creatures([]))
	assert_int(_roamer.get_models().size()).is_equal(0)


func test_set_blockers_moves_a_covered_creature_back_into_the_clear() -> void:
	_roamer.setup(_scenery, _town_cells(), CELL, [], Vector2(220, 180), _creatures([&"glimmer_hare"]))
	var p: Vector2 = _roamer.get_positions_px()[0]
	_roamer.set_blockers([Rect2(p - Vector2(30.0, 50.0), Vector2(60.0, 60.0))])
	var walkable: Dictionary[Vector2i, float] = _roamer._walkable
	assert_bool(walkable.has(_cell_of(_roamer.get_positions_px()[0]))).is_true()


func test_a_rehomed_creature_of_the_same_species_is_a_new_one() -> void:
	var creatures: Array[CreatureInstance] = _creatures([&"glimmer_hare"])
	_roamer.setup(_scenery, _town_cells(), CELL, [], Vector2(220, 180), creatures)
	var successor := CreatureInstance.new()
	successor.creature_id = 7
	successor.species = &"glimmer_hare"
	_roamer.set_creatures([successor])
	assert_array(_roamer.get_ids()).contains_exactly([7])


func test_an_attending_creature_stands_and_faces_the_player_then_walks_on() -> void:
	_roamer.setup(_scenery, _town_cells(), CELL, [], Vector2(220, 180), _creatures([&"duskfang_fox"]))
	_roamer._roamers[0].pause = 0.0
	for i in 10:
		_roamer._process(1.0 / 60.0)
	var stopped: Vector2 = _roamer.get_positions_px()[0]
	_roamer.attend(0, 2.0)
	for i in 110:
		_roamer._process(1.0 / 60.0)
	assert_vector(_roamer.get_positions_px()[0]).is_equal(stopped)
	# The nose (+X) points down the screen, and the nose end shows lower than the tail.
	assert_float(_roamer.figure_point(0, Vector2(1.0, 0.0)).y).is_greater(_roamer.figure_point(0, Vector2(0.0, 0.0)).y)
	for i in 900:
		_roamer._process(1.0 / 60.0)
	assert_vector(_roamer.get_positions_px()[0]).is_not_equal(stopped)


func test_a_creature_that_is_not_out_has_no_rect_or_model() -> void:
	assert_object(_roamer.get_model(3)).is_null()
	assert_that(_roamer.screen_rect(3)).is_equal(Rect2())
	_roamer.attend(3, 1.0)

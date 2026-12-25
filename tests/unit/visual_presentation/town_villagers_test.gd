extends GdUnitTestSuite

## Townsfolk of the Sanctuary (TownVillagers, 2026-12-26): how many live there,
## where they walk, and how they chat, greet the hero and cheer.

const CELL := 40.0
const DOOR := Vector2(220, 150)

var _scenery: Hd2dScenery
var _folk: TownVillagers


func before_test() -> void:
	_scenery = Hd2dScenery.new()
	add_child(_scenery)
	_folk = TownVillagers.new()
	add_child(_folk)
	_folk.set_process(false)  # stepped by hand
	_folk._rng.seed = 7


func after_test() -> void:
	_folk.free()
	_scenery.free()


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


func _setup(count: int, blockers: Array[Rect2] = [], hero: TownHeroWalker = null) -> void:
	_folk.setup(_scenery, _town_cells(), CELL, blockers, [DOOR] as Array[Vector2], hero)
	_folk.set_count(count)


func test_count_for_grows_with_building_tiers_up_to_everybody() -> void:
	assert_int(TownVillagers.count_for(7, 7)).is_equal(TownVillagers.MIN_VILLAGERS)
	assert_int(TownVillagers.count_for(9, 7)).is_equal(3)
	assert_int(TownVillagers.count_for(10, 7)).is_equal(4)
	assert_int(TownVillagers.count_for(35, 7)).is_equal(TownVillagers.VILLAGERS.size())


func test_every_villager_has_a_model() -> void:
	for id: StringName in TownVillagers.VILLAGERS:
		assert_bool(UnitModel3D.has_model(id)).override_failure_message("no model for %s" % id).is_true()


func test_set_count_adds_and_removes_and_survives_a_rebuild() -> void:
	_setup(5)
	assert_int(_folk.get_models().size()).is_equal(5)
	_folk.set_count(3)
	assert_int(_folk.get_models().size()).is_equal(3)
	_setup(3)
	assert_int(_folk.get_models().size()).is_equal(3)


func test_no_walkable_lane_shows_nobody() -> void:
	_setup(5, [Rect2(0, 0, 600, 600)] as Array[Rect2])
	assert_int(_folk.get_models().size()).is_equal(0)
	_folk._process(0.1)


func test_villagers_walk_chat_and_keep_to_clear_cells() -> void:
	_setup(6, [Rect2(200, 60, 80, 60)] as Array[Rect2])
	var start: Array[Vector2] = _folk.get_positions_px()
	var moved: bool = false
	var chats: int = 0
	for i: int in 1800:
		_folk._process(0.1)
		chats = maxi(chats, _folk.get_chat_count())
		var now: Array[Vector2] = _folk.get_positions_px()
		moved = moved or now != start
		for p: Vector2 in now:
			assert_bool(_folk._walkable.has(Vector2i((p / CELL).floor()))) \
					.override_failure_message("villager on a covered cell at %s" % p).is_true()
	assert_bool(moved).is_true()
	assert_int(chats).is_greater(0)


func test_nobody_waits_for_ever_after_a_chat_is_broken_off() -> void:
	_setup(2)
	var a: TownVillagers.Villager = _folk._folk[0]
	var b: TownVillagers.Villager = _folk._folk[1]
	a.pos = TownHeroWalker.cell_center(Vector2i(2, 4), CELL)
	b.pos = TownHeroWalker.cell_center(Vector2i(8, 4), CELL)
	assert_bool(_folk._walk_to_chat(a)).is_true()
	assert_float(b.pause).is_equal(INF)
	_folk.set_blockers([] as Array[Rect2])
	assert_object(a.partner).is_null()
	assert_object(b.partner).is_null()
	assert_float(b.pause).is_less(10.0)


func test_villager_greets_the_passing_hero_once() -> void:
	var hero := TownHeroWalker.new()
	add_child(hero)
	hero.set_process(false)
	hero.setup(_scenery, _town_cells(), CELL, [] as Array[Rect2])
	_setup(1, [] as Array[Rect2], hero)
	var v: TownVillagers.Villager = _folk._folk[0]
	v.pos = hero.get_position_px() + Vector2(30, 0)
	var before: Vector2 = v.pos
	_folk._process(0.1)
	assert_float(v.greet_left).is_greater(0.0)
	assert_vector(v.pos).is_equal(before)
	_folk._process(TownVillagers.GREET_S)
	_folk._process(0.1)
	assert_float(v.greet_left).is_less_equal(0.0)
	hero.free()


func test_cheer_makes_everybody_hop_then_carry_on() -> void:
	_setup(3)
	_folk.cheer()
	for v: TownVillagers.Villager in _folk._folk:
		assert_int(v.hops_left).is_equal(TownVillagers.CHEER_HOPS)
	for i: int in 30:
		_folk._process(0.1)
	for v: TownVillagers.Villager in _folk._folk:
		assert_int(v.hops_left).is_equal(0)

## Mission events slice 2 (2026-12-08): ambush groups. From FIRST_WAVE a wave
## start may roll an ambush (pity after PITY_MISSES misses). It is announced
## ANNOUNCE_DELAY s in at a map-edge entry whose straight run to the lane is
## clear, and WARNING_SECONDS later a pack walks edge -> lane -> gate.
extends GdUnitTestSuite

const CELL := 64.0
const COLS := 12
const ROWS := 10
## Row 5 is the lane: SPAWN at x 0, GOAL at x 11, PATH between.
const LANE_ROW := 5

var _grid: Grid
var _ambush: AmbushGroups
var _lane: Array[Vector2i] = []
var _spawns: Array = []
var _announced: Array = []
var _sprung: Array = []
var _cancelled: int = 0


class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.PLACEABLE

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(int(pos.x / 64.0), int(pos.y / 64.0))

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


func before_test() -> void:
	_grid = _make_grid({})
	_lane.clear()
	for x: int in COLS:
		_lane.append(Vector2i(x, LANE_ROW))
	_spawns.clear()
	_announced.clear()
	_sprung.clear()
	_cancelled = 0
	_ambush = AmbushGroups.new()
	_ambush.grid = _grid
	_ambush.lane_source = func() -> Array[Vector2i]: return _lane.duplicate()
	_ambush.spawn_sink = func(monster_id: StringName, route: Array[Vector2i], wave: int, tier: int, scalar: float) -> void:
		_spawns.append([monster_id, route, wave, tier, scalar])
	add_child(_ambush)
	_ambush.set_process(false)
	_ambush.set_seed(11)
	GEventBus.ambush_announced.connect(_on_announced)
	GEventBus.ambush_sprung.connect(_on_sprung)
	GEventBus.ambush_cancelled.connect(_on_cancelled)


func after_test() -> void:
	GEventBus.ambush_announced.disconnect(_on_announced)
	GEventBus.ambush_sprung.disconnect(_on_sprung)
	GEventBus.ambush_cancelled.disconnect(_on_cancelled)
	_ambush.free()
	_grid.free()


func _make_grid(heights: Dictionary[Vector2i, int]) -> Grid:
	var cfg := GridConfig.new()
	cfg.cols = COLS
	cfg.rows = ROWS
	cfg.cell_size = CELL
	var cells: Dictionary[Vector2i, int] = {}
	for x: int in COLS:
		for y: int in ROWS:
			var type: int = Grid.CellType.PLACEABLE
			if y == LANE_ROW:
				type = Grid.CellType.SPAWN if x == 0 else (Grid.CellType.GOAL if x == COLS - 1 else Grid.CellType.PATH)
			cells[Vector2i(x, y)] = type
	cfg.cells = cells
	cfg.heights = heights
	var grid := Grid.new()
	grid.initialize(cfg)
	return grid


func _on_announced(approach: PackedVector2Array, warning_seconds: float, pack_size: int) -> void:
	_announced.append([approach, warning_seconds, pack_size])


func _on_sprung(entry_position: Vector2, pack_size: int) -> void:
	_sprung.append([entry_position, pack_size])


func _on_cancelled() -> void:
	_cancelled += 1


func test_ambush_pack_size_grows_with_waves_and_caps() -> void:
	assert_int(AmbushGroups.pack_size_for_wave(3)).is_equal(3)
	assert_int(AmbushGroups.pack_size_for_wave(6)).is_equal(3)
	assert_int(AmbushGroups.pack_size_for_wave(7)).is_equal(4)
	assert_int(AmbushGroups.pack_size_for_wave(11)).is_equal(5)
	assert_int(AmbushGroups.pack_size_for_wave(40)).is_equal(AmbushGroups.PACK_MAX)


func test_ambush_plan_entry_takes_shortest_clear_run_from_map_edge() -> void:
	# Arrange: hills on row 6 everywhere but column 6, so the only 4-cell run
	# (down to the bottom edge) is from lane cell (6, 5); runs up are 5 cells.
	var heights: Dictionary[Vector2i, int] = {}
	for x: int in COLS:
		if x != 6:
			heights[Vector2i(x, LANE_ROW + 1)] = 1
	var grid: Grid = _make_grid(heights)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3

	# Act
	var plan: Dictionary = AmbushGroups.plan_entry(grid, _lane, rng)

	# Assert
	var approach: Array[Vector2i] = plan["approach"]
	assert_array(approach).is_equal([Vector2i(6, 9), Vector2i(6, 8), Vector2i(6, 7), Vector2i(6, 6), Vector2i(6, 5)])
	assert_int(plan["join_index"] as int).is_equal(6)
	grid.free()


func test_ambush_plan_entry_joins_lane_inside_band() -> void:
	var rng := RandomNumberGenerator.new()
	for s: int in 20:
		rng.seed = s
		var plan: Dictionary = AmbushGroups.plan_entry(_grid, _lane, rng)
		var join: int = plan["join_index"]
		assert_bool(join >= floori(AmbushGroups.JOIN_FROM * _lane.size()) and join <= floori(AmbushGroups.JOIN_TO * _lane.size())).is_true()
		var approach: Array[Vector2i] = plan["approach"]
		# The nearest edges (bottom, or the right side past x 8) are 4 steps out; the top is 5.
		assert_int(approach.size() - 1).is_equal(4)
		assert_bool(approach[0].y == ROWS - 1 or approach[0].x == COLS - 1).is_true()
		for end: Vector2i in [_lane[0], _lane[_lane.size() - 1]]:
			assert_int(maxi(absi(approach[0].x - end.x), absi(approach[0].y - end.y))).is_greater_equal(AmbushGroups.MIN_GAP_FROM_LANE_ENDS)
		assert_that(approach[approach.size() - 1]).is_equal(_lane[join])


func test_ambush_plan_entry_avoids_towers_and_gives_up_when_boxed_in() -> void:
	# Arrange: a tower wall on row 8 blocks the near bottom edge.
	for x: int in COLS:
		assert_int(_grid.place_tower(100 + x, Vector2i(x, 8), Vector2i(1, 1))).is_equal(OK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5

	# Act
	var plan: Dictionary = AmbushGroups.plan_entry(_grid, _lane, rng)

	# Assert: the run starts on an edge, never crosses a tower, and steps one cell at a time.
	var approach: Array[Vector2i] = plan["approach"]
	var entry: Vector2i = approach[0]
	assert_bool(entry.x == 0 or entry.y == 0 or entry.x == COLS - 1 or entry.y == ROWS - 1).is_true()
	assert_bool(entry.y != ROWS - 1).is_true()
	for i: int in approach.size():
		assert_int(_grid.get_occupant(approach[i])).is_equal(-1)
		if i > 0:
			assert_int(absi(approach[i].x - approach[i - 1].x) + absi(approach[i].y - approach[i - 1].y)).is_equal(1)
	# Towers along both sides of the lane box it in: no entry at all.
	for x: int in COLS:
		_grid.place_tower(200 + x, Vector2i(x, LANE_ROW - 1), Vector2i(1, 1))
		_grid.place_tower(300 + x, Vector2i(x, LANE_ROW + 1), Vector2i(1, 1))
	assert_bool(AmbushGroups.plan_entry(_grid, _lane, rng).is_empty()).is_true()


func test_ambush_plan_entry_steps_out_of_a_blocked_map_frame() -> void:
	# Arrange: shipped maps are framed by a BLOCKED ring; the lane runs along row 5.
	var cfg := GridConfig.new()
	cfg.cols = COLS
	cfg.rows = ROWS
	cfg.cell_size = CELL
	var cells: Dictionary[Vector2i, int] = {}
	for x: int in COLS:
		for y: int in ROWS:
			var ring: bool = x == 0 or y == 0 or x == COLS - 1 or y == ROWS - 1
			cells[Vector2i(x, y)] = Grid.CellType.PATH if y == LANE_ROW and not ring else (Grid.CellType.BLOCKED if ring else Grid.CellType.PLACEABLE)
	cfg.cells = cells
	var grid := Grid.new()
	grid.initialize(cfg)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2

	# Act
	var plan: Dictionary = AmbushGroups.plan_entry(grid, _lane, rng)

	# Assert: the run starts on the ring, then crosses open ground to the lane.
	var approach: Array[Vector2i] = plan["approach"]
	assert_int(grid.get_cell_type(approach[0])).is_equal(Grid.CellType.BLOCKED)
	for i: int in range(1, approach.size() - 1):
		assert_int(grid.get_cell_type(approach[i])).is_equal(Grid.CellType.PLACEABLE)
	assert_that(approach[approach.size() - 1]).is_equal(_lane[plan["join_index"] as int])
	grid.free()


func test_ambush_roll_never_before_first_wave_and_pity_guarantees() -> void:
	for i: int in 10:
		assert_bool(_ambush.roll(AmbushGroups.FIRST_WAVE - 1)).is_false()
	var rolled: bool = false
	for i: int in AmbushGroups.PITY_MISSES + 1:
		if _ambush.roll(AmbushGroups.FIRST_WAVE + i):
			rolled = true
			break
	assert_bool(rolled).is_true()
	assert_int(_ambush.get_state()).is_equal(AmbushGroups.State.PENDING)
	# One at a time: a second roll while one is under way does nothing.
	assert_bool(_ambush.roll(AmbushGroups.FIRST_WAVE + 5)).is_false()


func test_ambush_announces_then_spawns_pack_along_route() -> void:
	# Arrange
	_ambush.set_pack_monster(&"goblin_runner", 2, 1.5)
	_ambush.start(7)

	# Act + Assert: nothing before the announce delay.
	_ambush.tick(AmbushGroups.ANNOUNCE_DELAY - 0.1)
	assert_array(_announced).is_empty()
	_ambush.tick(0.2)
	assert_int(_announced.size()).is_equal(1)
	assert_int(_announced[0][2] as int).is_equal(4)
	assert_float(_announced[0][1] as float).is_equal(AmbushGroups.WARNING_SECONDS)
	assert_int(_ambush.get_state()).is_equal(AmbushGroups.State.WARNING)
	assert_array(_spawns).is_empty()

	_ambush.tick(AmbushGroups.WARNING_SECONDS)
	assert_int(_sprung.size()).is_equal(1)
	assert_int(_spawns.size()).is_equal(1)
	_ambush.tick(AmbushGroups.SPAWN_INTERVAL * 3.0 + 0.01)
	assert_int(_spawns.size()).is_equal(4)
	assert_int(_ambush.get_state()).is_equal(AmbushGroups.State.IDLE)

	var route: Array[Vector2i] = _spawns[0][1]
	assert_bool(route[0].y == ROWS - 1 or route[0].x == COLS - 1).is_true()  # enters on the map edge
	assert_that(route[route.size() - 1]).is_equal(_lane[_lane.size() - 1])  # ends at the gate
	assert_that(_spawns[0][0]).is_equal(&"goblin_runner")
	assert_int(_spawns[0][2] as int).is_equal(7)
	assert_int(_spawns[0][3] as int).is_equal(2)
	assert_float(_spawns[0][4] as float).is_equal(1.5 * AmbushGroups.PACK_REWARD_MULT)  # half pay
	var entry_world: Vector2 = _sprung[0][0]
	assert_that(entry_world).is_equal(_grid.cell_to_world(route[0]))


func test_ambush_waits_for_pack_monster_and_cancels_on_wave_end() -> void:
	_ambush.start(4)
	_ambush.tick(AmbushGroups.ANNOUNCE_DELAY + 2.0)
	assert_array(_announced).is_empty()  # no ground monster named yet
	_ambush.set_pack_monster(&"goblin_runner")
	_ambush.tick(1.0)
	assert_int(_announced.size()).is_equal(1)
	GEventBus.wave_completed.emit(4, 0, false)
	assert_int(_cancelled).is_equal(1)
	assert_int(_ambush.get_state()).is_equal(AmbushGroups.State.IDLE)
	_ambush.tick(AmbushGroups.WARNING_SECONDS + 5.0)
	assert_array(_spawns).is_empty()


func test_monster_manager_spawn_on_route_walks_the_given_route() -> void:
	# Arrange
	var mm := MonsterManager.new()
	add_child(mm)
	mm._grid = _StubGrid.new()
	mm._is_wave_active = true
	mm._current_wave_index = 3
	var res := MonsterResource.new()
	res.monster_id = &"runner"
	res.display_name = "Runner"
	res.base_hp = 80.0
	res.base_speed = 1.6
	res.drop_table_id = &"goblin_drops"
	mm._resource_table = {&"runner": res}
	mm.set_physics_process(false)
	var route: Array[Vector2i] = [Vector2i(6, 9), Vector2i(6, 8), Vector2i(6, 7), Vector2i(7, 7)]

	# Act
	var entity: MonsterEntity = mm.spawn_on_route(&"runner", route, 3, 1)

	# Assert
	assert_object(entity).is_not_null()
	assert_array(entity.current_path).is_equal(route)
	assert_int(entity.lifecycle_state).is_equal(MonsterEntity.State.ACTIVE)
	assert_that(entity.affix).is_equal(&"")
	assert_object(mm.spawn_on_route(&"nope", route, 3, 1)).is_null()
	assert_object(mm.spawn_on_route(&"runner", [] as Array[Vector2i], 3, 1)).is_null()
	for e: MonsterEntity in mm.active_monsters:
		e.free()
	remove_child(mm)
	mm.free()


func test_ambush_never_rolls_in_the_gap_and_returns_elsewhere() -> void:
	# Arrange: the first mission turns mission events off (user, 2026-12-08)
	_ambush._on_mission_launched("the_gap", PackedStringArray(), 1)

	# Act + Assert: even past the pity count, no ambush
	for wave: int in range(AmbushGroups.FIRST_WAVE, AmbushGroups.FIRST_WAVE + 8):
		assert_bool(_ambush.roll(wave)).is_false()
	assert_int(_ambush.get_state()).is_equal(AmbushGroups.State.IDLE)

	# Another map turns them back on
	_ambush._on_mission_launched("the_foothills", PackedStringArray(), 1)
	var rolled: bool = false
	for wave: int in range(AmbushGroups.FIRST_WAVE, AmbushGroups.FIRST_WAVE + AmbushGroups.PITY_MISSES + 1):
		rolled = rolled or _ambush.roll(wave)
	assert_bool(rolled).is_true()


func test_ambush_badge_slides_out_from_under_hud_panels_and_screen_edges() -> void:
	var screen := Rect2(0, 0, 1280, 720)
	var panels: Array[Rect2] = [Rect2(1128, 8, 144, 200), Rect2(8, 672, 144, 40)]
	var room: float = AmbushWarningVisual.BADGE_ROOM
	assert_vector(AmbushWarningVisual.clear_spot(Vector2(600, 300), panels, screen)).is_equal(Vector2(600, 300))
	assert_vector(AmbushWarningVisual.clear_spot(Vector2(1200, 60), panels, screen)).is_equal(Vector2(1128 - room, 60))
	assert_vector(AmbushWarningVisual.clear_spot(Vector2(60, 680), panels, screen)).is_equal(Vector2(152 + room, 680))
	assert_vector(AmbushWarningVisual.clear_spot(Vector2(600, -20), panels, screen)).is_equal(Vector2(600, room))

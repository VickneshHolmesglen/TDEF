## Living scenery slice 3 (2026-12-11): SceneryCritters seats rabbits and
## frogs near the map edges and water, darts them away from nearby threats,
## hides them, and pops them back up later.
extends GdUnitTestSuite


## 16x10 grid, 64 px cells, a straight lane along row 5, a pond at (12..13, 1).
class FakeGrid extends RefCounted:
	var blocked: Dictionary = {}

	func get_grid_cols() -> int:
		return 16

	func get_grid_rows() -> int:
		return 10

	func get_cell_size() -> float:
		return 64.0

	func get_cell_type(cell: Vector2i) -> int:
		if cell.y == 5:
			return Grid.CellType.PATH
		return Grid.CellType.PLACEABLE

	func is_water(cell: Vector2i) -> bool:
		return cell.y == 1 and (cell.x == 12 or cell.x == 13)

	func is_placeable(cell: Vector2i) -> bool:
		return get_cell_type(cell) == Grid.CellType.PLACEABLE and not is_water(cell) and not blocked.has(cell)

	func cell_to_world(cell: Vector2i) -> Vector2:
		return (Vector2(cell) + Vector2(0.5, 0.5)) * 64.0


var _threats := PackedVector2Array()


func _make_critters(grid: FakeGrid, rng_seed: int = 4242) -> SceneryCritters:
	var critters: SceneryCritters = auto_free(SceneryCritters.new())
	critters.set_process(false)
	critters.threat_source = func() -> PackedVector2Array: return _threats
	critters.setup(grid, rng_seed)
	return critters


func _near_pond(cell: Vector2i) -> bool:
	return absi(cell.y - 1) <= SceneryCritters.WATER_BAND_CELLS and cell.x >= 12 - SceneryCritters.WATER_BAND_CELLS and cell.x <= 13 + SceneryCritters.WATER_BAND_CELLS


func before_test() -> void:
	_threats = PackedVector2Array()


func test_scenery_critters_homes_hug_edges_or_water_and_avoid_the_lane() -> void:
	# Arrange
	var grid := FakeGrid.new()
	# Act
	var cells: Array[Vector2i] = SceneryCritters.home_candidates(grid)
	# Assert
	assert_bool(cells.is_empty()).is_false()
	for cell: Vector2i in cells:
		var edge: int = mini(mini(cell.x, cell.y), mini(15 - cell.x, 9 - cell.y))
		assert_bool(edge < SceneryCritters.EDGE_BAND_CELLS or _near_pond(cell)).is_true()
		assert_int(absi(cell.y - 5)).is_greater_equal(SceneryCritters.MIN_LANE_CELLS)
		assert_bool(grid.is_water(cell)).is_false()


func test_scenery_critters_are_spaced_and_frogs_live_by_water() -> void:
	# Arrange / Act
	var grid := FakeGrid.new()
	var critters := _make_critters(grid)
	# Assert
	assert_int(critters.critter_count()).is_between(SceneryCritters.MIN_CRITTERS, SceneryCritters.MAX_CRITTERS)
	for i: int in range(critters.critter_count()):
		assert_int(critters.critter_state(i)).is_equal(SceneryCritters.CritterState.WANDER)
		var home: Vector2i = critters.critter_home(i)
		var expected: SceneryCritters.Kind = SceneryCritters.Kind.FROG if _near_pond(home) else SceneryCritters.Kind.RABBIT
		assert_int(critters.critter_kind(i)).is_equal(expected)
		for j: int in range(i + 1, critters.critter_count()):
			var gap: float = Vector2(home).distance_to(Vector2(critters.critter_home(j)))
			assert_float(gap).is_greater_equal(SceneryCritters.HOME_SPACING_CELLS)


func test_scenery_critters_wander_near_home_while_quiet() -> void:
	# Arrange
	var grid := FakeGrid.new()
	var critters := _make_critters(grid)
	var moved: bool = false
	# Act: 12 quiet seconds.
	for _i: int in range(240):
		critters.step(0.05)
		for i: int in range(critters.critter_count()):
			var c: Dictionary = critters.critter(i)
			var home: Vector2 = grid.cell_to_world(critters.critter_home(i))
			# Assert: never strays past the wander box.
			assert_float((c["pos"] as Vector2).distance_to(home)).is_less_equal(SceneryCritters.WANDER_RADIUS * 64.0 * 1.5)
			if (c["pos"] as Vector2).distance_to(home) > 2.0:
				moved = true
	assert_bool(moved).is_true()
	for i: int in range(critters.critter_count()):
		assert_int(critters.critter_state(i)).is_equal(SceneryCritters.CritterState.WANDER)


func test_scenery_critters_near_threat_darts_them_away_and_hides_them() -> void:
	# Arrange
	var grid := FakeGrid.new()
	var critters := _make_critters(grid)
	var start: Vector2 = critters.critter(0)["pos"]
	var threat: Vector2 = start + Vector2(-50.0, 0.0)
	_threats = PackedVector2Array([threat])
	# Act
	critters.step(0.05)
	# Assert
	assert_int(critters.critter_state(0)).is_equal(SceneryCritters.CritterState.FLEEING)
	for _i: int in range(5):
		critters.step(0.1)
	var gap: float = (critters.critter(0)["pos"] as Vector2).distance_to(threat)
	assert_float(gap).is_greater(50.0 + 80.0)
	for _i: int in range(int(SceneryCritters.DART_SECONDS * 10.0)):
		critters.step(0.1)
	assert_int(critters.critter_state(0)).is_equal(SceneryCritters.CritterState.HIDDEN)
	assert_float(float(critters.critter(0)["alpha"])).is_equal(0.0)


func test_scenery_critters_far_threat_leaves_them_alone() -> void:
	# Arrange
	var grid := FakeGrid.new()
	var critters := _make_critters(grid)
	var pos: Vector2 = critters.critter(0)["pos"]
	_threats = PackedVector2Array([pos + Vector2(SceneryCritters.FLEE_RADIUS_CELLS * 64.0 + 20.0, 0.0)])
	# Act
	critters.step(0.2)
	# Assert
	assert_int(critters.critter_state(0)).is_equal(SceneryCritters.CritterState.WANDER)


func test_scenery_critters_hide_then_emerge_when_safe() -> void:
	# Arrange
	var grid := FakeGrid.new()
	var critters := _make_critters(grid)
	_threats = PackedVector2Array([critters.critter(0)["pos"]])
	critters.step(0.05)
	_threats = PackedVector2Array()
	# Act
	var waited: float = 0.0
	while critters.critter_state(0) != SceneryCritters.CritterState.EMERGING and waited < 30.0:
		critters.step(0.1)
		waited += 0.1
	# Assert
	assert_float(waited).is_between(SceneryCritters.DART_SECONDS + SceneryCritters.HIDE_MIN - 0.3, SceneryCritters.DART_SECONDS + SceneryCritters.HIDE_MAX + 0.3)
	for _i: int in range(int(SceneryCritters.EMERGE_SECONDS * 10.0) + 2):
		critters.step(0.1)
	assert_int(critters.critter_state(0)).is_equal(SceneryCritters.CritterState.WANDER)
	assert_float(float(critters.critter(0)["alpha"])).is_equal(1.0)


func test_scenery_critters_tower_on_home_sends_them_elsewhere() -> void:
	# Arrange
	var grid := FakeGrid.new()
	var critters := _make_critters(grid)
	var old_home: Vector2i = critters.critter_home(0)
	grid.blocked[old_home] = true
	# Act
	critters.step(0.05)
	# Assert
	assert_int(critters.critter_state(0)).is_equal(SceneryCritters.CritterState.FLEEING)
	for _i: int in range(int((SceneryCritters.DART_SECONDS + SceneryCritters.HIDE_MAX) * 10.0) + 6):
		critters.step(0.1)
	assert_int(critters.critter_state(0)).is_not_equal(SceneryCritters.CritterState.HIDDEN)
	assert_that(critters.critter_home(0)).is_not_equal(old_home)


func test_scenery_critters_fleeing_frog_dives_into_the_river() -> void:
	var grid := FakeGrid.new()
	var critters: SceneryCritters = _make_critters(grid)
	var dives: Array[Vector2] = []
	critters.on_dive = func(at: Vector2) -> void: dives.append(at)
	var frog: Dictionary = critters.critter(0)
	frog["kind"] = SceneryCritters.Kind.FROG
	frog["pos"] = Vector2(12.9, 2.3) * 64.0
	frog["state"] = SceneryCritters.CritterState.FLEEING
	frog["vel"] = Vector2.UP * SceneryCritters.FROG_GAIT[3]
	frog["air"] = 0.0
	frog["timer"] = SceneryCritters.DART_SECONDS
	for i: int in 50:
		critters.step(0.02)
	assert_int(dives.size()).is_equal(1)
	assert_int(floori(dives[0].y / 64.0)).is_equal(1)
	assert_int(critters.critter_state(0)).is_equal(SceneryCritters.CritterState.HIDDEN)

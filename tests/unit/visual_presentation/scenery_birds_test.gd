## Living scenery slice 1 (2026-12-10): SceneryBirds perches flocks beside the
## lane, scatters them from nearby threats, and lands them again later.
extends GdUnitTestSuite


## 12x8 grid, 64 px cells, a straight lane along row 4.
class FakeGrid extends RefCounted:
	var blocked: Dictionary = {}

	func get_grid_cols() -> int:
		return 12

	func get_grid_rows() -> int:
		return 8

	func get_cell_size() -> float:
		return 64.0

	func get_cell_type(cell: Vector2i) -> int:
		if cell.y == 4:
			return Grid.CellType.PATH
		return Grid.CellType.PLACEABLE

	func is_water(_cell: Vector2i) -> bool:
		return false

	func is_placeable(cell: Vector2i) -> bool:
		return get_cell_type(cell) == Grid.CellType.PLACEABLE and not blocked.has(cell)

	func cell_to_world(cell: Vector2i) -> Vector2:
		return (Vector2(cell) + Vector2(0.5, 0.5)) * 64.0


var _threats := PackedVector2Array()


func _make_birds(grid: FakeGrid) -> SceneryBirds:
	var birds: SceneryBirds = auto_free(SceneryBirds.new())
	birds.set_process(false)
	birds.threat_source = func() -> PackedVector2Array: return _threats
	birds.setup(grid, 4242)
	return birds


func before_test() -> void:
	_threats = PackedVector2Array()


func test_scenery_birds_perch_candidates_hug_the_lane_but_stay_off_it() -> void:
	var cells: Array[Vector2i] = SceneryBirds.perch_candidates(FakeGrid.new())
	assert_bool(cells.is_empty()).is_false()
	for cell: Vector2i in cells:
		var lane_gap: int = absi(cell.y - 4)
		assert_int(lane_gap).is_between(SceneryBirds.PERCH_MIN_LANE_CELLS, SceneryBirds.PERCH_MAX_LANE_CELLS)


func test_scenery_birds_flocks_are_spaced_and_seated() -> void:
	var birds := _make_birds(FakeGrid.new())
	assert_int(birds.flock_count()).is_between(SceneryBirds.MIN_FLOCKS, SceneryBirds.MAX_FLOCKS)
	for i: int in range(birds.flock_count()):
		assert_int(birds.flock_state(i)).is_equal(SceneryBirds.FlockState.PERCHED)
		assert_int(birds.flock_birds(i).size()).is_between(SceneryBirds.MIN_BIRDS, SceneryBirds.MAX_BIRDS)
		for j: int in range(i + 1, birds.flock_count()):
			var gap: float = Vector2(birds.flock_perch(i)).distance_to(Vector2(birds.flock_perch(j)))
			assert_float(gap).is_greater_equal(SceneryBirds.PERCH_SPACING_CELLS)


func test_scenery_birds_far_threat_leaves_them_perched() -> void:
	var grid := FakeGrid.new()
	var birds := _make_birds(grid)
	var perch: Vector2 = grid.cell_to_world(birds.flock_perch(0))
	_threats = PackedVector2Array([perch + Vector2(SceneryBirds.SCATTER_RADIUS_CELLS * 64.0 + 20.0, 0.0)])
	birds.step(0.2)
	assert_int(birds.flock_state(0)).is_equal(SceneryBirds.FlockState.PERCHED)


func test_scenery_birds_near_threat_scatters_them_up_and_away() -> void:
	var grid := FakeGrid.new()
	var birds := _make_birds(grid)
	var perch: Vector2 = grid.cell_to_world(birds.flock_perch(0))
	var threat: Vector2 = perch + Vector2(-60.0, 0.0)
	_threats = PackedVector2Array([threat])
	birds.step(0.05)
	assert_int(birds.flock_state(0)).is_equal(SceneryBirds.FlockState.SCATTERING)
	var start_gap: float = 0.0
	for bird: Dictionary in birds.flock_birds(0):
		start_gap += (bird["pos"] as Vector2).distance_to(threat)
	for _i: int in range(10):
		birds.step(0.1)
	var gap: float = 0.0
	for bird: Dictionary in birds.flock_birds(0):
		gap += (bird["pos"] as Vector2).distance_to(threat)
		assert_float(float(bird["height"])).is_greater(40.0)
	assert_float(gap).is_greater(start_gap + 100.0 * birds.flock_birds(0).size())


func test_scenery_birds_fly_off_then_return_and_land() -> void:
	var grid := FakeGrid.new()
	var birds := _make_birds(grid)
	var perch: Vector2 = grid.cell_to_world(birds.flock_perch(0))
	_threats = PackedVector2Array([perch])
	birds.step(0.05)
	_threats = PackedVector2Array()
	for _i: int in range(25):
		birds.step(0.1)
	assert_int(birds.flock_state(0)).is_equal(SceneryBirds.FlockState.AWAY)
	var waited: float = 0.0
	while birds.flock_state(0) == SceneryBirds.FlockState.AWAY and waited < SceneryBirds.RETURN_DELAY_MAX + 1.0:
		birds.step(0.1)
		waited += 0.1
	assert_float(waited).is_between(SceneryBirds.RETURN_DELAY_MIN - 0.2, SceneryBirds.RETURN_DELAY_MAX + 0.2)
	assert_int(birds.flock_state(0)).is_equal(SceneryBirds.FlockState.LANDING)
	for bird: Dictionary in birds.flock_birds(0):
		assert_float(float(bird["height"])).is_greater(0.0)
	for _i: int in range(int(SceneryBirds.LANDING_SECONDS * 10.0) + 2):
		birds.step(0.1)
	assert_int(birds.flock_state(0)).is_equal(SceneryBirds.FlockState.PERCHED)
	for bird: Dictionary in birds.flock_birds(0):
		assert_float(float(bird["height"])).is_equal(0.0)
		assert_float(float(bird["alpha"])).is_equal(1.0)


func test_scenery_birds_tower_on_the_perch_scatters_and_rehomes_them() -> void:
	var grid := FakeGrid.new()
	var birds := _make_birds(grid)
	var old_perch: Vector2i = birds.flock_perch(0)
	grid.blocked[old_perch] = true
	birds.step(0.05)
	assert_int(birds.flock_state(0)).is_equal(SceneryBirds.FlockState.SCATTERING)
	for _i: int in range(int((SceneryBirds.FLY_OFF_SECONDS + SceneryBirds.RETURN_DELAY_MAX) * 10.0) + 6):
		birds.step(0.1)
	assert_int(birds.flock_state(0)).is_not_equal(SceneryBirds.FlockState.AWAY)
	assert_that(birds.flock_perch(0)).is_not_equal(old_perch)


func test_scenery_birds_scatter_announces_on_the_event_bus() -> void:
	var grid := FakeGrid.new()
	var birds: SceneryBirds = SceneryBirds.new()
	birds.set_process(false)
	birds.threat_source = func() -> PackedVector2Array: return _threats
	add_child(birds)
	birds.setup(grid, 7)
	var heard: Array[Vector2] = []
	var on_scatter := func(p: Vector2) -> void: heard.append(p)
	GEventBus.birds_scattered.connect(on_scatter)
	var perch_world: Vector2 = grid.cell_to_world(birds.flock_perch(0))
	_threats = PackedVector2Array([perch_world])
	birds.step(0.05)
	GEventBus.birds_scattered.disconnect(on_scatter)
	birds.free()
	assert_bool(heard.has(perch_world)).is_true()

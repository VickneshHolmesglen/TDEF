extends GdUnitTestSuite

## Water drops, night flashes and the monster tells of 2027-01-02.


class FloodGrid:
	extends RefCounted
	var wet: bool = false

	func get_grid_cols() -> int: return 12
	func get_grid_rows() -> int: return 8
	func get_cell_size() -> float: return 64.0
	func get_cell_type(cell: Vector2i) -> int:
		return Grid.CellType.PATH if cell.y == 4 else Grid.CellType.PLACEABLE
	func is_water(_cell: Vector2i) -> bool: return false
	func is_placeable(cell: Vector2i) -> bool: return cell.y != 4
	func is_wading(_cell: Vector2i) -> bool: return wet
	func cell_to_world(cell: Vector2i) -> Vector2: return Vector2(cell) * 64.0 + Vector2(32.0, 32.0)


func test_flash_only_lights_the_night_and_burns_out() -> void:
	var overlay: NightOverlay = auto_free(NightOverlay.new())
	overlay.visible = false
	overlay.flash(Vector2.ZERO, 50.0)
	assert_int(overlay.get_flash_count()).is_equal(0)
	overlay.visible = true
	for i: int in NightOverlay.MAX_FLASHES + 5:
		overlay.flash(Vector2(i, 0), 50.0)
	assert_int(overlay.get_flash_count()).is_equal(NightOverlay.MAX_FLASHES)


func test_water_splash_throws_drops() -> void:
	var fx: WaterSplash = auto_free(WaterSplash.new())
	add_child(fx)
	fx.setup(20.0)
	assert_int(fx.get_drop_count()).is_equal(WaterSplash.DROPS)


func test_critters_leave_a_flooded_home() -> void:
	var grid := FloodGrid.new()
	var critters: SceneryCritters = auto_free(SceneryCritters.new())
	critters.setup(grid, 7)
	assert_int(critters.critter_count()).is_greater(0)
	critters.step(0.2)
	assert_int(critters.critter_state(0)).is_equal(SceneryCritters.CritterState.WANDER)
	grid.wet = true
	critters.step(0.2)
	assert_int(critters.critter_state(0)).is_equal(SceneryCritters.CritterState.FLEEING)
	for i: int in 200:
		critters.step(0.2)
	assert_int(critters.critter_state(0)).is_equal(SceneryCritters.CritterState.HIDDEN)

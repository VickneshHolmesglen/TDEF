extends GdUnitTestSuite

## Backlog Queue 2026-12-06 "spawn end (1)": the hero's walk is clamped to the
## grid so it never leaves it onto the off-grid lane entrance under the build
## panel. Fixture: grid_terrain_test config.

var _hero: Hero


func before_test() -> void:
	GGrid.initialize(load("res://tests/unit/grid/grid_terrain_test.gd").make_config())
	_hero = Hero.new()
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero._base_stats[&"move_speed"] = 100.0


func after_test() -> void:
	remove_child(_hero)
	_hero.free()
	GGrid.initialize(GridConfig.new())


func test_grid_world_rect_covers_every_cell() -> void:
	var rect: Rect2 = GGrid.get_world_rect()
	var cell_size: float = GGrid.cell_to_world(Vector2i.ONE).x - GGrid.cell_to_world(Vector2i.ZERO).x
	assert_vector(rect.position).is_equal(Vector2.ZERO)
	assert_vector(rect.size).is_equal(Vector2(GGrid.get_grid_cols(), GGrid.get_grid_rows()) * cell_size)


func test_hero_walking_left_off_the_grid_stops_at_the_edge() -> void:
	# Arrange: hero in the top-left cell, pushing up-left (towards the lane entrance).
	_hero.global_position = GGrid.cell_to_world(Vector2i.ZERO)
	_hero._input_direction = Vector2(-1.0, -1.0)
	# Act: walk for a few seconds' worth of frames.
	for i: int in 120:
		_hero._handle_movement()
	# Assert: still on the grid, inset by the collision radius.
	var radius: float = _hero._tuning().collision_radius
	assert_bool(GGrid.is_in_bounds(GGrid.world_to_cell(_hero.global_position))).is_true()
	assert_float(_hero.global_position.x).is_equal_approx(radius, 0.01)
	assert_float(_hero.global_position.y).is_equal_approx(radius, 0.01)


func test_hero_walking_right_off_the_grid_stops_at_the_far_edge() -> void:
	var last := Vector2i(GGrid.get_grid_cols() - 1, GGrid.get_grid_rows() - 1)
	_hero.global_position = GGrid.cell_to_world(last)
	_hero._input_direction = Vector2(1.0, 1.0)
	for i: int in 120:
		_hero._handle_movement()
	var radius: float = _hero._tuning().collision_radius
	var end: Vector2 = GGrid.get_world_rect().end
	assert_float(_hero.global_position.x).is_equal_approx(end.x - radius, 0.01)
	assert_float(_hero.global_position.y).is_equal_approx(end.y - radius, 0.01)


func test_hero_clamp_leaves_in_grid_positions_alone() -> void:
	var inside: Vector2 = GGrid.cell_to_world(Vector2i(1, 1))
	assert_vector(_hero.clamp_to_grid(inside)).is_equal(inside)


func test_hero_clamp_is_a_no_op_before_the_grid_exists() -> void:
	var empty := GridConfig.new()
	empty.cols = 0
	empty.rows = 0
	GGrid.initialize(empty)
	assert_vector(_hero.clamp_to_grid(Vector2(-500.0, -500.0))).is_equal(Vector2(-500.0, -500.0))

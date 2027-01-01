## Unit tests for ShapeBatch: many soft-edged shapes in one draw (ADR-0050).
extends GdUnitTestSuite


func test_grown_outline_goes_outward_whichever_way_it_is_wound() -> void:
	var square := PackedVector2Array([Vector2(-5, -5), Vector2(5, -5), Vector2(5, 5), Vector2(-5, 5)])
	var reversed: PackedVector2Array = square.duplicate()
	reversed.reverse()
	for points: PackedVector2Array in [square, reversed]:
		for p: Vector2 in ShapeBatch._grown(points, 1.0):
			assert_vector(p.abs()).is_equal_approx(Vector2(6, 6), Vector2.ONE * 0.001)


func test_shapes_collect_into_one_triangle_list_and_flush_empties_it() -> void:
	var batch := ShapeBatch.new()
	batch.circle(Vector2.ZERO, 5.0, Color.RED)
	var one: int = batch.triangle_count()
	batch.line(Vector2.ZERO, Vector2(10, 0), Color.BLUE, 2.0)
	assert_int(one).is_greater(0)
	assert_int(batch.triangle_count()).is_greater(one)
	var item: Node2D = auto_free(Node2D.new())
	batch.flush(item)
	assert_int(batch.triangle_count()).is_equal(0)


func test_dented_polygon_fills_only_its_own_area() -> void:
	var batch := ShapeBatch.new()
	batch.polygon(PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(5, 2), Vector2(0, 10)]), Color.RED)
	assert_int(batch.triangle_count()).is_equal(3 + 2 * 5)  # fill, then the soft edge


func test_polyline_is_an_even_seamless_strip() -> void:
	var batch := ShapeBatch.new()
	batch.polyline(PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(20, 0)]), Color.RED, 2.0)
	assert_int(batch.triangle_count()).is_equal(2 * 6)
	for i: int in 3:  # the solid edges lie half a width off the line
		assert_float(absf(batch._points[i * 4 + 1].y)).is_equal_approx(1.0, 0.001)
		assert_float(batch._points[i * 4 + 1].y).is_equal_approx(-batch._points[i * 4 + 2].y, 0.001)


func test_full_circle_arc_closes_on_itself() -> void:
	var batch := ShapeBatch.new()
	batch.arc(Vector2.ZERO, Vector2(10, 5), 0.0, TAU, 24, Color.RED, 2.0)
	assert_int(batch.triangle_count()).is_equal(24 * 6)

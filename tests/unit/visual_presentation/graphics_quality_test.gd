extends GdUnitTestSuite
## GraphicsQuality (ADR-0049): what each level sets on a viewport.


func test_every_level_smooths_edges_and_none_uses_2x_msaa() -> void:
	var viewport: SubViewport = auto_free(SubViewport.new())
	for level: int in GraphicsQuality.Level.values():
		GraphicsQuality.apply(level as GraphicsQuality.Level, viewport)
		assert_int(viewport.screen_space_aa).is_equal(Viewport.SCREEN_SPACE_AA_SMAA)
		assert_int(viewport.msaa_3d).is_not_equal(Viewport.MSAA_2X)
	GraphicsQuality.apply(GraphicsQuality.DEFAULT, viewport)


func test_low_renders_3d_smaller_and_going_back_up_restores_it() -> void:
	var viewport: SubViewport = auto_free(SubViewport.new())
	GraphicsQuality.apply(GraphicsQuality.Level.LOW, viewport)
	assert_float(viewport.scaling_3d_scale).is_equal_approx(GraphicsQuality.LOW_RENDER_SCALE, 0.001)
	GraphicsQuality.apply(GraphicsQuality.Level.HIGH, viewport)
	assert_float(viewport.scaling_3d_scale).is_equal_approx(1.0, 0.001)
	assert_int(viewport.msaa_3d).is_equal(Viewport.MSAA_4X)
	GraphicsQuality.apply(GraphicsQuality.DEFAULT, viewport)


func test_a_broken_saved_value_becomes_a_valid_level() -> void:
	assert_int(GraphicsQuality.sanitize(9)).is_equal(GraphicsQuality.Level.HIGH)
	assert_int(GraphicsQuality.sanitize(-3)).is_equal(GraphicsQuality.Level.LOW)
	assert_int(GraphicsQuality.LABELS.size()).is_equal(GraphicsQuality.Level.size())

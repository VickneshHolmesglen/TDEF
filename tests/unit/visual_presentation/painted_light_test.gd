extends GdUnitTestSuite

## ADR-0046: colour grading, the water's mirror, light shafts and PBR surfaces, and the
## plinth outline that seats the town's buildings.


func test_white_tints_without_vibrance_leave_colours_alone() -> void:
	for c: Color in [Color.BLACK, Color(0.2, 0.5, 0.9), Color(0.7, 0.7, 0.7), Color.WHITE]:
		assert_bool(ColorGrade.grade(c, Color.WHITE, Color.WHITE, 0.0).is_equal_approx(c)).is_true()


func test_grade_tints_dark_and_bright_tones_apart() -> void:
	var cool := Color(0.8, 0.9, 1.2)
	var warm := Color(1.1, 1.0, 0.8)
	var dark: Color = ColorGrade.grade(Color(0.1, 0.1, 0.1), cool, warm, 0.0)
	var bright: Color = ColorGrade.grade(Color(0.85, 0.85, 0.85), cool, warm, 0.0)
	assert_float(dark.b).is_greater(dark.r)
	assert_float(bright.r).is_greater(bright.b)


func test_vibrance_lifts_dull_colours_more_than_strong_ones() -> void:
	var dull := Color(0.5, 0.45, 0.4)
	var strong := Color(0.9, 0.3, 0.1)
	var gain := func(c: Color) -> float:
		var g: Color = ColorGrade.grade(c, Color.WHITE, Color.WHITE, 0.3)
		return (g.r - g.b) / (c.r - c.b)
	assert_float(gain.call(dull)).is_greater(gain.call(strong))


func test_lut_is_shared_between_maps_with_the_same_grade() -> void:
	var a: ImageTexture3D = ColorGrade.lut(Color(0.9, 1, 1), Color.WHITE, 0.1)
	assert_object(ColorGrade.lut(Color(0.9, 1, 1), Color.WHITE, 0.1)).is_same(a)
	assert_int(a.get_depth()).is_equal(ColorGrade.SIZE)


func test_mirrored_camera_sees_a_point_where_its_reflection_is_drawn() -> void:
	var camera := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-50.0), 0, 0)), Vector3(100, 900, 800))
	var level: float = -4.5
	var mirror: Transform3D = PlanarReflection.mirrored(camera, level)
	assert_float(mirror.basis.determinant()).is_equal_approx(1.0, 0.0001)
	var tree_top := Vector3(140, 60, 30)
	var in_water := Vector3(140, 2.0 * level - 60, 30)
	var wanted: Vector3 = camera.affine_inverse() * in_water
	var seen: Vector3 = mirror.affine_inverse() * tree_top
	assert_float(seen.x).is_equal_approx(wanted.x, 0.01)
	assert_float(-seen.y).is_equal_approx(wanted.y, 0.01)  # upside down: read at 1 - y


func test_every_painted_map_is_graded_and_lit() -> void:
	for id: String in ["the_gap", "the_foothills", "the_narrows", "the_hollow", "the_ashfields", "the_mirefen", "the_broodwarrens",
			"the_duskwood", "the_twinpass", "the_coilmarsh", "the_shardplain", "the_riftgate", "sanctuary_town"]:
		var profile: Hd2dSceneryProfile = load("res://assets/data/hd2d/%s_scenery.tres" % id)
		assert_bool(profile.grade_shadows != Color.WHITE).override_failure_message(id).is_true()
		assert_float(profile.light_beams).override_failure_message(id).is_greater(0.0)
		assert_float(profile.surface_relief).override_failure_message(id).is_greater(0.0)


func test_tower_materials_pick_their_surface() -> void:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "tk_stone_dark"
	assert_str(TowerModel3D.surface_for(mat)).is_equal("rock")
	mat.resource_name = "tk_wood"
	assert_str(TowerModel3D.surface_for(mat)).is_equal("wood")
	mat.resource_name = "tk_gold"
	mat.metallic = 0.9
	assert_str(TowerModel3D.surface_for(mat)).is_equal("metal")
	mat.emission_enabled = true
	assert_str(TowerModel3D.surface_for(mat)).is_equal("")


func test_base_outline_follows_the_plinth_not_the_lowest_pixel() -> void:
	# A diamond plinth: lowest in the middle, half its depth higher at the sides.
	var image := Image.create(100, 100, false, Image.FORMAT_RGBA8)
	for y: int in 100:
		for x: int in 100:
			if absf(x - 50) / 40.0 + absf(y - 70) / 20.0 <= 1.0:
				image.set_pixel(x, y, Color.WHITE)
	var outline: PackedVector2Array = BuildingGround.base_outline(image)
	assert_int(outline.size()).is_greater(10)
	var middle: Vector2 = outline[outline.size() / 2]
	assert_float(middle.y).is_greater(outline[0].y + 10.0)
	assert_float(outline[0].x).is_less(20.0)


func test_base_outline_of_empty_art_is_empty() -> void:
	assert_int(BuildingGround.base_outline(Image.create(8, 8, false, Image.FORMAT_RGBA8)).size()).is_equal(0)

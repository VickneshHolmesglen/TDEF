extends GdUnitTestSuite

## Living scenery slice 2 (2026-12-11): painted grass tufts lean away from
## monsters and the hero. Hd2dScenery.set_grass_benders() feeds world points
## to the tuft materials' painted_prop.gdshader `benders` array.

const PROFILE_PATH := "res://assets/data/hd2d/the_gap_scenery.tres"
const SURFACE_TEST := "res://tests/unit/visual_presentation/terrain_surface_test.gd"

var _scenery: Hd2dScenery


func _make(style: String) -> void:
	var cfg: GridConfig = load(SURFACE_TEST)._config()
	_scenery = auto_free(Hd2dScenery.new())
	var profile: Hd2dSceneryProfile = (load(PROFILE_PATH) as Hd2dSceneryProfile).duplicate()
	profile.art_style = style
	_scenery.profile = profile
	add_child(_scenery)
	_scenery.build(cfg.cols, cfg.rows, cfg.cell_size, cfg.cells)


func _tuft_material() -> ShaderMaterial:
	var grass := _scenery.find_child("Grass0", true, false) as MultiMeshInstance3D
	assert_object(grass).is_not_null()
	return grass.material_override as ShaderMaterial


func test_grass_bend_uniforms_map_points_to_ground_with_cell_radius() -> void:
	# Arrange
	_make("painted")
	var p := Vector2(130.0, 90.0)
	# Act
	var packed: PackedVector4Array = _scenery.grass_bender_uniforms(PackedVector2Array([p]))
	# Assert
	var w: Vector3 = _scenery.to_global(_scenery.to_world(p))
	assert_int(packed.size()).is_equal(1)
	assert_float(packed[0].x).is_equal_approx(w.x, 0.01)
	assert_float(packed[0].y).is_equal_approx(w.z, 0.01)
	assert_float(packed[0].z).is_greater(0.0)


func test_grass_bend_caps_at_max_benders() -> void:
	# Arrange
	_make("painted")
	var points := PackedVector2Array()
	for i: int in Hd2dScenery.MAX_GRASS_BENDERS + 10:
		points.append(Vector2(i * 10.0, 50.0))
	# Act
	var packed: PackedVector4Array = _scenery.grass_bender_uniforms(points)
	# Assert
	assert_int(packed.size()).is_equal(Hd2dScenery.MAX_GRASS_BENDERS)


func test_grass_bend_sets_and_clears_tuft_material_benders() -> void:
	# Arrange
	_make("painted")
	var mat: ShaderMaterial = _tuft_material()
	# Act
	_scenery.set_grass_benders(PackedVector2Array([Vector2(100, 100), Vector2(200, 120)]))
	# Assert
	assert_int(int(mat.get_shader_parameter(&"bender_count"))).is_equal(2)
	# Act: nothing near any more, the grass stands back up.
	_scenery.set_grass_benders(PackedVector2Array())
	assert_int(int(mat.get_shader_parameter(&"bender_count"))).is_equal(0)


func test_grass_bend_leaves_other_painted_props_alone() -> void:
	# Arrange
	_make("painted")
	# Act
	_scenery.set_grass_benders(PackedVector2Array([Vector2(100, 100)]))
	# Assert: only the tuft materials carry benders.
	for node: Node in _scenery.find_children("*", "MeshInstance3D", true, false):
		var mat := (node as MeshInstance3D).material_override as ShaderMaterial
		if mat == null or mat.shader != Hd2dScenery.PAINTED_PROP_SHADER:
			continue
		var count: Variant = mat.get_shader_parameter(&"bender_count")
		assert_bool(count == null or int(count) == 0).is_true()


func test_grass_bend_is_noop_on_hd2d_style() -> void:
	# Arrange
	_make("hd2d")
	# Act / Assert: no tuft materials, nothing to set, no error.
	_scenery.set_grass_benders(PackedVector2Array([Vector2(100, 100)]))
	var grass := _scenery.find_child("Grass0", true, false) as MultiMeshInstance3D
	if grass != null:
		var mat := grass.material_override as ShaderMaterial
		assert_object(mat.shader).is_not_equal(Hd2dScenery.PAINTED_PROP_SHADER)

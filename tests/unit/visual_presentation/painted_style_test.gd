extends GdUnitTestSuite

## Painted-vector art style (spec 2026-11-08-painted-vector-style-design):
## a profile's art_style switches the ground, water and dressing builders;
## "hd2d" stays exactly as before.

const PROFILE_PATH := "res://assets/data/hd2d/the_gap_scenery.tres"
const SURFACE_TEST := "res://tests/unit/visual_presentation/terrain_surface_test.gd"

var _scenery: Hd2dScenery


func _make(style: String, with_terrain: bool) -> void:
	var cfg: GridConfig = load(SURFACE_TEST)._config()
	_scenery = auto_free(Hd2dScenery.new())
	var profile: Hd2dSceneryProfile = (load(PROFILE_PATH) as Hd2dSceneryProfile).duplicate()
	profile.art_style = style
	_scenery.profile = profile
	add_child(_scenery)
	_scenery.set_terrain(TerrainSurface.from_config(cfg, TerrainTuning.load_default()) if with_terrain else null)
	_scenery.build(cfg.cols, cfg.rows, cfg.cell_size, cfg.cells)


func _ground_shader() -> Shader:
	return ((_scenery.get_node("Ground") as MeshInstance3D).material_override as ShaderMaterial).shader


func test_painted_ground_shader_flat_and_terrain() -> void:
	_make("painted", false)
	assert_object(_ground_shader()).is_same(Hd2dScenery.PAINTED_GROUND_SHADER)
	_make("painted", true)
	assert_object(_ground_shader()).is_same(Hd2dScenery.PAINTED_GROUND_SHADER)
	var water: MeshInstance3D = _scenery.get_node("Water")
	assert_object((water.material_override as ShaderMaterial).shader).is_same(Hd2dScenery.PAINTED_WATER_SHADER)


func test_hd2d_style_unchanged() -> void:
	_make("hd2d", true)
	assert_object(_ground_shader()).is_same(Hd2dScenery.GROUND_SHADER)
	assert_object((_scenery.get_node("Water").material_override as ShaderMaterial).shader).is_same(Hd2dScenery.WATER_SHADER)


## Instanced trees (2026-12-27): one MultiMesh per kind, and no tree nodes of their own.
func test_painted_trees_are_drawn_as_instances() -> void:
	# Arrange / Act
	_make("painted", true)

	# Assert
	var drawn: int = 0
	for kind: String in ["Trees", "TallTrees", "Pines"]:
		var mmi := _scenery.get_node_or_null(kind) as MultiMeshInstance3D
		assert_object(mmi).override_failure_message("no %s" % kind).is_not_null()
		assert_object((mmi.material_override as ShaderMaterial).shader).is_same(Hd2dScenery.PAINTED_PROP_SHADER)
		drawn += mmi.multimesh.instance_count
		# Trunk and leaves keep their own colours, baked into the one mesh.
		var colors: PackedColorArray = mmi.multimesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		assert_bool(Array(colors).any(func(c: Color) -> bool: return not c.is_equal_approx(colors[0]))).is_true()
	assert_int(drawn).is_equal(_scenery.tree_transforms().size())
	for n: Node in _scenery.find_children("*", "Node3D", false, false):
		if n is MultiMeshInstance3D:
			continue
		var base: String = String(n.name).trim_prefix("@")
		assert_bool(base.begins_with("Tree") or base.begins_with("Pine")).override_failure_message(String(n.name)).is_false()


## A tree stretched on one axis would light wrongly as an instance.
func test_trees_have_uniform_scale() -> void:
	_make("painted", true)
	for xf: Transform3D in _scenery.tree_transforms():
		var size: Vector3 = xf.basis.get_scale()
		assert_float(size.x).is_equal_approx(size.y, 0.001)
		assert_float(size.x).is_equal_approx(size.z, 0.001)


func _generated_map(id: String, map_seed: int, forest: bool) -> GridConfig:
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed
	var cfg: GridConfig = MapGenerator.generate(entry.grid_config.cols, entry.grid_config.rows, entry.grid_config.cell_size,
			rng, entry.spawn_count, entry.path_winding, entry.terrain_profile)
	_scenery = auto_free(Hd2dScenery.new())
	var profile: Hd2dSceneryProfile = (load("res://assets/data/hd2d/%s_scenery.tres" % id) as Hd2dSceneryProfile).duplicate()
	if not forest:
		profile.forest_per_cell = 0.0
	_scenery.profile = profile
	add_child(_scenery)
	_scenery.set_terrain(TerrainSurface.from_config(cfg, TerrainTuning.load_default()))
	_scenery.build(cfg.cols, cfg.rows, cfg.cell_size, cfg.cells)
	return cfg


func test_forest_thickens_the_border_and_moves_nothing_else() -> void:
	# Arrange
	_generated_map("the_gap", 11, false)
	var sparse: int = _scenery.tree_transforms().size()
	var before: Array[Vector3] = _loose_props()

	# Act
	_generated_map("the_gap", 11, true)

	# Assert
	assert_int(_scenery.tree_transforms().size()).is_greater(sparse * 3)
	assert_array(_loose_props()).is_equal(before)


func _loose_props() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for n: Node in _scenery.find_children("*", "MeshInstance3D", false, false):
		out.append((n as MeshInstance3D).position)
		if String(n.name).begins_with("PaintedProps"):
			out.append_array((n as MeshInstance3D).mesh.get_faces())
	for n: Node in _scenery.find_children("*Batch*", "MultiMeshInstance3D", false, false):
		var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
		for i: int in mm.instance_count:
			out.append(mm.get_instance_transform(i).origin)
	return out


## Every shipped map, two layouts each: no tree stands on a lane, a gate or a build
## cell, and none is tall enough to hide the ground above it on screen.
func test_forest_never_covers_ground_that_is_walked_or_built_on() -> void:
	for id: String in ["the_gap", "the_foothills", "the_narrows", "the_hollow", "the_ashfields", "the_mirefen",
			"the_broodwarrens", "the_duskwood", "the_twinpass", "the_coilmarsh", "the_shardplain", "the_riftgate"]:
		for map_seed: int in [3, 8]:
			# Trees placed by the older border pass come first in each kind; compare against them.
			_generated_map(id, map_seed, false)
			var older: Array[Vector3] = []
			for xf: Transform3D in _scenery.tree_transforms():
				older.append(xf.origin)
			var cfg: GridConfig = _generated_map(id, map_seed, true)
			var pitch: float = deg_to_rad(_scenery.profile.camera_pitch_deg)
			var covered: int = 0
			var planted: int = 0
			for xf: Transform3D in _scenery.tree_transforms():
				if older.has(xf.origin):
					continue
				planted += 1
				var foot := Vector2(xf.origin.x, xf.origin.z * sin(pitch))
				# The lower of the two tree heights: at least this much is in the way.
				var top: float = foot.y - Hd2dScenery.TREE_HEIGHT_PX * xf.basis.get_scale().x * cos(pitch)
				var y: float = foot.y
				while y >= top:
					var c := Vector2i((Vector2(foot.x, y) / cfg.cell_size).floor())
					if cfg.cells.get(c, Grid.CellType.BLOCKED) != Grid.CellType.BLOCKED:
						covered += 1
						break
					y -= 4.0
			assert_int(planted).override_failure_message("%s: no forest" % id).is_greater(5)
			assert_int(covered).override_failure_message("%s seed %d: %d trees cover the field" % [id, map_seed, covered]).is_equal(0)


func test_painted_grass_is_tufts() -> void:
	_make("painted", true)
	var grass: Array[Node] = _scenery.find_children("Grass*", "MultiMeshInstance3D", false, false)
	assert_int(grass.size()).is_greater(0)
	for n: Node in grass:
		var mmi := n as MultiMeshInstance3D
		assert_object((mmi.material_override as ShaderMaterial).shader).is_same(Hd2dScenery.PAINTED_PROP_SHADER)


func test_painted_profile_validates() -> void:
	var p: Hd2dSceneryProfile = (load(PROFILE_PATH) as Hd2dSceneryProfile).duplicate()
	p.art_style = "painted"
	assert_array(p.validate()).is_empty()
	p.art_style = "oil"
	assert_array(p.validate()).is_not_empty()


## ADR-0045 phase 2: the Sanctuary town backdrop matches the painted buildings.
func test_sanctuary_town_profile_is_painted() -> void:
	var town: Hd2dSceneryProfile = load("res://assets/data/hd2d/sanctuary_town_scenery.tres") as Hd2dSceneryProfile
	assert_str(town.art_style).is_equal("painted")
	assert_array(town.validate()).is_empty()

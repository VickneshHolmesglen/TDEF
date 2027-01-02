extends GdUnitTestSuite

## ADR-0042 HD-2D scenery layer: the alignment contract (ground maps 1:1 onto
## the 2D map through the tilted ortho camera), render-layer isolation, and
## that dressing never lands on the road.

const PROFILE_PATH := "res://assets/data/hd2d/the_gap_scenery.tres"

var _scenery: Hd2dScenery


func _small_grid() -> Dictionary:
	# 6x4: a straight road along row 2 from spawn (0,2) to goal (5,2).
	var cells: Dictionary = {}
	for y in 4:
		for x in 6:
			var c := Vector2i(x, y)
			if c == Vector2i(0, 2):
				cells[c] = Grid.CellType.SPAWN
			elif c == Vector2i(5, 2):
				cells[c] = Grid.CellType.GOAL
			elif y == 2:
				cells[c] = Grid.CellType.PATH
			elif y == 0 or y == 3:
				cells[c] = Grid.CellType.BLOCKED
			else:
				cells[c] = Grid.CellType.PLACEABLE
	return cells


func before_test() -> void:
	_scenery = auto_free(Hd2dScenery.new())
	_scenery.profile = load(PROFILE_PATH) as Hd2dSceneryProfile
	add_child(_scenery)
	_scenery.build(6, 4, 64.0, _small_grid())


func test_profile_validates_clean() -> void:
	assert_array(_scenery.profile.validate()).is_empty()


func test_to_world_stretches_depth_by_inverse_sin_pitch() -> void:
	var pitch := deg_to_rad(_scenery.profile.camera_pitch_deg)
	var w: Vector3 = _scenery.to_world(Vector2(100.0, 200.0), 5.0)
	assert_float(w.x).is_equal_approx(100.0, 0.001)
	assert_float(w.y).is_equal_approx(5.0, 0.001)
	assert_float(w.z).is_equal_approx(200.0 / sin(pitch), 0.001)


func test_ortho_camera_projects_ground_onto_matching_2d_screen_offsets() -> void:
	# Two ground points 2D-separated by (dx, dy) must land (dx, dy) * zoom
	# apart on screen -- the property that keeps 2D gameplay aligned.
	var cam2d: Camera2D = auto_free(Camera2D.new())
	add_child(cam2d)
	cam2d.position = Vector2(192.0, 128.0)
	cam2d.zoom = Vector2(1.0, 1.0)
	cam2d.make_current()
	_scenery.follow_camera(cam2d)
	var cam3d: Camera3D = _scenery.get_node("SceneryCamera")
	var a: Vector2 = cam3d.unproject_position(_scenery.to_world(Vector2(100.0, 50.0)))
	var b: Vector2 = cam3d.unproject_position(_scenery.to_world(Vector2(160.0, 130.0)))
	var vp_h: float = get_viewport().get_visible_rect().size.y
	var px_per_unit: float = vp_h / cam3d.size
	assert_float((b - a).x / px_per_unit).is_equal_approx(60.0, 0.5)
	assert_float((b - a).y / px_per_unit).is_equal_approx(80.0, 0.5)


func test_camera_sun_and_every_visual_sit_on_the_scenery_layer_only() -> void:
	var cam3d: Camera3D = _scenery.get_node("SceneryCamera")
	assert_int(cam3d.cull_mask).is_equal(Hd2dScenery.RENDER_LAYER | Hd2dScenery.SUN_LAYER)
	for n: Node in _scenery.find_children("*", "VisualInstance3D", true, false):
		if n.name in [&"Sun", &"LightShafts"]:
			assert_int((n as VisualInstance3D).layers).is_equal(Hd2dScenery.SUN_LAYER)
			continue
		assert_int((n as VisualInstance3D).layers).is_equal(Hd2dScenery.RENDER_LAYER)


func test_grass_never_stands_on_the_road() -> void:
	for n: Node in _scenery.find_children("Grass*", "MultiMeshInstance3D", false, false):
		var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
		for i in mm.instance_count:
			var o: Vector3 = mm.get_instance_transform(i).origin
			var p2d := Vector2(o.x, o.z * sin(deg_to_rad(_scenery.profile.camera_pitch_deg)))
			var cell := Vector2i(floori(p2d.x / 64.0), floori(p2d.y / 64.0))
			assert_bool(cell.y == 2 and cell.x >= 0 and cell.x <= 5).override_failure_message("grass on road cell %s" % cell).is_false()


## Draw-call budget (measured 2026-12-04): the ortho camera gains nothing from
## depth-split shadow maps, and 4 splits cost ~200 extra draw calls on
## the_foothills. Keep the sun on a single shadow map.
func test_sun_uses_a_single_orthogonal_shadow_map() -> void:
	var sun := _scenery.get_node("Sun") as DirectionalLight3D
	assert_bool(sun.shadow_enabled).is_true()
	assert_int(sun.directional_shadow_mode).is_equal(DirectionalLight3D.SHADOW_ORTHOGONAL)


## Draw-call budget, slice 2 (2026-12-05): kit rocks, debris and bank stones
## render as one MultiMesh per model and skin, not one node per prop.
func test_kit_props_are_batched_into_multimeshes() -> void:
	# Arrange: the_foothills dresses with kit rocks, debris, bank stones
	# and ruin rubble.
	var cells: Dictionary = {}
	for y in 12:
		for x in 20:
			var t: int = Grid.CellType.PLACEABLE
			if y == 0 or y == 11:
				t = Grid.CellType.BLOCKED
			elif y == 6:
				t = Grid.CellType.SPAWN if x == 0 else (Grid.CellType.GOAL if x == 19 else Grid.CellType.PATH)
			cells[Vector2i(x, y)] = t
	_scenery.profile = load("res://assets/data/hd2d/the_foothills_scenery.tres") as Hd2dSceneryProfile

	# Act
	_scenery.build(20, 12, 64.0, cells)

	# Assert: no loose kit prop nodes are left...
	for n: Node in _scenery.find_children("*", "MeshInstance3D", false, false):
		var base: String = String(n.name).trim_prefix("@").get_slice("@", 0).rstrip("0123456789")
		assert_bool(Hd2dScenery.MERGED_PROP_NAMES.has(base)).override_failure_message("unmerged prop %s" % n.name).is_false()
	assert_array(_scenery.find_children("*Batch*", "MultiMeshInstance3D", false, false)).is_empty()
	# ...they share one mesh per surface texture, colours baked into its vertices.
	var merged: Array[Node] = _scenery.find_children("PaintedProps*", "MeshInstance3D", false, false)
	assert_int(merged.size()).is_between(1, 4)
	for n: Node in merged:
		var mi := n as MeshInstance3D
		assert_int(mi.mesh.get_surface_count()).is_equal(1)
		assert_object(mi.get_active_material(0)).is_not_null()
		var colors: PackedColorArray = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		assert_int(colors.size()).is_greater(0)
		assert_bool(colors.has(Color.WHITE)).is_false()


func test_gatehouse_replaces_the_ruins_at_the_goal_only() -> void:
	assert_array(_scenery._gatehouses).is_empty()
	_scenery.has_gatehouses = true
	_scenery.build(6, 4, 64.0, _small_grid())
	assert_array(_scenery._gatehouses).contains_exactly([Vector2i(5, 2)])


func test_one_gate_cracks_alone_and_each_part_is_one_mesh() -> void:
	var grid: Grid = auto_free(Grid.new())
	add_child(grid)
	var config := GridConfig.new()
	config.cols = 6
	config.rows = 4
	config.cell_size = 64.0
	config.cells.assign(_small_grid())
	grid.initialize(config)
	var gates: Array[GateVisual] = []
	for i: int in 2:
		var gate: GateVisual = auto_free(GateVisual.new())
		add_child(gate)
		gate.setup(Vector2i(5, 2), i == 1, grid, Callable(), _scenery)
		gates.append(gate)
	gates[0].take_leak(4, 25)  # before the merged meshes are there
	TowerMeshMerger.finish_pending()
	assert_int(TowerMeshMerger._parts.size()).is_less_equal(TowerMeshMerger.MAX_PARTS)
	var looks: Array[Mesh] = []
	for i: int in 2:
		var shown: Array[MeshInstance3D] = []
		for node: Node in gates[i].get_model().find_children("*", "MeshInstance3D", true, false):
			if (node as MeshInstance3D).is_visible_in_tree() and not String(node.name).begins_with("flags_"):
				shown.append(node as MeshInstance3D)
		assert_object(gates[i].get_model().find_child("flags_second" if i == 1 else "flags_main", true, false)).is_not_null()
		assert_object(gates[i].get_model().find_child("flags_main" if i == 1 else "flags_second", true, false)).is_null()
		assert_int(shown.size()).is_equal(3)  # body with banner, two door leaves
		for mesh: MeshInstance3D in shown:
			assert_str(String(mesh.name)).is_equal(TowerMeshMerger.NODE_NAME)
			var cracks: Variant = mesh.get_instance_shader_parameter(&"cracks")
			assert_float(cracks if cracks != null else 0.0).is_equal_approx(0.4 if i == 0 else 0.0, 0.001)
		looks.append((gates[i].get_model().find_child(TowerMeshMerger.NODE_NAME, true, false) as MeshInstance3D).mesh)
	assert_object(looks[0]).is_not_same(looks[1])  # blue and red banner

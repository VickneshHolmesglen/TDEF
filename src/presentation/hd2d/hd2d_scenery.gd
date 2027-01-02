class_name Hd2dScenery
extends Node3D

## HD-2D scenery layer (ADR-0042; target look docs/images/graphics.PNG).
##
## Pure presentation, under a mission's PresentationRoot3D: a painted 2D ground
## plus 3D grass, flowers, shrubs, trees, fence, ruins and rocks, lit by its own
## sun and seen through its own orthographic Camera3D. Gameplay, picking and
## every 2D overlay keep running on the 2D canvas and Camera2D untouched; this
## layer renders underneath them.
##
## Alignment: the camera is tilted by `camera_pitch_deg`, and the ground's depth
## axis is stretched by 1/sin(pitch) (to_world()). An orthographic camera maps
## ground depth to screen by sin(pitch), so the two cancel and every ground
## point lands on the same screen pixel as the 2D map. Upright props still show
## their sides (foreshortened by cos(pitch)). follow_camera() re-derives the
## ortho camera from the Camera2D every frame, so zoom, framing and screen
## shake stay in lockstep.
##
## Everything this node creates sits on RENDER_LAYER and the camera culls to
## that layer only, so the dormant ADR-0037 3D companions sharing this World3D
## are never drawn by it.

## VisualInstance3D layer bit for every scenery node (layer 12; unused elsewhere).
const RENDER_LAYER: int = 1 << 11
## The sun alone: the water's mirror leaves this layer out and lights itself, so shadows
## are drawn once (PlanarReflection).
const SUN_LAYER: int = 1 << 13
const GROUND_SHADER: Shader = preload("res://src/shaders/hd2d_ground.gdshader")
const CARD_SHADER: Shader = preload("res://src/shaders/hd2d_foliage_card.gdshader")
const WATER_SHADER: Shader = preload("res://src/shaders/hd2d_water.gdshader")
## Painted-vector style (spec 2026-11-08-painted-vector-style-design).
const PAINTED_GROUND_SHADER: Shader = preload("res://src/shaders/painted_ground.gdshader")
const PAINTED_WATER_SHADER: Shader = preload("res://src/shaders/painted_water.gdshader")
const PAINTED_PROP_SHADER: Shader = preload("res://src/shaders/painted_prop.gdshader")
## Node names of the kit props _batch_kit_props() merges into MultiMeshes.
## Only kit instances qualify (no material_override). Spires and ruin columns
## stay separate: they are stretched hard on one axis, and MultiMesh instances
## skip the inverse-transpose normal fix a MeshInstance3D gets, which visibly
## changes their triplanar texture blend and lighting (live-checked 2026-12-05).
const BATCHED_PROP_NAMES: Array[String] = ["Rock", "Debris", "BankStone", "Rubble"]
## Named props _merge_painted_props() also takes: nothing moves or hides them after the
## build. It works normals out per vertex, so stretched ones are safe here.
const MERGED_PROP_NAMES: Array[String] = ["Rock", "Debris", "BankStone", "Rubble", "Column", "Spire", "Campfire"]
## The painted look wants clarity: lighter haze and a gentler miniature blur.
const PAINTED_HAZE_SCALE: float = 0.35
const PAINTED_TILT_SHIFT_SCALE: float = 0.5
## Terrain ground mesh resolution: vertices per cell side (spec 2026-11-07-3d-terrain §6.1).
const TERRAIN_VERTS_PER_CELL: int = 4
## Flat ground skirt past the margin, in cells: the ortho view never sees an edge.
const SKIRT_CELLS: int = 12
## Lane-mask resolution, px per cell (linear-filtered, so 4 keeps corners round).
const MASK_RES: int = 4
## Off-grid border, in cells, that still gets ground, lanes and dressing.
const MARGIN_CELLS: int = 3
## Forest pass (instanced trees, 2026-12-27): how far below the map trees still
## show their crowns (cells), how tall a painted tree and pine are at size 1 (px), the
## smallest size worth planting, and how close two trees stand (cells, at size 1).
const FOREST_BELOW_CELLS: float = 1.5
const TREE_HEIGHT_PX: float = 118.0
const PINE_HEIGHT_PX: float = 150.0
const FOREST_MIN_SIZE: float = 0.45
const FOREST_SPACING_CELLS: float = 0.62
## Half the width of a crown (px): how far a trunk keeps from the field beside it.
const FOREST_CROWN_PX: float = 34.0
const CAMERA_DISTANCE: float = 3000.0
const SURFACE_DIR: String = "res://assets/art/hd2d/pbr/"
const SHAFTS_SHADER: Shader = preload("res://src/shaders/light_shafts.gdshader")
## Volumetric light: height of the lit air, and the brightness of a full beam and of a
## halo at strength 1.
const BEAM_CEILING: float = 260.0
const BEAM_STRENGTH: float = 0.5
const HALO_STRENGTH: float = 0.16
const HALO_LIMIT: int = 24  # MAX_HALOS in light_shafts.gdshader
## Slant of the beams on screen, degrees above the horizontal.
const BEAM_SLANT_DEGREES: float = 38.0

@export var profile: Hd2dSceneryProfile
## 2D-map rects that in-field debris must avoid (set before build()). The
## Sanctuary town passes its buildings' art rects: the 2D buttons hide
## anything behind them, and a prop peeking out reads as clutter.
var keep_out: Array[Rect2] = []
## The host stands a gatehouse (GateVisual) on every GOAL cell, so no ruins are
## built there (set before build()).
var has_gatehouses: bool = false

var _camera: Camera3D
var _sun: DirectionalLight3D = null
var _mirror: PlanarReflection = null
var _shafts: ShaderMaterial = null
var _follow: Camera2D
## Fixed 2D rect to frame instead of following a Camera2D (frame_rect()).
var _frame: Rect2 = Rect2()
var _z_stretch: float = 1.0
var _dynamic_root: Node3D = null
var _cols: int = 0
var _rows: int = 0
var _cell: float = 64.0
var _lane: Dictionary = {}        # Vector2i -> true: path cells plus off-map run-outs
var _landmarks: Array[Vector2i] = []
## GOAL cells left free for the host's gatehouses (has_gatehouses).
var _gatehouses: Array[Vector2i] = []
var _blocked: Array[Vector2i] = []
var _rng := RandomNumberGenerator.new()
## Kit-model choices (variant, yaw) and the debris pass draw from their own
## stream so enabling kit meshes never shifts the main layout.
var _kit_rng := RandomNumberGenerator.new()
var _material_cache: Dictionary = {}
## Painted trees and undergrowth of this build, by kind, drawn as one MultiMesh each:
## kind -> transforms, and kind -> tints.
var _plants: Dictionary[StringName, Array] = {}
var _plant_tints: Dictionary[StringName, Array] = {}
## The forest has its own stream too, so planting one never moves anything else.
var _forest_rng := RandomNumberGenerator.new()
## Feet of the spires, crystals and campfires (2D px), which the forest leaves in view.
## Ground (2D-map px) under each log, stump and mushroom clump of this build.
var _debris_rects: Array[Rect2] = []
var _tall_props: PackedVector2Array = PackedVector2Array()
var _kit_mesh_cache: Dictionary = {}  # PackedScene path -> Mesh
## Atmosphere pass: cloud-shadow decal pair, campfire lights, clock.
var _clouds: Array[Decal] = []
var _cloud_tile: float = 0.0
var _fires: Array[OmniLight3D] = []
var _time: float = 0.0
## Smooth ground height (ADR-0044); null = flat ground, as before terrain.
var _terrain: TerrainSurface = null


## Builds the whole layer for a grid. `cells` is GridConfig.cells
## (Vector2i -> Grid.CellType). Call once; calling again rebuilds from scratch.
## Container for objects other systems place in this world (3D tower models,
## ADR-0043). build() keeps it: a mission retry rebuilds the scenery while
## placed towers persist, and freeing their models left them invisible.
func get_dynamic_root() -> Node3D:
	if _dynamic_root == null or not is_instance_valid(_dynamic_root):
		_dynamic_root = Node3D.new()
		_dynamic_root.name = "Dynamic"
		add_child(_dynamic_root)
	return _dynamic_root


func build(cols: int, rows: int, cell_size: float, cells: Dictionary) -> void:
	if profile == null:
		push_error("[Hd2dScenery] no profile assigned -- scenery not built")
		return
	for err: String in profile.validate():
		push_error("[Hd2dScenery] profile: " + err)
	for child: Node in get_children():
		if child == _dynamic_root:
			continue
		# Detach now so the rebuilt nodes keep their plain names ("Ground", ...).
		remove_child(child)
		child.queue_free()
	_material_cache.clear()
	_clouds.clear()
	_fires.clear()
	_plants.clear()
	_plant_tints.clear()
	_tall_props.clear()
	_debris_rects.clear()
	_mirror = null
	_shafts = null
	_cols = cols
	_rows = rows
	_cell = cell_size
	_z_stretch = 1.0 / sin(deg_to_rad(profile.camera_pitch_deg))
	_rng.seed = profile.rng_seed
	_kit_rng.seed = profile.rng_seed + 7919
	_forest_rng.seed = profile.rng_seed + 104729
	_classify(cells)
	_build_camera_and_light()
	_build_ground()
	_build_grass()
	_build_flowers()
	_build_bushes()
	_build_trees()
	if profile.fence_along_top:
		_build_fence()
	if profile.ruins_at_landmarks:
		_build_ruins()
	_build_rocks()
	# Mission-specific dressing (2026-10-11). Built last so the shared scatter
	# above keeps its RNG sequence, and with it The Gap's exact layout.
	_build_lane_edges()
	_build_spires()
	_build_crystals()
	_build_debris()
	# Atmosphere pass (2026-10-15), after everything that draws from _rng.
	_build_bank_debris()
	_build_campfires()
	if _painted():
		# Painted look (spec 2026-11-08): clean fills, so no pixel-stepped cloud
		# shadows or floating motes; every remaining textured prop is repainted.
		_paint_props()
		_plant_forest()
		_build_plants()
		_build_volumetric_light()
	else:
		_build_clouds()
		_build_motes()
	_build_weather()
	if profile.ambience != null:
		_play_ambience("MapAmbience", profile.ambience)
	# Last, once every material is final: one draw per kit model and skin.
	_merge_painted_props()
	_batch_kit_props()


## The 2D gameplay layer's light for this mission (ADR-0042 unit pass): a
## CanvasModulate named "UnitLight" under `canvas_host`, created on first use.
## It tints every CanvasItem on that canvas (units, towers, VFX) but not
## CanvasLayers such as the HUD.
static func apply_unit_light(canvas_host: Node, tint: Color) -> void:
	var light: CanvasModulate = canvas_host.get_node_or_null(^"UnitLight") as CanvasModulate
	if light == null:
		light = CanvasModulate.new()
		light.name = "UnitLight"
		canvas_host.add_child(light)
	light.color = tint


## Keeps the scenery camera locked to `camera` (call once after build()).
func follow_camera(camera: Camera2D) -> void:
	_follow = camera
	_sync_camera()


## Shows/hides the layer and hands the viewport camera to it (or releases it).
## MissionScene keeps the scenery inactive behind the mission-select screen.
func set_active(active: bool) -> void:
	visible = active
	if _camera != null:
		_camera.current = active


## Ground depth stretch (1 / sin(pitch)); 1.0 before build(). 3D towers use it
## to turn 2D aim directions into the angles the player sees (ADR-0043).
func get_z_stretch() -> float:
	return _z_stretch


## Grass bend (living scenery, 2026-12-11): the painted tuft materials whose
## blades lean away from monsters and the hero (painted_prop.gdshader benders).
const GRASS_BEND_MATERIALS: Array[String] = ["painted:tuft", "painted:lane_tuft"]
## Most pushers the shader reads (its MAX_BENDERS); extra points are ignored.
const MAX_GRASS_BENDERS: int = 24
## Reach of each pusher in cells: tufts closer than this lean away.
const GRASS_BEND_RADIUS_CELLS: float = 1.2


## Pushes the painted grass away from `points` (flat-map positions, most
## important first; at most MAX_GRASS_BENDERS are used). Call every frame;
## an empty array lets the grass stand back up. No-op on non-painted maps.
func set_grass_benders(points: PackedVector2Array) -> void:
	var packed: PackedVector4Array = grass_bender_uniforms(points)
	for key: String in GRASS_BEND_MATERIALS:
		var mat := _material_cache.get(key) as ShaderMaterial
		if mat == null:
			continue
		mat.set_shader_parameter(&"bender_count", packed.size())
		if not packed.is_empty():
			mat.set_shader_parameter(&"benders", packed)


## The shader's bender array for `points`: (world x, world z, radius, 0) each,
## capped at MAX_GRASS_BENDERS.
func grass_bender_uniforms(points: PackedVector2Array) -> PackedVector4Array:
	var out := PackedVector4Array()
	var radius: float = _cell * GRASS_BEND_RADIUS_CELLS
	for i: int in mini(points.size(), MAX_GRASS_BENDERS):
		var w: Vector3 = to_world(points[i]) if not is_inside_tree() else to_global(to_world(points[i]))
		out.append(Vector4(w.x, w.z, radius, 0.0))
	return out


## 2D map position -> scenery world position (ground stretched, see class doc).
## `height` is absolute (2D px above flat ground); see _on_ground() for props.
func to_world(p2d: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(p2d.x, height, p2d.y * _z_stretch)


## Where a scenery point shows in this scenery's viewport, in pixels.
## Example: scenery.to_screen(scenery.to_world(Vector2(200, 120), 10.0))
func to_screen(world: Vector3) -> Vector2:
	return _camera.unproject_position(world) if _camera != null else Vector2(world.x, world.z / _z_stretch)


## Terrain for the next build() (spec 2026-11-07-3d-terrain §6). null = flat.
## Example: scenery.set_terrain(TerrainSurface.from_config(config, TerrainTuning.load_default()))
func set_terrain(surface: TerrainSurface) -> void:
	_terrain = surface


func get_terrain() -> TerrainSurface:
	return _terrain


## Ground height (2D px) under 2D point `p`; 0 without terrain.
func ground_height(p2d: Vector2) -> float:
	return _terrain.height_at(p2d) if _terrain != null else 0.0


## How far up the screen the ground at `p` is drawn (h × cos(pitch)); 0 without terrain.
func screen_lift(p2d: Vector2) -> float:
	if _terrain == null or profile == null:
		return 0.0
	return _terrain.screen_lift(p2d, profile.camera_pitch_deg)


## The ground point drawn at flat-map point `p` (height-aware picking); `p` itself without terrain.
func screen_to_ground(p: Vector2) -> Vector2:
	if _terrain == null or profile == null:
		return p
	return _terrain.screen_to_ground(p, profile.camera_pitch_deg)


## to_world() for dressing: `height` is above the ground surface at `p`.
func _on_ground(p2d: Vector2, height: float = 0.0) -> Vector3:
	return to_world(p2d, height + ground_height(p2d))


func _process(delta: float) -> void:
	_sync_camera()
	_time += delta
	_animate_atmosphere()


func _sync_camera() -> void:
	if _camera == null:
		return
	var centre: Vector2
	if _frame.size.y > 0.0:
		_camera.size = _frame.size.y
		centre = _frame.get_center()
	elif _follow != null and is_instance_valid(_follow):
		var zoom: float = maxf(_follow.zoom.y, 0.001)
		_camera.size = get_viewport().get_visible_rect().size.y / zoom
		centre = _follow.get_screen_center_position()
	else:
		return
	var basis := Basis(Vector3.RIGHT, -deg_to_rad(profile.camera_pitch_deg))
	_camera.global_transform = Transform3D(basis, to_world(centre) + basis.z * CAMERA_DISTANCE)
	_sync_depth_effects()
	if _mirror != null:
		_mirror.sync()


## Haze and tilt-shift are depth based. The ground's depth grows by
## cot(pitch) per px up the screen, so the screen's top edge sits
## `reach` beyond the centre; both effects are placed as fractions of it
## and follow zoom.
func _sync_depth_effects() -> void:
	var reach: float = _camera.size * 0.5 / tan(deg_to_rad(profile.camera_pitch_deg))
	var env: Environment = _camera.environment
	if env.fog_enabled:
		env.fog_depth_begin = CAMERA_DISTANCE - reach * 0.2
		env.fog_depth_end = CAMERA_DISTANCE + reach * 1.1
	var attr := _camera.attributes as CameraAttributesPractical
	if attr != null:
		attr.dof_blur_far_distance = CAMERA_DISTANCE + reach * 0.55
		attr.dof_blur_far_transition = reach * 0.45
		attr.dof_blur_near_distance = CAMERA_DISTANCE - reach * 0.7
		attr.dof_blur_near_transition = reach * 0.3


## Frames a fixed 2D map rect instead of following a Camera2D -- for a
## scenery rendered into its own SubViewport behind a UI (the Sanctuary
## diorama). The viewport's aspect must match `rect`'s.
func frame_rect(rect: Rect2) -> void:
	_follow = null
	_frame = rect
	_sync_camera()


# --- Layout ---------------------------------------------------------------

func _classify(cells: Dictionary) -> void:
	_lane.clear()
	_landmarks.clear()
	_blocked.clear()
	for c: Vector2i in cells:
		var t: int = cells[c]
		if t == Grid.CellType.PATH:
			_lane[c] = true
		elif t == Grid.CellType.SPAWN or t == Grid.CellType.GOAL:
			_landmarks.append(c)
		elif t == Grid.CellType.BLOCKED:
			_blocked.append(c)
	_gatehouses.clear()
	if has_gatehouses:
		_gatehouses.assign(_landmarks.filter(func(c: Vector2i) -> bool: return cells[c] == Grid.CellType.GOAL))
	# Run the road off the map past each landmark that sits on the grid edge,
	# so monsters visibly arrive from (and leave into) the world beyond.
	for lm: Vector2i in _landmarks:
		var out := Vector2i.ZERO
		if lm.x == 0: out = Vector2i(-1, 0)
		elif lm.x == _cols - 1: out = Vector2i(1, 0)
		elif lm.y == 0: out = Vector2i(0, -1)
		elif lm.y == _rows - 1: out = Vector2i(0, 1)
		if out != Vector2i.ZERO:
			for i in range(1, MARGIN_CELLS + 1):
				_lane[lm + out * i] = true


func _cell_center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * _cell


## True where dressing may stand: off the road (with a lip margin) and off the
## flagstone landmarks.
func _is_open_ground(p: Vector2) -> bool:
	var c := Vector2i(floori(p.x / _cell), floori(p.y / _cell))
	if _lane.has(c):
		return false
	for lm: Vector2i in _landmarks:
		if p.distance_to(_cell_center(lm)) < _cell * (profile.landmark_radius_cells + 0.1):
			return false
	if _terrain != null and _terrain.is_water(p):
		return false
	var local: Vector2 = p - Vector2(c) * _cell
	var lip: float = _cell * 0.16
	if (_lane.has(c + Vector2i.RIGHT) and _cell - local.x < lip) or (_lane.has(c + Vector2i.LEFT) and local.x < lip) \
			or (_lane.has(c + Vector2i.DOWN) and _cell - local.y < lip) or (_lane.has(c + Vector2i.UP) and local.y < lip):
		return false
	return true


func _in_grid(p: Vector2) -> bool:
	return p.x >= 0.0 and p.y >= 0.0 and p.x < _cols * _cell and p.y < _rows * _cell


## Low-frequency patchiness so grass gathers in clumps like the reference.
func _patch(p: Vector2) -> float:
	var v: float = sin(p.x * 0.011 + 1.3) * cos(p.y * 0.014 - 0.4) * 0.6 + sin(p.x * 0.004 + p.y * 0.006) * 0.5 + 0.35
	return clampf(v, 0.0, 1.0)


func _random_point(margin_px: float) -> Vector2:
	return Vector2(_rng.randf_range(-margin_px, _cols * _cell + margin_px), _rng.randf_range(-margin_px, _rows * _cell + margin_px))


# --- Camera, light, ground ------------------------------------------------

func _build_camera_and_light() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = profile.background_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = profile.ambient_color
	env.ambient_light_energy = profile.ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = profile.exposure
	env.ssao_enabled = true
	env.ssao_radius = 12.0
	env.ssao_intensity = 1.6
	env.adjustment_enabled = true
	env.adjustment_saturation = profile.saturation
	env.adjustment_contrast = profile.contrast
	if profile.bloom > 0.0:
		# 3D-only bloom: the scenery's own Environment, never Viewport HDR 2D
		# (forbidden, see technical-preferences.md).
		env.glow_enabled = true
		env.glow_intensity = profile.bloom
		# Painted: only what gives off light blooms (sunlit ground stays below 1), wide and soft.
		env.glow_hdr_threshold = 1.0 if _painted() else 0.85
		if _painted():
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
			for level: int in 7:
				env.set_glow_level(level, [0.0, 0.6, 1.0, 1.0, 0.7, 0.3, 0.0][level])
	if profile.grade_shadows != Color.WHITE or profile.grade_highlights != Color.WHITE or profile.grade_vibrance != 0.0:
		env.adjustment_color_correction = ColorGrade.lut(profile.grade_shadows, profile.grade_highlights, profile.grade_vibrance)
	if profile.haze_strength > 0.0:
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_density = profile.haze_strength * (PAINTED_HAZE_SCALE if _painted() else 1.0)
		env.fog_light_color = profile.haze_color
		env.fog_light_energy = 1.0
		env.fog_sky_affect = 0.0
		env.fog_depth_curve = 1.6

	_camera = Camera3D.new()
	_camera.name = "SceneryCamera"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.near = 1.0
	_camera.far = CAMERA_DISTANCE * 2.0
	_camera.cull_mask = RENDER_LAYER | SUN_LAYER
	_camera.environment = env
	if profile.tilt_shift > 0.0:
		var attr := CameraAttributesPractical.new()
		attr.dof_blur_far_enabled = true
		attr.dof_blur_near_enabled = true
		attr.dof_blur_amount = profile.tilt_shift * (PAINTED_TILT_SHIFT_SCALE if _painted() else 1.0)
		_camera.attributes = attr
	add_child(_camera)
	_camera.current = true

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = profile.sun_color
	sun.light_energy = profile.sun_energy
	sun.light_cull_mask = RENDER_LAYER
	# A Light3D is itself culled by the camera's cull_mask via its own `layers`
	# (live-found 2026-10-11: left on the default layer 1, the scenery camera
	# dropped its own sun and only ambient light reached the ground).
	sun.layers = SUN_LAYER
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = CAMERA_DISTANCE * 2.0
	# One shadow map, not the default 4 depth splits: the camera is
	# orthographic and the whole map sits at about the same depth, so splits
	# only redraw every prop into extra shadow maps (~200 draw calls on
	# the_foothills, no visible change; measured 2026-12-04).
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.rotation_degrees = profile.sun_rotation_deg
	add_child(sun)
	_sun = sun


func _build_ground() -> void:
	# Lane mask over the grid plus MARGIN_CELLS of border: R = dirt road,
	# G = round flagstone patch around each landmark.
	var mw: int = (_cols + MARGIN_CELLS * 2) * MASK_RES
	var mh: int = (_rows + MARGIN_CELLS * 2) * MASK_RES
	var img := Image.create(mw, mh, false, Image.FORMAT_RGBA8)
	for y in mh:
		for x in mw:
			var cell := Vector2i(floori(float(x) / MASK_RES) - MARGIN_CELLS, floori(float(y) / MASK_RES) - MARGIN_CELLS)
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / MASK_RES - Vector2(MARGIN_CELLS, MARGIN_CELLS)
			var g: float = 0.0
			for lm: Vector2i in _landmarks:
				var d: float = p.distance_to(Vector2(lm) + Vector2(0.5, 0.5))
				g = maxf(g, clampf((profile.landmark_radius_cells - d) * 2.0, 0.0, 1.0))
			img.set_pixel(x, y, Color(1.0 if _lane.has(cell) else 0.0, g, 0.0, 1.0))

	var mat := ShaderMaterial.new()
	if _painted():
		mat.shader = PAINTED_GROUND_SHADER
		mat.set_shader_parameter(&"lane_mask", ImageTexture.create_from_image(img))
		mat.set_shader_parameter(&"mask_origin", -Vector2(MARGIN_CELLS, MARGIN_CELLS) * _cell)
		mat.set_shader_parameter(&"mask_size", Vector2(_cols + MARGIN_CELLS * 2, _rows + MARGIN_CELLS * 2) * _cell)
		mat.set_shader_parameter(&"z_stretch", _z_stretch)
		mat.set_shader_parameter(&"tier_low", profile.painted_tier_low)
		mat.set_shader_parameter(&"tier_high", profile.painted_tier_high)
		mat.set_shader_parameter(&"side_shade", profile.painted_side_shade)
		mat.set_shader_parameter(&"patch_tint", profile.painted_patch_tint)
		mat.set_shader_parameter(&"lane_color", profile.painted_lane)
		mat.set_shader_parameter(&"wetness", 1.0 if profile.weather == "rain" else 0.0)
		mat.set_shader_parameter(&"stone_color", profile.painted_stone)
		mat.set_shader_parameter(&"level_height", TerrainTuning.load_default().height_per_level_cells * _cell)
		mat.set_shader_parameter(&"max_level", float(GridConfig.MAX_HEIGHT_LEVEL))
		mat.set_shader_parameter(&"rim_strength", profile.contour_strength)
		mat.set_shader_parameter(&"relief", profile.surface_relief)
		if _terrain != null and _terrain.water_bounds().size != Vector2.ZERO:
			mat.set_shader_parameter(&"water_y", _terrain.water_level())
			mat.set_shader_parameter(&"bank_color", profile.painted_lane.lerp(profile.painted_tier_low, 0.35).darkened(0.3))
		for part: String in ["grass", "dirt", "stone"]:
			mat.set_shader_parameter(StringName(part + "_surface"), surface_texture("flagstone" if part == "stone" else part))
		_finish_ground(mat)
		return
	mat.shader = GROUND_SHADER
	mat.set_shader_parameter(&"grass_tex", profile.ground_grass)
	mat.set_shader_parameter(&"dirt_tex", profile.ground_dirt)
	mat.set_shader_parameter(&"stone_tex", profile.ground_stone)
	mat.set_shader_parameter(&"lane_mask", ImageTexture.create_from_image(img))
	mat.set_shader_parameter(&"mask_origin", -Vector2(MARGIN_CELLS, MARGIN_CELLS) * _cell)
	mat.set_shader_parameter(&"mask_size", Vector2(_cols + MARGIN_CELLS * 2, _rows + MARGIN_CELLS * 2) * _cell)
	mat.set_shader_parameter(&"z_stretch", _z_stretch)
	mat.set_shader_parameter(&"texel_world", profile.ground_texel_px)
	mat.set_shader_parameter(&"lane_shimmer", profile.lane_shimmer)
	mat.set_shader_parameter(&"lane_scale", profile.lane_scale)

	_finish_ground(mat)


## Places the ground with `mat`: the terrain heightfield when there is
## terrain, else the flat overscanned plane.
func _finish_ground(mat: ShaderMaterial) -> void:
	if _terrain != null:
		_build_terrain_ground(mat)
		return
	var map := Vector2(_cols, _rows) * _cell
	var plane := PlaneMesh.new()
	# Generous overscan: the ortho view must never show the plane's edge.
	plane.size = Vector2(map.x + _cell * 24.0, (map.y + _cell * 24.0) * _z_stretch)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_own(mi)
	mi.position = to_world(map * 0.5)


## Heightfield ground (spec 2026-11-07-3d-terrain §6.1): one ArrayMesh over the
## grid plus MARGIN_CELLS at TERRAIN_VERTS_PER_CELL, ringed by a flat skirt to
## SKIRT_CELLS so the ortho view never sees an edge. Same ground material, with
## the height tint and slope rock switched on; a water surface over the rivers.
func _build_terrain_ground(mat: ShaderMaterial) -> void:
	if not _painted():
		var tint := GradientTexture1D.new()
		tint.use_hdr = true
		tint.gradient = profile.height_tint if profile.height_tint != null else Hd2dSceneryProfile.default_height_tint()
		mat.set_shader_parameter(&"height_tint", tint)
		mat.set_shader_parameter(&"height_max", maxf(_terrain.max_height(), 1.0))
		mat.set_shader_parameter(&"rock_slope", profile.rock_slope_threshold)
		mat.set_shader_parameter(&"slope_shade", profile.slope_shade)
		mat.set_shader_parameter(&"level_height", TerrainTuning.load_default().height_per_level_cells * _cell)
		mat.set_shader_parameter(&"contour_strength", profile.contour_strength)
	var xs: PackedFloat32Array = _terrain_axis(_cols)
	var zs: PackedFloat32Array = _terrain_axis(_rows)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j: int in zs.size():
		for i: int in xs.size():
			var p := Vector2(xs[i], zs[j])
			var skirt: bool = i == 0 or j == 0 or i == xs.size() - 1 or j == zs.size() - 1
			st.set_uv(p / _cell)
			st.add_vertex(to_world(p, 0.0 if skirt else ground_height(p)))
	var w: int = xs.size()
	for j: int in zs.size() - 1:
		for i: int in w - 1:
			var a: int = j * w + i
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + w)
			st.add_index(a + 1)
			st.add_index(a + w + 1)
			st.add_index(a + w)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_own(mi)
	_build_water()


## Vertex coordinates (2D px) along one axis: the skirt edge, then the grid
## plus margin at TERRAIN_VERTS_PER_CELL, then the far skirt edge.
func _terrain_axis(cells: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.append(-SKIRT_CELLS * _cell)
	var steps: int = (cells + MARGIN_CELLS * 2) * TERRAIN_VERTS_PER_CELL
	for k: int in steps + 1:
		out.append((float(k) / TERRAIN_VERTS_PER_CELL - MARGIN_CELLS) * _cell)
	out.append((cells + SKIRT_CELLS) * _cell)
	return out


## One flat water surface at the surface's water level over the rivers'
## bounding rect (spec §6.2); the ground pokes through it everywhere but the beds.
func _build_water() -> void:
	var bounds: Rect2 = _terrain.water_bounds()
	if bounds.size == Vector2.ZERO:
		return
	# Past the grid the surface clamps to the edge rows, so a river touching
	# the border keeps flowing through the margin: cover that too.
	bounds = bounds.grow(_cell * MARGIN_CELLS)
	var plane := PlaneMesh.new()
	plane.size = Vector2(bounds.size.x, bounds.size.y * _z_stretch)
	var mat := ShaderMaterial.new()
	mat.shader = PAINTED_WATER_SHADER if _painted() else WATER_SHADER
	mat.set_shader_parameter(&"water_color", profile.painted_water if _painted() else profile.water_color)
	mat.set_shader_parameter(&"z_stretch", _z_stretch)
	mat.set_shader_parameter(&"texel_world", profile.ground_texel_px)
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_own(mi)
	mi.position = to_world(bounds.get_center(), _terrain.water_level())
	if _painted() and profile.water_reflection > 0.0:
		_mirror = PlanarReflection.new()
		add_child(_mirror)
		_mirror.setup(_camera, _sun, _terrain.water_level())
	bind_reflection(mat)


## Lets a water material mirror the world; does nothing on a map without a mirror.
## Example: `scenery.bind_reflection(flood_material)`
func bind_reflection(mat: ShaderMaterial) -> void:
	if _mirror == null:
		return
	mat.set_shader_parameter(&"reflection", _mirror.get_texture())
	mat.set_shader_parameter(&"reflectivity", profile.water_reflection)
	# The sky in the water keeps the water's own hue, so a warm map keeps a blue river.
	mat.set_shader_parameter(&"sky_color", profile.painted_water.lightened(0.18))


## A packed PBR surface (normal xy, roughness, cavity) of generate_pbr_surfaces.py.
static func surface_texture(surface: String) -> Texture2D:
	return load(SURFACE_DIR + surface + ".png") as Texture2D


## Sunbeams over the map and a halo of lit air around every fire and crystal, as one
## full-screen additive pass. It sits on the sun's layer so the water's mirror skips it.
func _build_volumetric_light() -> void:
	if profile.light_beams <= 0.0:
		return
	var mat := ShaderMaterial.new()
	mat.shader = SHAFTS_SHADER
	mat.render_priority = Material.RENDER_PRIORITY_MAX
	mat.set_shader_parameter(&"ceiling_px", BEAM_CEILING)
	mat.set_shader_parameter(&"drift", 0.0 if ReduceMotion.enabled() else 1.0)
	_shafts = mat
	_aim_beams(profile.sun_color, profile.light_beams)
	_place_halos(profile.light_beams)
	var quad := MeshInstance3D.new()
	quad.name = "LightShafts"
	quad.mesh = QuadMesh.new()
	quad.material_override = mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)  # the shader places it: never cull
	_own(quad)
	quad.layers = SUN_LAYER


## Lines the sunbeams up with the sun as it stands now.
func _aim_beams(tint: Color, strength: float) -> void:
	var slant: float = deg_to_rad(BEAM_SLANT_DEGREES)
	_shafts.set_shader_parameter(&"to_sun", _sun.basis.z)
	_shafts.set_shader_parameter(&"streak", Vector2(signf(_sun.basis.z.x) * cos(slant), -sin(slant) * _z_stretch).normalized())
	_shafts.set_shader_parameter(&"tint", tint)
	_shafts.set_shader_parameter(&"strength", BEAM_STRENGTH * strength)


## A soft halo around every lamp, fire and crystal standing in the scenery.
func _place_halos(strength: float) -> void:
	var spots := PackedVector4Array()
	var colors := PackedVector3Array()
	for node: Node in find_children("*", "OmniLight3D", false, false):
		var lamp := node as OmniLight3D
		if spots.size() < HALO_LIMIT:
			spots.append(Vector4(lamp.position.x, lamp.position.y, lamp.position.z, lamp.omni_range * 0.6))
			var glow: Color = lamp.light_color * HALO_STRENGTH * strength
			colors.append(Vector3(glow.r, glow.g, glow.b))
	_shafts.set_shader_parameter(&"halo_count", spots.size())
	spots.resize(HALO_LIMIT)
	colors.resize(HALO_LIMIT)
	_shafts.set_shader_parameter(&"halo_at", spots)
	_shafts.set_shader_parameter(&"halo_color", colors)


## Paves the lanes (the Sanctuary's, which grow with the town): 1 a rough track to 5
## dressed stone; in between, the next stage's stones are being laid. Again after build().
func set_paving(stage: float) -> void:
	var ground := find_child("Ground", false, false) as MeshInstance3D
	if ground != null:
		(ground.material_override as ShaderMaterial).set_shader_parameter(&"paving", stage)


## Puts the built scenery in another light than its profile's (the Sanctuary's time of
## day). `halo`: strength of the halos around its lamps.
func set_daylight(time: TownTimeResource, halo: float) -> void:
	if _camera == null:
		return
	_sun.light_color = time.sun_color
	_sun.light_energy = time.sun_energy
	_sun.rotation_degrees = time.sun_rotation_deg
	var env: Environment = _camera.environment
	env.ambient_light_color = time.ambient_color
	env.ambient_light_energy = time.ambient_energy
	env.tonemap_exposure = time.exposure
	env.adjustment_saturation = time.saturation
	if _shafts != null:
		_aim_beams(time.sun_color, time.beams)
		_place_halos(halo)


# --- Cards ----------------------------------------------------------------

## Two quads crossed at 90 degrees, pivot at the bottom centre, UV.y = 0 on top.
static func cross_card_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var half: Vector3 = axis * w * 0.5
		var up := Vector3.UP * h
		var quad: Array[Vector3] = [-half + up, half + up, half, -half]
		var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[i])
			st.add_vertex(quad[i])
	return st.commit()


## One upright quad facing the scenery camera (which never yaws), pivot at
## the bottom centre. For wide cards a crossed pair would show as an X.
static func facing_card_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad: Array[Vector3] = [Vector3(-w * 0.5, h, 0), Vector3(w * 0.5, h, 0), Vector3(w * 0.5, 0, 0), Vector3(-w * 0.5, 0, 0)]
	var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.add_vertex(quad[i])
	return st.commit()


func _card_material(tex: Texture2D, sway: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CARD_SHADER
	mat.set_shader_parameter(&"card_texture", tex)
	mat.set_shader_parameter(&"sway_amount", sway)
	return mat


func _scatter(node_name: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D], colors: Array[Color]) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	_own(mmi)


func _build_grass() -> void:
	var cards: Array[Texture2D] = profile.grass_cards
	var per_card: Array = []
	for i in cards.size():
		per_card.append({"x": [] as Array[Transform3D], "c": [] as Array[Color]})
	var margin: float = _cell * MARGIN_CELLS
	var area: float = (_cols * _cell + margin * 2.0) * (_rows * _cell + margin * 2.0)
	var tries: int = int(area / (_cell * _cell) * profile.grass_per_cell)
	for i in tries:
		var p: Vector2 = _random_point(margin)
		var density: float = pow(_patch(p), 1.6)
		if _in_grid(p):
			density *= profile.grass_inner_factor
		if _rng.randf() > density or not _is_open_ground(p):
			continue
		var k: int = _rng.randi() % cards.size()
		var s: float = _rng.randf_range(0.75, 1.3)
		var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.85, 1.2), s))
		per_card[k]["x"].append(Transform3D(b, _on_ground(p)))
		var v: float = _rng.randf_range(0.66, 0.95)
		per_card[k]["c"].append(Color(v * profile.grass_tint.r, v * profile.grass_tint.g, v * profile.grass_tint.b))
	for k in cards.size():
		var tex: Texture2D = cards[k]
		var h: float = profile.grass_height_px * float(tex.get_height()) / 64.0
		var w: float = h * float(tex.get_width()) / float(tex.get_height())
		if _painted():
			_scatter("Grass%d" % k, tuft_mesh(h * 0.8), _painted_mat("tuft", profile.painted_tuft_top,
					profile.painted_tuft_bottom, h * 0.8), per_card[k]["x"], per_card[k]["c"])
		else:
			_scatter("Grass%d" % k, cross_card_mesh(w, h), _card_material(tex, profile.grass_sway_px), per_card[k]["x"], per_card[k]["c"])


func _build_flowers() -> void:
	if profile.flower_card == null:
		return
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var tries: int = int(_cols * _rows * profile.flowers_per_cell)
	for i in tries:
		var p: Vector2 = _random_point(_cell)
		if not _is_open_ground(p):
			continue
		var yaw: float = _rng.randf() * TAU
		# Painted: a fifth of the blooms, so they accent rather than speckle.
		if _painted() and i % 5 != 0:
			continue
		xforms.append(Transform3D(Basis(Vector3.UP, yaw), _on_ground(p)))
		colors.append(Color.WHITE)
	if _painted():
		# Painted flowers: tiny blooms in a few soft colours.
		var blooms: Array[Color] = [Color(1.0, 0.72, 0.85), Color(1.0, 0.9, 0.45), Color(0.72, 0.78, 1.0)]
		for i in colors.size():
			colors[i] = blooms[i % blooms.size()]
		var bloom := SphereMesh.new()
		bloom.radius = 3.0
		bloom.height = 4.5
		bloom.radial_segments = 8
		bloom.rings = 4
		_scatter("Flowers", bloom, _painted_mat("bloom", Color.WHITE, Color(0.85, 0.85, 0.85), 4.0), xforms, colors)
		return
	_scatter("Flowers", cross_card_mesh(16.0, 12.0), _card_material(profile.flower_card, 1.5), xforms, colors)


func _build_bushes() -> void:
	if profile.bush_card == null:
		return
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var placed: int = 0
	var guard: int = 0
	while placed < profile.bush_count and guard < profile.bush_count * 30:
		guard += 1
		var p: Vector2 = _random_point(_cell * 2.0)
		# Shrubs hug the map edge and the blocked border, out of the field.
		var c := Vector2i(floori(p.x / _cell), floori(p.y / _cell))
		if _in_grid(p) and not _blocked.has(c):
			continue
		if not _is_open_ground(p):
			continue
		var s: float = _rng.randf_range(0.8, 1.3)
		_rng.randf()  # was the card's yaw; still drawn so later scatter keeps its RNG sequence
		xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), _on_ground(p)))
		var v: float = _rng.randf_range(0.8, 1.0)
		colors.append(Color(v, v, v))
		placed += 1
	if _painted():
		_scatter("Bushes", _bush_mesh(), _leaf_mat(), xforms, colors)
		return
	_scatter("Bushes", facing_card_mesh(64.0, 44.0), _card_material(profile.bush_card, 1.0), xforms, colors)


# --- Trees ----------------------------------------------------------------

## Tree spots: the blocked border (not in front of the road's run-outs) and
## the strip just below the map, whose canopies rise into view.
func _tree_spots(count: int) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var guard: int = 0
	while spots.size() < count and guard < count * 40:
		guard += 1
		var p: Vector2
		if _rng.randf() < 0.55 and not _blocked.is_empty():
			var c: Vector2i = _blocked[_rng.randi() % _blocked.size()]
			p = _cell_center(c) + Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-12, 12))
		else:
			p = Vector2(_rng.randf_range(-_cell, (_cols + 1) * _cell), _rng.randf_range(_rows * _cell + 10.0, (_rows + 1.5) * _cell))
		if not _is_open_ground(p) or not _clear_above(p, 150.0, _cell * 0.5):
			continue
		var crowded := false
		for q: Vector2 in spots:
			if q.distance_to(p) < _cell * 1.4:
				crowded = true
				break
		if not crowded:
			spots.append(p)
	return spots


func _build_trees() -> void:
	var spots: Array[Vector2] = _tree_spots(profile.broadleaf_count + profile.pine_count)
	for i in spots.size():
		var s: float = _rng.randf_range(0.85, 1.25)
		if i < profile.pine_count and profile.pine_card != null:
			_build_pine(spots[i], s)
		else:
			_build_broadleaf(spots[i], s)


func _std_material(tex: Texture2D, triplanar_scale: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%s" % [tex.resource_path, triplanar_scale]
	if _material_cache.has(key):
		return _material_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 1.0
	if triplanar_scale > 0.0:
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * triplanar_scale
	_material_cache[key] = m
	return m


func _billboard_material(tex: Texture2D, shade: float) -> StandardMaterial3D:
	var key := "bb|%s|%.2f" % [tex.resource_path, shade]
	if _material_cache.has(key):
		return _material_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color(shade, shade, shade * 0.92) * profile.foliage_tint
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.roughness = 1.0
	_material_cache[key] = m
	return m


func _build_broadleaf(p2d: Vector2, s: float) -> void:
	if _painted():
		_plant(&"Trees", p2d, s)
		return
	var tree := Node3D.new()
	tree.name = "Tree"
	add_child(tree)
	tree.position = _on_ground(p2d)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 6.0 * s
	trunk.bottom_radius = 10.0 * s
	trunk.height = 64.0 * s
	trunk.radial_segments = 7
	var tm := MeshInstance3D.new()
	tm.mesh = trunk
	tm.material_override = _std_material(profile.bark, 0.04)
	tm.layers = RENDER_LAYER
	tree.add_child(tm)
	tm.position = Vector3(0, trunk.height * 0.5, 0)
	# Canopy: overlapping camera-facing leaf clumps on a rough dome.
	for i in 16:
		var q := QuadMesh.new()
		var size: float = _rng.randf_range(42.0, 62.0) * s
		q.size = Vector2(size, size)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		var tex: Texture2D = profile.leaf_cards[_rng.randi() % profile.leaf_cards.size()]
		mi.material_override = _billboard_material(tex, snappedf(_rng.randf_range(0.62, 0.92), 0.05))
		mi.layers = RENDER_LAYER
		tree.add_child(mi)
		var a: float = _rng.randf() * TAU
		var r: float = _rng.randf_range(0.0, 34.0) * s
		mi.position = Vector3(cos(a) * r, 66.0 * s + _rng.randf_range(-10.0, 38.0) * s - r * 0.4, sin(a) * r)


func _build_pine(p2d: Vector2, s: float) -> void:
	var h: float = 150.0 * s
	if _painted():
		_plant(&"Pines", p2d, s)
		return
	if not profile.kit_pines.is_empty():
		var kit: MeshInstance3D = _kit_instance(_kit_pick(profile.kit_pines), null)
		kit.name = "Pine"
		var size: Vector3 = kit.mesh.get_aabb().size
		var k: float = h / size.y
		# Kenney pines are slender; widen a little to match the reference's
		# full-bodied conifers.
		kit.scale = Vector3(k * 1.25, k, k * 1.25)
		kit.position = _on_ground(p2d)
		kit.rotation.y = _kit_rng.randf() * TAU
		return
	var q := QuadMesh.new()
	var tex: Texture2D = profile.pine_card
	q.size = Vector2(h * float(tex.get_width()) / float(tex.get_height()), h)
	q.center_offset = Vector3(0, h * 0.5, 0)
	var mi := MeshInstance3D.new()
	mi.name = "Pine"
	mi.mesh = q
	var m: StandardMaterial3D = _billboard_material(tex, 0.9).duplicate()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mi.material_override = m
	_own(mi)
	mi.position = _on_ground(p2d)


# --- Painted-vector dressing (spec 2026-11-08-painted-vector-style-design) ----

func _painted() -> bool:
	return profile != null and profile.art_style == "painted"


## Shared painted-prop material per key: a fill from `bottom` to `top` over
## `grad_height` local units starting at `grad_bottom`, banded light.
func _painted_mat(key: String, top: Color, bottom: Color, grad_height: float, grad_bottom: float = 0.0) -> ShaderMaterial:
	var cache_key := "painted:%s" % key
	if _material_cache.has(cache_key):
		return _material_cache[cache_key]
	var m := ShaderMaterial.new()
	m.shader = PAINTED_PROP_SHADER
	m.set_shader_parameter(&"top_color", top)
	m.set_shader_parameter(&"bottom_color", bottom)
	m.set_shader_parameter(&"grad_height", grad_height)
	m.set_shader_parameter(&"grad_bottom", grad_bottom)
	# Leaves and stone get relief; tufts and blooms are too small to show any.
	if key in ["leaf", "pine", "baked"] or key.begins_with("from|"):
		m.set_shader_parameter(&"surface", surface_texture("rock" if key.begins_with("from|") else "leaf"))
		m.set_shader_parameter(&"relief", profile.surface_relief)
	_material_cache[cache_key] = m
	return m


## Repaints every prop still using a textured StandardMaterial3D (kit rocks,
## ruins, fence, spires, debris): a painted fill from the texture's average
## colour. Glowing materials (crystals, fires) and tower models are left alone.
func _paint_props() -> void:
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		if _dynamic_root != null and _dynamic_root.is_ancestor_of(node):
			continue
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.material_override != null:
			if mi.material_override is StandardMaterial3D and not (mi.material_override as StandardMaterial3D).emission_enabled:
				mi.material_override = _painted_from(mi.material_override as StandardMaterial3D)
			continue
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(i)
			if m is StandardMaterial3D and not (m as StandardMaterial3D).emission_enabled:
				mi.set_surface_override_material(i, _painted_from(m as StandardMaterial3D))


func _painted_from(src: StandardMaterial3D) -> ShaderMaterial:
	var key := "from|%d" % src.get_instance_id()
	if _material_cache.has(key):
		return _material_cache[key]
	var col: Color = src.albedo_color
	if src.albedo_texture != null:
		col *= _texture_average(src.albedo_texture)
	var m: ShaderMaterial = _painted_mat(key, col.lightened(0.28), col.darkened(0.12), 40.0, 0.0)
	m.set_shader_parameter(&"world_gradient", true)
	return m


func _texture_average(tex: Texture2D) -> Color:
	var key := "avg|%s" % tex.resource_path
	if _material_cache.has(key):
		return _material_cache[key]
	var img: Image = tex.get_image()
	var avg := Color(0.6, 0.6, 0.6)
	if img != null:
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.resize(4, 4, Image.INTERPOLATE_BILINEAR)
		var sum := Color(0, 0, 0, 0)
		for y in 4:
			for x in 4:
				sum += img.get_pixel(x, y)
		avg = sum / 16.0
		avg.a = 1.0
	_material_cache[key] = avg
	return avg


## A painted grass tuft: three thin leaning blades, pivot at the base.
static func tuft_mesh(h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k: int in 3:
		var a: float = TAU * k / 3.0 + 0.4
		var lean := Vector3(cos(a), 0.0, sin(a)) * h * 0.35
		var side := Vector3(-sin(a), 0.0, cos(a)) * h * 0.14
		var base := Vector3(cos(a), 0.0, sin(a)) * h * 0.06
		for tri: Array in [[base - side, base + side, lean + Vector3(0, h, 0)]]:
			for v: Vector3 in tri:
				st.set_color(Color.WHITE)
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	return mesh


# --- Instanced plants (2026-12-27) ----------------------------------------

## Notes one plant of `kind` for _build_plants(). Its tint and facing come from
## the forest's stream.
func _plant(kind: StringName, p2d: Vector2, size: float) -> void:
	if not _plants.has(kind):
		_plants[kind] = [] as Array[Transform3D]
		_plant_tints[kind] = [] as Array[Color]
	var facing := Basis(Vector3.UP, _forest_rng.randf() * TAU)
	_plants[kind].append(Transform3D(facing.scaled(Vector3.ONE * size), _on_ground(p2d)))
	var light: float = _forest_rng.randf_range(0.82, 1.06)
	_plant_tints[kind].append(Color(light * _forest_rng.randf_range(0.94, 1.06), light, light * _forest_rng.randf_range(0.92, 1.04)))


## One MultiMesh per kind of plant, however many there are: one draw each, and one
## more in the shadow map. Sizes are uniform, so the instances light correctly.
func _build_plants() -> void:
	for kind: StringName in _plants:
		var mesh: Mesh = null
		var mat: Material = _painted_mat("baked", Color.WHITE, Color.WHITE, 1.0)
		match kind:
			&"Trees":
				mesh = _painted_tree_mesh([Vector4(0, 74, 0, 38), Vector4(18, 92, 8, 28), Vector4(-16, 88, -6, 26)])
			&"TallTrees":
				mesh = _painted_tree_mesh([Vector4(0, 66, 0, 30), Vector4(6, 88, 4, 27), Vector4(-3, 106, -2, 19)])
			&"Pines":
				mesh = _painted_pine_mesh(PINE_HEIGHT_PX)
			&"Undergrowth":
				mesh = _bush_mesh()
				mat = _leaf_mat()
		_scatter(kind, mesh, mat, _plants[kind], _plant_tints[kind])


## Where the trees and pines of this build stand (undergrowth left out).
func tree_transforms() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for kind: StringName in _plants:
		if kind != &"Undergrowth":
			out.append_array(_plants[kind])
	return out


## The woods around the map: trees, saplings and undergrowth on the blocked border and
## past it, never on or in front of ground that is walked or built on. A tree
## grows only as tall as fits below that ground on screen, so the edge of the woods
## steps down toward the field.
func _plant_forest() -> void:
	if profile.forest_per_cell <= 0.0:
		return
	var pine_share: float = float(profile.pine_count) / maxf(1.0, profile.pine_count + profile.broadleaf_count)
	var feet: PackedVector3Array = PackedVector3Array()  # x, y, size
	for kind: StringName in _plants:
		for xf: Transform3D in _plants[kind]:
			feet.append(Vector3(xf.origin.x, xf.origin.z / _z_stretch, xf.basis.get_scale().x))
	var foreshorten: float = cos(deg_to_rad(profile.camera_pitch_deg))
	for y: int in range(0, _rows + ceili(FOREST_BELOW_CELLS)):
		for x: int in range(-MARGIN_CELLS, _cols + MARGIN_CELLS):
			var c := Vector2i(x, y)
			if x >= 0 and y >= 0 and x < _cols and y < _rows and not _blocked.has(c):
				continue
			var wanted: float = profile.forest_per_cell * 2.0  # trees and undergrowth alike
			var tries: int = int(wanted) + (1 if _forest_rng.randf() < wanted - floorf(wanted) else 0)
			for k: int in tries:
				var p: Vector2 = (Vector2(c) + Vector2(_forest_rng.randf(), _forest_rng.randf())) * _cell
				var size: float = _forest_rng.randf_range(0.7, 1.25)
				var is_pine: bool = _forest_rng.randf() < pine_share
				var tall: bool = _forest_rng.randf() < 0.4
				# Clearings, so it reads as woods and not as a hedge.
				if _forest_rng.randf() > 0.35 + _patch(p) or p.y > (_rows + FOREST_BELOW_CELLS) * _cell \
						or not _is_open_ground(p) or _near_tall_prop(p) or _near_gate(p):
					continue
				if k % 2 == 1:
					_plant(&"Undergrowth", p, size * 0.6)
					continue
				var room: float = _room_above(p, FOREST_CROWN_PX) / foreshorten
				size = minf(size, room / (PINE_HEIGHT_PX if is_pine else TREE_HEIGHT_PX))
				if size < FOREST_MIN_SIZE or _is_crowded(p, size, feet):
					continue
				feet.append(Vector3(p.x, p.y, size))
				_plant(&"Pines" if is_pine else (&"TallTrees" if tall else &"Trees"), p, size)


## How far up the screen (2D px) from `p` the ground stays free of lanes, gates and
## the field, across `half_width` to both sides; at most two cells and a half.
func _room_above(p: Vector2, half_width: float) -> float:
	var step: float = _cell * 0.125
	var room: float = 0.0
	while room < _cell * 2.5:
		for x: float in [p.x - half_width, p.x, p.x + half_width]:
			var c := Vector2i(floori(x / _cell), floori((p.y - room) / _cell))
			if _lane.has(c) or _landmarks.has(c) or (_in_grid(Vector2(x, p.y - room)) and not _blocked.has(c)):
				return maxf(0.0, room - step)
		room += step
	return room


func _near_tall_prop(p: Vector2) -> bool:
	for q: Vector2 in _tall_props:
		# In front of one is worse than behind it.
		var gap: Vector2 = p - q
		if absf(gap.x) < _cell * 0.6 and gap.y > -_cell * 0.3 and gap.y < _cell * 1.4:
			return true
	return false


## At a gate's pillars, or in front of them.
func _near_gate(p: Vector2) -> bool:
	for lm: Vector2i in _landmarks:
		var gap: Vector2 = p - _cell_center(lm)
		if absf(gap.x) < _cell * 1.2 and gap.y > -_cell * 1.2 and gap.y < _cell * 2.4:
			return true
	return false


func _is_crowded(p: Vector2, size: float, feet: PackedVector3Array) -> bool:
	for foot: Vector3 in feet:
		var apart: float = _cell * FOREST_SPACING_CELLS * (size + foot.z) * 0.5
		if Vector2(foot.x, foot.y).distance_squared_to(p) < apart * apart:
			return true
	return false


## A painted tree at size 1: a trunk under `blobs` of leaves (x, y, z, radius).
func _painted_tree_mesh(blobs: Array[Vector4]) -> ArrayMesh:
	var root := Node3D.new()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 6.0
	trunk.bottom_radius = 9.0
	trunk.height = 56.0
	trunk.radial_segments = 8
	_part(root, trunk, _painted_mat("trunk", profile.painted_trunk, profile.painted_trunk.darkened(0.35), 56.0, -28.0),
			Vector3(0, 28.0, 0))
	for blob: Vector4 in blobs:
		var leaves := SphereMesh.new()
		leaves.radius = blob.w
		leaves.height = blob.w * 1.7
		leaves.radial_segments = 16
		leaves.rings = 8
		_part(root, leaves, _leaf_mat(), Vector3(blob.x, blob.y, blob.z))
	return _merged_mesh(root)


## A painted pine `h` px tall.
func _painted_pine_mesh(h: float) -> ArrayMesh:
	var root := Node3D.new()
	var leaf: ShaderMaterial = _painted_mat("pine", profile.painted_leaf_top.darkened(0.12),
			profile.painted_leaf_bottom.darkened(0.2), h * 0.36, -h * 0.18)
	for k: int in 3:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = h * (0.3 - k * 0.06)
		cone.height = h * 0.36
		cone.radial_segments = 10
		_part(root, cone, leaf, Vector3(0, h * (0.3 + k * 0.22), 0))
	var trunk := CylinderMesh.new()
	trunk.top_radius = h * 0.03
	trunk.bottom_radius = h * 0.045
	trunk.height = h * 0.3
	_part(root, trunk, _painted_mat("trunk", profile.painted_trunk, profile.painted_trunk.darkened(0.35), 56.0, -28.0),
			Vector3(0, h * 0.15, 0))
	return _merged_mesh(root)


static func _part(root: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	root.add_child(mi)
	mi.position = at


func _leaf_mat() -> ShaderMaterial:
	return _painted_mat("leaf", profile.painted_leaf_top, profile.painted_leaf_bottom, 34.0, -17.0)


static func _bush_mesh() -> SphereMesh:
	var blob := SphereMesh.new()
	blob.radius = 24.0
	blob.height = 34.0
	blob.radial_segments = 14
	blob.rings = 7
	return blob


## Merges the painted MeshInstance3D children of `root` into one mesh and frees `root`.
## Each part's gradient is baked into its vertex colours (linear, as the shader mixes the
## sRGB-hinted uniforms in linear space) for the white "baked" material, so
## the shader's `mix(bottom, top, h01) * COLOR` still gives the same pixels.
func _merged_mesh(root: Node3D) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var read: Dictionary[String, Array] = {}  # many props share a model; reading one is slow
	for child: Node in root.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf: Transform3D = mi.transform
		var n_basis: Basis = xf.basis.inverse().transposed()
		for surface: int in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(surface) as ShaderMaterial
			if mat == null or mat.shader != PAINTED_PROP_SHADER:
				continue
			var top: Color = (mat.get_shader_parameter(&"top_color") as Color).srgb_to_linear()
			var bottom: Color = (mat.get_shader_parameter(&"bottom_color") as Color).srgb_to_linear()
			var g_bottom: float = mat.get_shader_parameter(&"grad_bottom")
			var g_height: float = mat.get_shader_parameter(&"grad_height")
			var over_world: bool = mat.get_shader_parameter(&"world_gradient") == true
			var source: String = "%d|%d" % [mi.mesh.get_instance_id(), surface]
			if not read.has(source):
				read[source] = mi.mesh.surface_get_arrays(surface)
			var arrays: Array = read[source]
			var part_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var part_colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			var part_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var offset: int = verts.size()
			for i in part_verts.size():
				var v: Vector3 = part_verts[i]
				verts.append(xf * v)
				normals.append((n_basis * part_normals[i]).normalized())
				var y: float = (xf.basis * v).y if over_world else v.y
				var painted: Color = bottom.lerp(top, clampf((y - g_bottom) / g_height, 0.0, 1.0))
				colors.append(painted if part_colors.is_empty() else painted * part_colors[i])
			var part_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if part_indices.is_empty():
				for i in part_verts.size():
					indices.append(offset + i)
			else:
				for i: int in part_indices:
					indices.append(offset + i)
	root.free()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# --- Fence, ruins, rocks --------------------------------------------------

func _box(size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	_own(mi)
	mi.position = pos
	mi.rotation_degrees = rot_deg


## A weathered rail fence along the top edge of the field (the reference's
## cliff-top fence), broken where the road crosses it.
func _build_fence() -> void:
	var wood: StandardMaterial3D = _std_material(profile.wood, 0.03)
	var y2d: float = _cell * 0.3
	var x: float = _cell * 0.6
	var step: float = 56.0
	while x < _cols * _cell - _cell * 0.6:
		var c := Vector2i(floori(x / _cell), 0)
		if not _lane.has(c) and not _landmarks.has(c):
			var lean: float = _rng.randf_range(-6.0, 6.0)
			_box(Vector3(9, 46, 9), _on_ground(Vector2(x, y2d), 23.0), wood, Vector3(lean, 0, lean * 0.5))
			if x + step < _cols * _cell - _cell * 0.6:
				_box(Vector3(step, 6, 4), _on_ground(Vector2(x + step * 0.5, y2d), 34.0), wood, Vector3(0, 0, _rng.randf_range(-3, 3)))
				_box(Vector3(step, 6, 4), _on_ground(Vector2(x + step * 0.5, y2d), 18.0), wood, Vector3(0, 0, _rng.randf_range(-3, 3)))
		x += step


## Broken brick pillars flanking each landmark, plus fallen blocks.
func _build_ruins() -> void:
	var brick: StandardMaterial3D = _std_material(profile.ruin_bricks, 0.035).duplicate()
	brick.albedo_color = profile.ruin_tint
	for lm: Vector2i in _landmarks:
		if _gatehouses.has(lm):
			continue
		var centre: Vector2 = _cell_center(lm)
		var inward := Vector2.ZERO
		if lm.x == 0: inward = Vector2.RIGHT
		elif lm.x == _cols - 1: inward = Vector2.LEFT
		elif lm.y == 0: inward = Vector2.DOWN
		else: inward = Vector2.UP
		var side := Vector2(-inward.y, inward.x)
		for sgn: float in [-1.0, 1.0]:
			var at: Vector2 = centre + side * sgn * _cell * 0.95 + inward * _cell * 0.2
			var h: float = _rng.randf_range(60.0, 110.0)
			var rot := Vector3(0, _rng.randf_range(-10, 10), _rng.randf_range(-3, 3))
			if profile.kit_columns.is_empty():
				_box(Vector3(30, h, 30), _on_ground(at, h * 0.5), brick, rot)
			else:
				var col: MeshInstance3D = _kit_instance(_kit_pick(profile.kit_columns), profile.ruin_bricks, profile.ruin_tint)
				col.name = "Column"
				var size: Vector3 = col.mesh.get_aabb().size
				col.scale = Vector3(30.0 / size.x, h / size.y, 30.0 / size.z)
				col.position = _on_ground(at)
				col.rotation_degrees = rot
			_box(Vector3(42, 8, 42), _on_ground(at, 4.0), brick)
		for i in 4:
			var at: Vector2 = centre + Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.2, 1.2)) * _cell
			if _lane.has(Vector2i(floori(at.x / _cell), floori(at.y / _cell))):
				continue
			var rot := Vector3(_rng.randf_range(-15, 15), _rng.randf() * 90.0, _rng.randf_range(-15, 15))
			if profile.kit_rubble.is_empty():
				_box(Vector3(20, 12, 16), _on_ground(at, 5.0), brick, rot)
			else:
				var tex: Texture2D = profile.kit_rubble_texture if profile.kit_rubble_texture != null else profile.ruin_bricks
				var block: MeshInstance3D = _kit_instance(_kit_pick(profile.kit_rubble), tex, profile.ruin_tint)
				block.name = "Rubble"
				block.scale = Vector3.ONE * 20.0 / block.mesh.get_aabb().size.x
				block.position = _on_ground(at, -2.0)
				block.rotation_degrees = rot


func _build_rocks() -> void:
	if profile.rock == null:
		return
	var mat: StandardMaterial3D = _std_material(profile.rock, 0.05)
	var placed: int = 0
	var guard: int = 0
	while placed < profile.rock_count and guard < profile.rock_count * 30:
		guard += 1
		var p: Vector2 = _random_point(_cell)
		var c := Vector2i(floori(p.x / _cell), floori(p.y / _cell))
		if _in_grid(p) and not _blocked.has(c):
			continue
		if not _is_open_ground(p):
			continue
		var r: float = _rng.randf_range(10.0, 22.0)
		var height_mul: float = _rng.randf_range(1.1, 1.5)
		var rot := Vector3(_rng.randf_range(-12, 12), _rng.randf() * 360.0, _rng.randf_range(-12, 12))
		var stretch := Vector3(_rng.randf_range(1.0, 1.5), 1.0, _rng.randf_range(0.9, 1.3))
		placed += 1
		if not profile.kit_rocks.is_empty():
			var kit: MeshInstance3D = _kit_instance(_kit_pick(profile.kit_rocks), _kit_rock_texture(), profile.kit_rock_tint)
			kit.name = "Rock"
			var size: Vector3 = kit.mesh.get_aabb().size
			# Footprint ~2.4 r wide; Kenney's flat boulders get the sphere's
			# height multiplier so taller variety survives.
			var k: float = r * 2.4 / maxf(size.x, size.z)
			kit.scale = Vector3(k * stretch.x, k * height_mul, k * stretch.z)
			kit.position = _on_ground(p)
			kit.rotation_degrees = rot
			continue
		var sphere := SphereMesh.new()
		sphere.radius = r
		sphere.height = r * height_mul
		sphere.radial_segments = 6
		sphere.rings = 3
		var mi := MeshInstance3D.new()
		mi.name = "Rock"
		mi.mesh = sphere
		mi.material_override = mat
		_own(mi)
		mi.position = _on_ground(p, r * 0.25)
		mi.rotation_degrees = rot
		mi.scale = stretch


# --- Mission-specific dressing ---------------------------------------------

## Distance from `p` to the nearest lane cell's rectangle (0 inside one).
func _lane_distance(p: Vector2) -> float:
	var c := Vector2i(floori(p.x / _cell), floori(p.y / _cell))
	var best: float = INF
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var n := c + Vector2i(dx, dy)
			if not _lane.has(n):
				continue
			var r := Rect2(Vector2(n) * _cell, Vector2(_cell, _cell))
			var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
			best = minf(best, p.distance_to(q))
	return best


## Reeds / dry tufts hugging the lane banks (Narrows river, Foothills road).
func _build_lane_edges() -> void:
	if profile.lane_edge_cards.is_empty() or profile.lane_edge_per_cell <= 0.0:
		return
	var cards: Array[Texture2D] = profile.lane_edge_cards
	var per_card: Array = []
	for i in cards.size():
		per_card.append({"x": [] as Array[Transform3D], "c": [] as Array[Color]})
	var tries: int = int(_lane.size() * profile.lane_edge_per_cell * 3.0)
	for i in tries:
		var lane_cells: Array = _lane.keys()
		var lc: Vector2i = lane_cells[_rng.randi() % lane_cells.size()]
		var p: Vector2 = _cell_center(lc) + Vector2(_rng.randf_range(-0.85, 0.85), _rng.randf_range(-0.85, 0.85)) * _cell
		var d: float = _lane_distance(p)
		if d < 2.0 or d > _cell * 0.32:
			continue
		var on_landmark := false
		for lm: Vector2i in _landmarks:
			if p.distance_to(_cell_center(lm)) < _cell * (profile.landmark_radius_cells + 0.1):
				on_landmark = true
		if on_landmark:
			continue
		var k: int = _rng.randi() % cards.size()
		var s: float = _rng.randf_range(0.8, 1.25)
		per_card[k]["x"].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), _on_ground(p)))
		var v: float = _rng.randf_range(0.75, 1.0)
		per_card[k]["c"].append(Color(v, v, v))
	for k in cards.size():
		var tex: Texture2D = cards[k]
		var h: float = profile.lane_edge_height_px
		var w: float = h * float(tex.get_width()) / float(tex.get_height())
		if _painted():
			# Painted: taller tufts in the tuft palette line the road instead of pixel cards.
			_scatter("LaneEdge%d" % k, tuft_mesh(h * 0.6), _painted_mat("lane_tuft", profile.painted_tuft_top.lightened(0.1),
					profile.painted_tuft_bottom, h * 0.6), per_card[k]["x"], per_card[k]["c"])
		else:
			_scatter("LaneEdge%d" % k, cross_card_mesh(w, h), _card_material(tex, profile.grass_sway_px), per_card[k]["x"], per_card[k]["c"])


## True when an upright prop `height` tall at `p` would not cover any lane or
## landmark cell on screen. The camera foreshortens height by cos(pitch) and
## draws it straight up the screen, i.e. toward smaller 2D y.
func _clear_above(p: Vector2, height: float, half_width: float) -> bool:
	var screen_h: float = height * cos(deg_to_rad(profile.camera_pitch_deg))
	var y: float = p.y
	while y >= p.y - screen_h:
		for x: float in [p.x - half_width, p.x, p.x + half_width]:
			var c := Vector2i(floori(x / _cell), floori(y / _cell))
			if _lane.has(c) or _landmarks.has(c):
				return false
		y -= _cell * 0.25
	return true


## A spot on the blocked border or just off the map (never the field);
## Vector2(INF, INF) when none is found.
func _border_spot(margin_px: float) -> Vector2:
	# Mission maps fill the screen exactly, so off-map dressing is mostly out
	# of view: try the in-grid blocked cells first, then the margin.
	for attempt in 20:
		if _blocked.is_empty():
			break
		var c0: Vector2i = _blocked[_rng.randi() % _blocked.size()]
		var q: Vector2 = _cell_center(c0) + Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-20, 20))
		if _is_open_ground(q):
			return q
	for attempt in 40:
		var p: Vector2 = _random_point(margin_px)
		var c := Vector2i(floori(p.x / _cell), floori(p.y / _cell))
		if _in_grid(p) and not _blocked.has(c):
			continue
		if _is_open_ground(p):
			return p
	return Vector2(INF, INF)


## Tall eroded rock spires (Narrows canyon walls, Foothills crags).
func _build_spires() -> void:
	if profile.spire_count <= 0 or profile.rock == null:
		return
	var mat: StandardMaterial3D = _std_material(profile.rock, 0.05)
	for i in profile.spire_count:
		var p: Vector2 = _border_spot(_cell * 1.5)
		if p.x == INF:
			continue
		var h: float = _rng.randf_range(profile.spire_height_px.x, profile.spire_height_px.y)
		var r: float = _rng.randf_range(16.0, 28.0)
		if not _clear_above(p, h, r):
			continue
		var taper: float = _rng.randf_range(0.45, 0.75)
		var rot := Vector3(_rng.randf_range(-5, 5), _rng.randf() * 360.0, _rng.randf_range(-5, 5))
		var shelf_yaw: float = _rng.randf() * 90.0
		if not profile.kit_spires.is_empty():
			# Kenney's tall rocks carry their own grassy foot, so no shelf.
			var kit: MeshInstance3D = _kit_instance(_kit_pick(profile.kit_spires), _kit_rock_texture(), profile.kit_rock_tint)
			kit.name = "Spire"
			_tall_props.append(p)
			var size: Vector3 = kit.mesh.get_aabb().size
			var w: float = r * 2.6 / maxf(size.x, size.z)
			kit.scale = Vector3(w, h / size.y, w)
			kit.position = _on_ground(p)
			kit.rotation_degrees = rot
			continue
		var cyl := CylinderMesh.new()
		cyl.bottom_radius = r
		cyl.top_radius = r * taper
		cyl.height = h
		cyl.radial_segments = 6
		cyl.rings = 2
		var mi := MeshInstance3D.new()
		mi.name = "Spire"
		mi.mesh = cyl
		mi.material_override = mat
		_own(mi)
		mi.position = _on_ground(p, h * 0.5)
		mi.rotation_degrees = rot
		# Rubble shelf at the foot so a spire never stands on a hard edge.
		_box(Vector3(r * 1.6, 8, r * 1.4), _on_ground(p, 4.0), mat, Vector3(0, shelf_yaw, 0))


## Glowing crystal clusters (The Hollow): emissive prisms plus one small light
## per cluster, so the dark floor around them picks up their colour.
func _build_crystals() -> void:
	if profile.crystal_clusters <= 0:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = profile.crystal_color
	mat.emission_enabled = true
	mat.emission = profile.crystal_color
	mat.emission_energy_multiplier = 2.4 if _painted() else 1.6
	mat.roughness = 0.25
	for i in profile.crystal_clusters:
		var centre: Vector2 = _border_spot(_cell)
		if centre.x == INF:
			continue
		_tall_props.append(centre)
		for j in _rng.randi_range(3, 6):
			var p: Vector2 = centre + Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-12, 12))
			var prism := CylinderMesh.new()
			prism.bottom_radius = _rng.randf_range(4.0, 8.0)
			prism.top_radius = 0.0
			prism.height = _rng.randf_range(18.0, 46.0)
			prism.radial_segments = 5
			prism.rings = 1
			var mi := MeshInstance3D.new()
			mi.name = "Crystal"
			mi.mesh = prism
			mi.material_override = mat
			_own(mi)
			mi.position = _on_ground(p, prism.height * 0.4)
			mi.rotation_degrees = Vector3(_rng.randf_range(-22, 22), _rng.randf() * 360.0, _rng.randf_range(-22, 22))
		var glow := OmniLight3D.new()
		glow.name = "CrystalGlow"
		glow.light_color = profile.crystal_color
		glow.light_energy = 1.4
		glow.omni_range = 110.0
		glow.light_cull_mask = RENDER_LAYER
		glow.layers = RENDER_LAYER  # see the sun's comment: lights are camera-culled by layers
		add_child(glow)
		glow.position = _on_ground(centre, 30.0)


## Stumps, logs and mushrooms on the blocked border / off-map (the
## reference's fallen trunk and forest-floor clutter). Built last; the kit
## stream picks the model, size and yaw.
func _build_debris() -> void:
	if profile.debris_count <= 0 or profile.kit_debris.is_empty():
		return
	for i in profile.debris_count:
		# Only draw the coin when a share is set, so share-0 profiles keep
		# their existing debris picks.
		var in_field: bool = profile.debris_field_share > 0.0 and _kit_rng.randf() < profile.debris_field_share
		var p: Vector2 = _field_spot() if in_field else _border_spot(_cell * 0.5)
		if p.x == INF:
			continue
		var scene: PackedScene = _kit_pick(profile.kit_debris)
		var size: Vector3 = _kit_mesh(scene).get_aabb().size
		# Kenney props are ~1 unit per tile; 70 px/unit keeps a stump under
		# half a cell and a big log just over one.
		var k: float = 70.0 * _kit_rng.randf_range(0.85, 1.15)
		var yaw: float = _kit_rng.randf() * TAU
		if in_field and profile.field_debris_max_px > 0.0 and size.y * k > profile.field_debris_max_px:
			continue
		if not _clear_above(p, size.y * k, maxf(size.x, size.z) * k * 0.5):
			continue
		var kit: MeshInstance3D = _kit_instance(scene, null)
		kit.name = "Debris"
		kit.scale = Vector3.ONE * k
		kit.position = _on_ground(p)
		kit.rotation.y = yaw
		var turned := Vector2(absf(cos(yaw)) * size.x + absf(sin(yaw)) * size.z,
				(absf(sin(yaw)) * size.x + absf(cos(yaw)) * size.z) / _z_stretch) * k
		_debris_rects.append(Rect2(p - turned * 0.5, turned))


## Ground (2D-map px) under the logs, stumps and mushrooms, for whoever walks there.
func get_debris_rects() -> Array[Rect2]:
	return _debris_rects


## An open in-grid spot at least half a cell from any lane (roads, and the
## town's building pads) and landmark; Vector2(INF, INF) when none is found.
## Draws from the kit stream only.
func _field_spot() -> Vector2:
	for attempt in 30:
		var p := Vector2(_kit_rng.randf_range(0.0, _cols * _cell), _kit_rng.randf_range(0.0, _rows * _cell))
		var c := Vector2i(floori(p.x / _cell), floori(p.y / _cell))
		if _blocked.has(c) or not _is_open_ground(p):
			continue
		if _lane_distance(p) < _cell * 0.5:
			continue
		var hidden := false
		for r: Rect2 in keep_out:
			if r.has_point(p):
				hidden = true
				break
		if hidden:
			continue
		return p
	return Vector2(INF, INF)


# --- Atmosphere (2026-10-15) ----------------------------------------------

## Small stones along the lane banks, so the road reads as worn into the
## ground rather than painted on it. Kit stream only.
func _build_bank_debris() -> void:
	if profile.bank_debris_per_cell <= 0.0 or profile.kit_bank_debris.is_empty() or _lane.is_empty():
		return
	var lane_cells: Array = _lane.keys()
	var want: int = int(lane_cells.size() * profile.bank_debris_per_cell)
	var placed: int = 0
	for attempt in want * 12:
		if placed >= want:
			break
		var lc: Vector2i = lane_cells[_kit_rng.randi() % lane_cells.size()]
		var p: Vector2 = _cell_center(lc) + Vector2(_kit_rng.randf_range(-0.9, 0.9), _kit_rng.randf_range(-0.9, 0.9)) * _cell
		var d: float = _lane_distance(p)
		if d < 1.0 or d > _cell * 0.28 or not _off_landmarks(p):
			continue
		var scene: PackedScene = _kit_pick(profile.kit_bank_debris)
		var size: Vector3 = _kit_mesh(scene).get_aabb().size
		# Sized by footprint (the kit's small rocks range 0.36-0.68 wide), 18-30
		# px across, and kept back so at most a third overhangs the road.
		var k: float = _kit_rng.randf_range(18.0, 30.0) / maxf(size.x, size.z)
		var yaw: float = _kit_rng.randf() * TAU
		var half_w: float = maxf(size.x, size.z) * k * 0.5
		if d < half_w * 0.35 or not _clear_above(p, size.y * k, half_w):
			continue
		var kit: MeshInstance3D = _kit_instance(scene, _kit_rock_texture(), profile.kit_rock_tint)
		kit.name = "BankStone"
		kit.scale = Vector3.ONE * k
		kit.position = _on_ground(p)
		kit.rotation.y = yaw
		placed += 1


func _off_landmarks(p: Vector2) -> bool:
	for lm: Vector2i in _landmarks:
		if p.distance_to(_cell_center(lm)) < _cell * (profile.landmark_radius_cells + 0.1):
			return false
	return true


## Campfires on the blocked border: the kit pieces stacked, a flame of
## particles and a warm light that _animate_atmosphere() flickers.
func _build_campfires() -> void:
	if profile.campfires <= 0 or profile.kit_campfire.is_empty():
		return
	for i in profile.campfires:
		var p: Vector2 = _border_spot(_cell * 0.5)
		if p.x == INF or not _clear_above(p, 40.0, 20.0):
			continue
		_tall_props.append(p)
		var yaw: float = _kit_rng.randf() * TAU
		for scene: PackedScene in profile.kit_campfire:
			var kit: MeshInstance3D = _kit_instance(scene, _kit_rock_texture(), profile.kit_rock_tint)
			kit.name = "Campfire"
			kit.scale = Vector3.ONE * 70.0
			kit.position = _on_ground(p)
			kit.rotation.y = yaw
		var flame := _particles("CampfireFlame", 28, 0.9, 3.0, 2.6)
		var pm := flame.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 5.0
		pm.direction = Vector3.UP
		pm.spread = 12.0
		pm.initial_velocity_min = 18.0
		pm.initial_velocity_max = 34.0
		pm.gravity = Vector3(0, 6, 0)
		pm.scale_min = 1.2
		pm.scale_max = 2.2
		pm.scale_curve = _curve_texture([Vector2(0, 1), Vector2(1, 0.2)])
		pm.color_ramp = _gradient_texture([0.0, 0.35, 1.0], [Color(1, 0.95, 0.6, 1), Color(1, 0.45, 0.12, 0.9), Color(0.6, 0.12, 0.05, 0)])
		flame.position = _on_ground(p, 3.0)
		flame.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 80, 80))
		var light := OmniLight3D.new()
		light.name = "CampfireLight"
		light.light_color = Color(1.0, 0.6, 0.28)
		light.light_energy = 1.6
		light.omni_range = 130.0
		light.light_cull_mask = RENDER_LAYER
		light.layers = RENDER_LAYER  # lights are camera-culled by layers (see the sun)
		add_child(light)
		light.position = _on_ground(p, 22.0)
		_fires.append(light)


## Cloud shadows: two side-by-side decals of one seamless noise tile,
## slid along x and wrapped by _animate_atmosphere(), so the shade never
## jumps. Decals shade every surface (ground, grass, props) alike.
func _build_clouds() -> void:
	if profile.cloud_shadow_strength <= 0.0:
		return
	var map := Vector2(_cols, _rows) * _cell
	_cloud_tile = maxf(map.x, map.y) + _cell * 24.0
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = profile.rng_seed
	noise.fractal_octaves = 3
	# Feature size in texture px = cloud size scaled onto the 256-px tile.
	noise.frequency = _cloud_tile / (profile.cloud_shadow_scale_px * 256.0)
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	var clear := Color(0, 0, 0, 0)
	var shade := Color(0, 0, 0, 1)
	tex.color_ramp = _gradient([0.0, 0.48, 0.62, 1.0], [clear, clear, shade, shade])
	for i in 2:
		var d := Decal.new()
		d.name = "CloudShadow%d" % i
		d.texture_albedo = tex
		# Cool shade: decals tint albedo, so a blue-black reads as shadow.
		d.modulate = Color(0.1, 0.12, 0.2, profile.cloud_shadow_strength)
		d.albedo_mix = 1.0
		d.normal_fade = 0.0
		d.upper_fade = 0.0
		d.lower_fade = 0.0
		d.size = Vector3(_cloud_tile, 4000.0, _cloud_tile * _z_stretch)
		d.cull_mask = RENDER_LAYER
		_own(d)
		_clouds.append(d)
	_animate_atmosphere()


## Floating motes over the whole map: tiny square billboards drifting on
## turbulence and twinkling through their colour ramp.
func _build_motes() -> void:
	if profile.motes_amount > 0:
		add_motes(profile.motes_amount, profile.mote_color, profile.mote_glow, profile.mote_size_px)


## Adds motes over the whole built map (glow > 0: fireflies). The next build() clears them.
func add_motes(amount: int, c: Color, glow: float, size_px: float) -> GPUParticles3D:
	var map := Vector2(_cols, _rows) * _cell
	var motes := _particles("Motes", amount, 9.0, glow, size_px)
	if glow > 0.0:
		((motes.draw_pass_1 as QuadMesh).material as StandardMaterial3D).albedo_texture = _soft_dot_texture()
	var pm := motes.process_material as ParticleProcessMaterial
	var ext := Vector3(map.x * 0.5 + _cell * 2.0, 45.0, (map.y * 0.5 + _cell * 2.0) * _z_stretch)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = ext
	pm.direction = Vector3(1, 0.2, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 7.0
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 2.0
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	var off := Color(c, 0.0)
	pm.color_ramp = _gradient_texture([0.0, 0.15, 0.35, 0.5, 0.7, 0.88, 1.0], [off, c, Color(c, c.a * 0.25), c, Color(c, c.a * 0.4), c, off])
	motes.preprocess = 9.0
	motes.position = to_world(map * 0.5, 50.0)
	var pad := ext + Vector3(60, 60, 60)
	motes.visibility_aabb = AABB(-pad, pad * 2.0)
	return motes


## Embers rising per 1.0 of `weather_density` (Ashfields).
const WEATHER_EMBERS := 70
## Ash flakes drifting down per 1.0 of `weather_density`.
const WEATHER_ASH := 110
## Low fog banks per 1.0 of `weather_density` (Mirefen).
const WEATHER_FOG_BANKS := 24
## Thin fog wisps per 1.0 of `weather_density`, drifting faster over the banks.
const WEATHER_FOG_WISPS := 36
## Falling leaves per 1.0 of `weather_density` (Duskwood).
const WEATHER_LEAVES := 55
## Raindrops in the air per 1.0 of `weather_density` (Coilmarsh).
const WEATHER_RAIN := 520
## Spots the rain splashes on, per cell and 1.0 of `weather_density`.
const RAIN_SPLASHES_PER_CELL := 2.4
## How fast the rain falls (px/s), from how high, and its sideways drift per px fallen.
const RAIN_SPEED := 850.0
const RAIN_HEIGHT := 520.0
const RAIN_SLANT := 0.16
## Ambient sound loop per weather kind (weather slice 4, 2026-12-12), synthesized
## by tools/audio/synth_weather_ambience.py. Plays on the Ambient bus over the
## shared wind bed for as long as this scenery exists.
const WEATHER_AMBIENCE: Dictionary[String, String] = {
	"embers": "res://assets/audio/ambient/weather_embers.ogg",
	"fog": "res://assets/audio/ambient/weather_fog.ogg",
	"leaves": "res://assets/audio/ambient/weather_leaves.ogg",
	"rain": "res://assets/audio/ambient/weather_rain.ogg",
}
## Mix bus for the map and weather loops (created by AudioSystem).
const WEATHER_AMBIENCE_BUS: StringName = &"Ambient"
## The loops are mastered at -40 LUFS and the music at -17, which hides them; this
## lifts them until they can be heard under it (2026-12-30).
const AMBIENCE_GAIN_DB: float = 10.0


## Per-map weather (profile.weather), drawn in every art style. Soft round
## particles rather than the hd2d motes' square pixels, so they suit the
## painted look too. Unknown or not-yet-built kinds draw nothing.
func _build_weather() -> void:
	if profile.weather_density <= 0.0:
		return
	match profile.weather:
		"embers":
			_build_embers()
			_build_ash()
		"fog":
			_build_fog_banks()
			_build_fog_wisps()
		"leaves":
			_build_leaves()
		"rain":
			_build_rain()
	_build_weather_ambience()


## The weather's looping ambient sound: an AudioStreamPlayer named
## "WeatherAmbience" that starts when it enters the tree. Kinds without a
## loop in WEATHER_AMBIENCE stay silent.
func _build_weather_ambience() -> void:
	var path: String = WEATHER_AMBIENCE.get(profile.weather, "")
	if path == "":
		return
	var stream := load(path) as AudioStreamOggVorbis
	if stream == null:
		push_error("[Hd2dScenery] weather ambience missing: " + path)
		return
	_play_ambience("WeatherAmbience", stream)


## Adds a player that loops `stream` for as long as this scenery exists. It keeps
## playing in a paused game, where PauseDuckController turns its bus down.
func _play_ambience(player_name: String, stream: AudioStreamOggVorbis) -> void:
	stream.loop = true
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.stream = stream
	player.bus = WEATHER_AMBIENCE_BUS
	player.volume_db = AMBIENCE_GAIN_DB
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.autoplay = true
	add_child(player)


## Night missions: no sunbeams (the lamps keep their halos) and the map's night sound.
## Call after build(), once the launch says it is night.
func show_night() -> void:
	if _shafts != null:
		_aim_beams(profile.sun_color, 0.0)
	play_night_ambience()


## Night missions: swaps the map's daytime sound for its night one, if it has one.
## Call after build(), once the launch says it is night.
func play_night_ambience() -> void:
	var player := get_node_or_null(^"MapAmbience") as AudioStreamPlayer
	if player == null or profile.ambience_night == null:
		return
	profile.ambience_night.loop = true
	player.stream = profile.ambience_night
	player.play()


## Glowing sparks lifting off the whole map on a hot updraft, swirling,
## cooling from white-gold to deep red and winking out.
func _build_embers() -> void:
	var amount: int = maxi(1, roundi(WEATHER_EMBERS * profile.weather_density))
	var embers := _weather_particles("WeatherEmbers", amount, 4.5, 2.5, 7.5)
	var pm := embers.process_material as ParticleProcessMaterial
	pm.emission_box_extents.y = 15.0
	pm.direction = Vector3(0.35, 1.0, 0.0)
	pm.spread = 25.0
	pm.initial_velocity_min = 18.0
	pm.initial_velocity_max = 42.0
	pm.turbulence_noise_strength = 4.0
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.08
	pm.turbulence_influence_max = 0.2
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.scale_curve = _curve_texture([Vector2(0.0, 1.0), Vector2(0.6, 0.85), Vector2(1.0, 0.2)])
	pm.color_ramp = _gradient_texture([0.0, 0.08, 0.35, 0.75, 1.0], [
		Color(1.0, 0.95, 0.6, 0.0), Color(1.0, 0.92, 0.55, 1.0),
		Color(1.0, 0.55, 0.15, 0.95), Color(0.85, 0.22, 0.06, 0.7),
		Color(0.5, 0.1, 0.04, 0.0)])
	embers.position = to_world(Vector2(_cols, _rows) * _cell * 0.5, 10.0)


## Grey ash flakes falling slowly across the map on the wind, tumbling.
func _build_ash() -> void:
	var amount: int = maxi(1, roundi(WEATHER_ASH * profile.weather_density))
	var ash := _weather_particles("WeatherAsh", amount, 12.0, 0.0, 8.0)
	(ash.draw_pass_1 as QuadMesh).size = Vector2(8.0, 5.5)
	var pm := ash.process_material as ParticleProcessMaterial
	pm.emission_box_extents.y = 160.0
	pm.direction = Vector3(0.6, -1.0, 0.0)
	pm.spread = 20.0
	pm.initial_velocity_min = 12.0
	pm.initial_velocity_max = 22.0
	pm.turbulence_noise_strength = 3.0
	pm.turbulence_noise_scale = 5.0
	pm.turbulence_influence_min = 0.03
	pm.turbulence_influence_max = 0.09
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -60.0
	pm.angular_velocity_max = 60.0
	pm.scale_min = 0.7
	pm.scale_max = 1.4
	var grey := Color(0.62, 0.6, 0.58, 0.85)
	pm.color_ramp = _gradient_texture([0.0, 0.1, 0.85, 1.0], [
		Color(grey, 0.0), grey, Color(0.5, 0.48, 0.46, 0.75), Color(0.5, 0.48, 0.46, 0.0)])
	ash.position = to_world(Vector2(_cols, _rows) * _cell * 0.5, 170.0)


## Wide, faint fog banks lying low over the whole map and creeping slowly
## sideways, fading in and out so the mist never pops. Kept thin (peak alpha
## 0.2) so monsters and towers stay readable through overlapping banks.
func _build_fog_banks() -> GPUParticles3D:
	var amount: int = maxi(1, roundi(WEATHER_FOG_BANKS * profile.weather_density))
	var banks := _weather_particles("WeatherFog", amount, 28.0, 0.0, 1.0)
	(banks.draw_pass_1 as QuadMesh).size = Vector2(_cell * 5.0, _cell * 1.8)
	_use_fog_texture(banks)
	var pm := banks.process_material as ParticleProcessMaterial
	pm.emission_box_extents.y = 4.0
	pm.direction = Vector3(1.0, 0.0, 0.2)
	pm.spread = 25.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 7.0
	pm.turbulence_noise_strength = 1.0
	pm.turbulence_noise_scale = 8.0
	pm.turbulence_influence_min = 0.01
	pm.turbulence_influence_max = 0.03
	pm.scale_min = 0.75
	pm.scale_max = 1.5
	pm.scale_curve = _curve_texture([Vector2(0.0, 0.8), Vector2(0.5, 1.0), Vector2(1.0, 1.15)])
	var mist := Color(0.8, 0.86, 0.78, 0.24)
	pm.color_ramp = _gradient_texture([0.0, 0.25, 0.75, 1.0], [
		Color(mist, 0.0), mist, mist, Color(mist, 0.0)])
	banks.position = to_world(Vector2(_cols, _rows) * _cell * 0.5, 12.0)
	return banks


## Thin mist wisps drifting a little faster just above the banks, so the
## fog visibly moves.
func _build_fog_wisps() -> GPUParticles3D:
	var amount: int = maxi(1, roundi(WEATHER_FOG_WISPS * profile.weather_density))
	var wisps := _weather_particles("WeatherFogWisps", amount, 14.0, 0.0, 1.0)
	(wisps.draw_pass_1 as QuadMesh).size = Vector2(_cell * 2.4, _cell * 0.7)
	_use_fog_texture(wisps)
	var pm := wisps.process_material as ParticleProcessMaterial
	pm.emission_box_extents.y = 8.0
	pm.direction = Vector3(1.0, 0.0, 0.1)
	pm.spread = 15.0
	pm.initial_velocity_min = 8.0
	pm.initial_velocity_max = 14.0
	pm.turbulence_noise_strength = 2.0
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	var wisp := Color(0.88, 0.92, 0.86, 0.2)
	pm.color_ramp = _gradient_texture([0.0, 0.3, 0.7, 1.0], [
		Color(wisp, 0.0), wisp, wisp, Color(wisp, 0.0)])
	wisps.position = to_world(Vector2(_cols, _rows) * _cell * 0.5, 26.0)
	return wisps


## Adds drifting ground mist to the built map, whatever its profile's weather. The next
## build() clears it.
func add_mist() -> Array[GPUParticles3D]:
	var layers: Array[GPUParticles3D] = [_build_fog_banks(), _build_fog_wisps()]
	for layer: GPUParticles3D in layers:
		# Melt into walls and the ground instead of ending in a hard line there.
		var mat := (layer.draw_pass_1 as QuadMesh).material as StandardMaterial3D
		mat.proximity_fade_enabled = true
		mat.proximity_fade_distance = 40.0
	return layers


## Leaves drifting down through the whole map on a light breeze, spinning
## and fluttering side to side, each a random autumn shade (amber, rust,
## olive, gold) so they read against the Duskwood's dusky greens. They fade
## out as they reach the ground.
func _build_leaves() -> void:
	var amount: int = maxi(1, roundi(WEATHER_LEAVES * profile.weather_density))
	var leaves := _weather_particles("WeatherLeaves", amount, 14.0, 0.0, 1.0)
	(leaves.draw_pass_1 as QuadMesh).size = Vector2(18.0, 10.0)
	((leaves.draw_pass_1 as QuadMesh).material as StandardMaterial3D).albedo_texture = _leaf_texture()
	var pm := leaves.process_material as ParticleProcessMaterial
	pm.emission_box_extents.y = 150.0
	pm.direction = Vector3(0.55, -1.0, 0.15)
	pm.spread = 25.0
	pm.initial_velocity_min = 10.0
	pm.initial_velocity_max = 18.0
	pm.turbulence_noise_strength = 5.0
	pm.turbulence_noise_scale = 4.0
	pm.turbulence_influence_min = 0.08
	pm.turbulence_influence_max = 0.22
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -110.0
	pm.angular_velocity_max = 110.0
	pm.scale_min = 0.8
	pm.scale_max = 1.35
	pm.color_initial_ramp = _gradient_texture([0.0, 0.3, 0.55, 0.8, 1.0], [
		Color(0.95, 0.52, 0.1), Color(0.85, 0.28, 0.08), Color(0.55, 0.62, 0.16),
		Color(1.0, 0.76, 0.18), Color(0.72, 0.16, 0.08)])
	pm.color_ramp = _gradient_texture([0.0, 0.08, 0.85, 1.0], [
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.0)])
	leaves.position = to_world(Vector2(_cols, _rows) * _cell * 0.5, 160.0)


## Rain slanting over the whole map: thin streaks, splashes where drops land and
## rings on the river. Reduce Motion keeps only the rings.
func _build_rain() -> void:
	var water := get_node_or_null(^"Water") as MeshInstance3D
	if water != null:
		(water.material_override as ShaderMaterial).set_shader_parameter(&"rain", minf(profile.weather_density, 1.0))
	if ReduceMotion.enabled():
		return
	var fall_seconds: float = RAIN_HEIGHT / RAIN_SPEED
	var rain := _weather_particles("WeatherRain", maxi(1, roundi(WEATHER_RAIN * profile.weather_density)), fall_seconds, 0.0, 1.0)
	rain.layers = SUN_LAYER  # the river's mirror leaves the streaks out
	rain.process_mode = Node.PROCESS_MODE_ALWAYS  # the shaders' splashes and rings never pause either
	(rain.draw_pass_1 as QuadMesh).size = Vector2(1.8, 34.0)
	var pm := rain.process_material as ParticleProcessMaterial
	pm.turbulence_enabled = false
	pm.emission_box_extents.y = 40.0
	pm.direction = Vector3(RAIN_SLANT, -1.0, 0.0)
	pm.spread = 0.0
	pm.initial_velocity_min = RAIN_SPEED * 0.9
	pm.initial_velocity_max = RAIN_SPEED * 1.1
	# Streaks lie along their fall as the tilted camera sees it.
	var lean: float = rad_to_deg(atan(RAIN_SLANT / cos(deg_to_rad(profile.camera_pitch_deg))))
	pm.angle_min = lean
	pm.angle_max = lean
	pm.scale_min = 0.7
	pm.scale_max = 1.2
	var drop := Color(0.86, 0.94, 0.98, 0.42)
	pm.color_ramp = _gradient_texture([0.0, 0.15, 1.0], [Color(drop, 0.0), drop, drop])
	var map := Vector2(_cols, _rows) * _cell
	rain.position = to_world(map * 0.5, RAIN_HEIGHT)
	var splashes := RainSplashes.new()
	add_child(splashes)
	splashes.setup(self, Rect2(Vector2.ZERO, map).grow(_cell),
			maxi(1, roundi(RAIN_SPLASHES_PER_CELL * (_cols + 2) * (_rows + 2) * profile.weather_density)))


## A white leaf shape (pointed oval with a darker midrib and soft edge),
## tinted per particle by the colour ramp. Built once and shared.
static var _leaf_tex: ImageTexture


static func _leaf_texture() -> ImageTexture:
	if _leaf_tex != null:
		return _leaf_tex
	var w := 32
	var h := 18
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in h:
		for x: int in w:
			var u: float = (x + 0.5) / w * 2.0 - 1.0
			var v: float = absf((y + 0.5) / h * 2.0 - 1.0)
			var half: float = pow(maxf(0.0, 1.0 - u * u), 0.75)
			var edge: float = clampf((half - v) * 6.0, 0.0, 1.0)
			if edge <= 0.0:
				continue
			var shade: float = 0.72 if v < 0.12 and absf(u) < 0.85 else 1.0 - v * 0.15
			img.set_pixel(x, y, Color(shade, shade, shade, edge))
	_leaf_tex = ImageTexture.create_from_image(img)
	return _leaf_tex


## A weather particle layer covering the whole map (plus a two-cell margin):
## a box emitter, no gravity, pre-warmed so the weather is already there on
## the first frame, drawn as soft round dots.
func _weather_particles(node_name: String, amount: int, lifetime: float, glow: float, size_px: float) -> GPUParticles3D:
	var gp := _particles(node_name, amount, lifetime, glow, size_px)
	var map := Vector2(_cols, _rows) * _cell
	var ext := Vector3(map.x * 0.5 + _cell * 2.0, 1.0, (map.y * 0.5 + _cell * 2.0) * _z_stretch)
	var pm := gp.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = ext
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	gp.preprocess = lifetime
	var pad := Vector3(ext.x + 120.0, 400.0, ext.z + 120.0)
	gp.visibility_aabb = AABB(-pad, pad * 2.0)
	var mat := (gp.draw_pass_1 as QuadMesh).material as StandardMaterial3D
	mat.albedo_texture = _soft_dot_texture()
	return gp


## Swaps a weather layer's dot for a fog puff: dense only at the very
## centre and fading smoothly all the way out, so banks have no visible rim.
func _use_fog_texture(gp: GPUParticles3D) -> void:
	var t := GradientTexture2D.new()
	t.width = 64
	t.height = 64
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.gradient = _gradient([0.0, 0.3, 0.6, 1.0], [Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.0)])
	((gp.draw_pass_1 as QuadMesh).material as StandardMaterial3D).albedo_texture = t


## A white radial dot fading to clear at its rim (shared by weather layers).
static func _soft_dot_texture() -> GradientTexture2D:
	var t := GradientTexture2D.new()
	t.width = 32
	t.height = 32
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.gradient = _gradient([0.0, 0.55, 1.0], [Color.WHITE, Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.0)])
	return t


## A scenery-owned GPUParticles3D drawing square billboards `size_px` wide,
## coloured by its process material's ramp. `glow` > 0 pushes them past
## 1.0 so the scenery's bloom catches them (fireflies, spores, flames).
func _particles(node_name: String, amount: int, lifetime: float, glow: float, size_px: float) -> GPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if glow > 0.0:
		var g: float = 1.0 + glow * 0.2
		mat.albedo_color = Color(g, g, g)
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var quad := QuadMesh.new()
	quad.size = Vector2(size_px, size_px)
	quad.material = mat
	var gp := GPUParticles3D.new()
	gp.name = node_name
	gp.amount = amount
	gp.lifetime = lifetime
	gp.process_material = ParticleProcessMaterial.new()
	gp.draw_pass_1 = quad
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_own(gp)
	return gp


static func _gradient(offsets: Array[float], colors: Array[Color]) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	return g


static func _gradient_texture(offsets: Array[float], colors: Array[Color]) -> GradientTexture1D:
	var t := GradientTexture1D.new()
	t.gradient = _gradient(offsets, colors)
	return t


static func _curve_texture(points: Array[Vector2]) -> CurveTexture:
	var curve := Curve.new()
	for pt: Vector2 in points:
		curve.add_point(pt)
	var t := CurveTexture.new()
	t.curve = curve
	return t


## Per-frame atmosphere: slides the cloud pair (wrapping by one tile, which
## the seamless noise hides) and flickers the campfire lights.
func _animate_atmosphere() -> void:
	if not _clouds.is_empty():
		var map := Vector2(_cols, _rows) * _cell
		var left: float = map.x * 0.5 - _cloud_tile * 0.5
		var offset: float = fposmod(_time * profile.cloud_shadow_speed_px, _cloud_tile)
		var z: float = map.y * 0.5 * _z_stretch
		_clouds[0].position = Vector3(left + offset - _cloud_tile * 0.5, 0.0, z)
		_clouds[1].position = Vector3(left + offset + _cloud_tile * 0.5, 0.0, z)
	for i in _fires.size():
		var t: float = _time * 9.0 + i * 3.1
		_fires[i].light_energy = 1.45 + 0.22 * sin(t) + 0.12 * sin(t * 2.7 + 1.3) + 0.08 * sin(t * 6.1)


# --- Kenney kit meshes -----------------------------------------------------

func _kit_pick(scenes: Array[PackedScene]) -> PackedScene:
	return scenes[_kit_rng.randi() % scenes.size()]


func _kit_rock_texture() -> Texture2D:
	return profile.kit_rock_texture if profile.kit_rock_texture != null else profile.rock


## The first mesh in a kit scene (Kenney .glb: a root plus one mesh node,
## modelled base-at-origin). Cached per scene.
func _kit_mesh(scene: PackedScene) -> Mesh:
	var key: String = scene.resource_path
	if _kit_mesh_cache.has(key):
		return _kit_mesh_cache[key]
	var root: Node = scene.instantiate()
	var mesh: Mesh = null
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		mesh = (n as MeshInstance3D).mesh
		break
	root.free()
	_kit_mesh_cache[key] = mesh
	return mesh


## A scenery-owned MeshInstance3D of a kit scene with every surface reskinned
## by its Kenney material name (_kit_surface_material()). `stone` is the
## texture for rock/stone surfaces; null leaves those flat-coloured.
func _kit_instance(scene: PackedScene, stone: Texture2D, stone_tint: Color = Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _kit_mesh(scene)
	for i in mi.mesh.get_surface_count():
		mi.set_surface_override_material(i, _kit_surface_material(mi.mesh.surface_get_material(i), stone, stone_tint))
	_own(mi)
	return mi


## Maps a Kenney Nature Kit material onto the project's pixel textures so the
## kit shares the HD-2D look (Kenney ships flat, untextured colours):
##   leafs*      -> kit_foliage (tinted by foliage_tint)
##   woodInner   -> wood          wood*/bark -> bark
##   grass       -> ground_grass  (the mossy caps on Kenney rocks)
##   dirt/stone*/rock, _defaultMat with a stone texture -> `stone`
##   anything else (mushroom caps and stems) -> its own colour, toned down.
## Textures are world-space triplanar, so a stretched mesh never stretches
## its pixels. The key includes the texel scale via the texture path only, as
## ground_texel_px is fixed per profile and the cache is cleared per build().
func _kit_surface_material(src: Material, stone: Texture2D, stone_tint: Color) -> Material:
	var src_name: String = src.resource_name.to_lower() if src != null else ""
	var tex: Texture2D = null
	var shade := Color.WHITE
	if src_name.begins_with("leaf"):
		tex = profile.kit_foliage
		shade = profile.foliage_tint
	elif src_name == "woodinner":
		tex = profile.wood
	elif src_name.begins_with("wood") or src_name.contains("bark"):
		tex = profile.bark
	elif src_name == "grass":
		tex = profile.ground_grass
		shade = profile.grass_tint
	elif stone != null and (src_name == "dirt" or src_name.begins_with("stone") or src_name.begins_with("rock") or src_name == "_defaultmat"):
		tex = stone
		shade = stone_tint
		if src_name == "stonedark":
			shade = shade.darkened(0.22)
		elif src_name == "_defaultmat":
			shade = shade.lightened(0.08)
	var key := "kit|%s|%s" % [tex.resource_path if tex != null else src_name, shade.to_html()]
	if _material_cache.has(key):
		return _material_cache[key]
	var m := StandardMaterial3D.new()
	m.roughness = 1.0
	if tex != null:
		m.albedo_texture = tex
		m.albedo_color = shade
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		# One texture repeat per (width x ground_texel_px) world px: prop
		# pixels come out the same size as the ground's.
		m.uv1_scale = Vector3.ONE / (float(tex.get_width()) * profile.ground_texel_px)
	else:
		var base: Color = (src as BaseMaterial3D).albedo_color if src is BaseMaterial3D else Color(0.8, 0.8, 0.8)
		m.albedo_color = base.darkened(0.18)
	_material_cache[key] = m
	return m


## Draw-call budget (Found "draw calls, slice 2", 2026-12-05): every kit rock,
## debris piece, bank stone and ruin rubble block was its own MeshInstance3D, so each cost a draw
## (plus one more in the shadow map). Replaces each group sharing a mesh and
## surface materials with one MultiMeshInstance3D ("<Name>Batch") holding the
## same transforms. The mesh copy carries the materials, so the look is unchanged.
func _batch_kit_props() -> void:
	var groups: Dictionary = {}  # key -> Array[MeshInstance3D]
	for child: Node in get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or mi.material_override != null:
			continue
		# Siblings sharing a name come out "Rock2", "Rock3", ...
		var base_name: String = String(mi.name).trim_prefix("@").get_slice("@", 0).rstrip("0123456789")
		if not BATCHED_PROP_NAMES.has(base_name):
			continue
		var key: String = "%s|%d" % [base_name, mi.mesh.get_instance_id()]
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(i)
			key += "|%d" % (m.get_instance_id() if m != null else 0)
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(mi)
	for key: String in groups:
		var members: Array = groups[key]
		var first := members[0] as MeshInstance3D
		var mesh := first.mesh.duplicate() as Mesh
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, first.get_active_material(i))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = members.size()
		for i in members.size():
			mm.set_instance_transform(i, (members[i] as MeshInstance3D).transform)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		_own(mmi)
		mmi.name = key.get_slice("|", 0) + "Batch"
		for m: MeshInstance3D in members:
			remove_child(m)
			m.queue_free()


## Merges every still, painted prop (rocks, debris, rubble, columns, spires, fence rails,
## props of the build passes) into one mesh per surface texture: one draw, and one more in
## the shadow map, however many there are. Each vertex takes the colour its own material
## gave it, so nothing changes on screen.
func _merge_painted_props() -> void:
	if not _painted():
		return
	var groups: Dictionary[String, Array] = {}
	for child: Node in get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh.get_surface_count() == 0 or mi.get_child_count() > 0 \
				or not mi.visible or mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			continue
		var base_name: String = String(mi.name).trim_prefix("@").get_slice("@", 0).rstrip("0123456789")
		if not String(mi.name).begins_with("@") and not MERGED_PROP_NAMES.has(base_name):
			continue
		var key: String = _painted_key(mi)
		if key == "":
			continue
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mi)
	for key: String in groups:
		var members: Array = groups[key]
		if members.size() < 2:
			continue
		var mat := (members[0] as MeshInstance3D).get_active_material(0).duplicate() as ShaderMaterial
		mat.set_shader_parameter(&"top_color", Color.WHITE)
		mat.set_shader_parameter(&"bottom_color", Color.WHITE)
		var bundle := Node3D.new()
		for mi: MeshInstance3D in members:
			remove_child(mi)
			mi.owner = null
			bundle.add_child(mi)
		var merged := MeshInstance3D.new()
		merged.mesh = _merged_mesh(bundle)
		merged.material_override = mat
		_own(merged)
		merged.name = "PaintedProps"


## What _merge_painted_props() may merge `mi` with: props of equal key share every
## setting except their colours. "" = leave it alone.
func _painted_key(mi: MeshInstance3D) -> String:
	var key: String = ""
	for i: int in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(i) as ShaderMaterial
		if mat == null or mat.shader != PAINTED_PROP_SHADER or mat.next_pass != null:
			return ""
		var surface := mat.get_shader_parameter(&"surface") as Texture2D
		var own: String = "%s|%s|%s" % [surface.resource_path if surface != null else "",
				mat.get_shader_parameter(&"relief"), mat.get_shader_parameter(&"surface_px")]
		if key != "" and own != key:
			return ""
		key = own
	return key


func _own(node: VisualInstance3D) -> void:
	node.layers = RENDER_LAYER
	add_child(node)

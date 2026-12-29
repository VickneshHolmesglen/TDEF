class_name MonsterDustTrails
extends MultiMeshInstance3D

## Dust kicked up by running monsters (2026-12-29): small clouds behind every
## walker covering at least RUN_SPEED_CELLS a second, sized to its body and
## tinted like the map's road. It goes by the ground really covered, so a
## slowed runner stops raising dust and a hasted walker starts.
## No dust for flyers, or while burrowed, hidden, falling or in water, nor in the rain.
## The clouds stand in Hd2dScenery, so bodies in front of them hide them; all of
## them are one MultiMesh. A map without scenery has none. Reduce Motion: none.
## Example:
##   var trails := MonsterDustTrails.new()
##   trails.setup(scenery, func() -> Array[MonsterEntity]: return manager.active_monsters)

const RUN_SPEED_CELLS: float = 1.35
const MAX_PUFFS: int = 192
const PUFF_SECONDS: float = 0.7
const PUFF_DRIFT_PX: float = 12.0
const PUFF_ALPHA: float = 0.95
## Cloud radius per px of body width, and its limits.
const RADIUS_PER_WIDTH: float = 0.24
const RADIUS_RANGE: Vector2 = Vector2(8.0, 17.0)
## Ground covered between two clouds: this many radii, at least MIN_GAP_PX.
const GAP_PER_RADIUS: float = 2.4
const MIN_GAP_PX: float = 20.0
## Farther than this many gaps in one frame is a jump (a blink), not a run.
const JUMP_GAPS: float = 2.5
const TEXTURE_SIZE: int = 64

static var _cloud_texture: ImageTexture = null

var _scenery: Hd2dScenery = null
var _monsters: Callable = Callable()
var _tint: Color = Color.WHITE
## entity_id -> {at: Vector2 (last cloud), seen: Vector2, time: float (since the
## last cloud), radius: float, side: float}
var _runners: Dictionary[int, Dictionary] = {}
## {at, drift: Vector2, age, radius, mirror, tilt: float}, oldest first.
var _puffs: Array[Dictionary] = []


## `monsters` returns the live monsters. Adds itself to the scenery's dynamic root.
func setup(scenery: Hd2dScenery, monsters: Callable) -> void:
	_scenery = scenery
	_monsters = monsters
	layers = Hd2dScenery.RENDER_LAYER
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Clouds move every frame; a fixed box saves working out the bounds each time.
	custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.material = _cloud_material()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = MAX_PUFFS
	reset()
	_scenery.get_dynamic_root().add_child(self)


## Clears every cloud and takes the map's road colour. Call after the scenery is built.
func reset() -> void:
	_runners.clear()
	_puffs.clear()
	_tint = _scenery.profile.painted_lane.lerp(Color.WHITE, 0.65)
	multimesh.visible_instance_count = 0


## Clouds still showing.
func get_puff_count() -> int:
	return _puffs.size()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_follow_monsters(delta)
	_age_puffs(delta)
	_draw_puffs()


func _follow_monsters(delta: float) -> void:
	var running: Dictionary[int, Dictionary] = {}
	if not ReduceMotion.enabled() and _scenery.profile.weather != "rain":
		for entity: MonsterEntity in _monsters.call():
			if not is_instance_valid(entity) or not _raises_dust(entity):
				continue
			var id: int = entity.entity_id
			running[id] = _runners.get(id, {})
			if running[id].is_empty():
				running[id] = {"at": entity.global_position, "seen": entity.global_position, "time": 0.0,
						"radius": _radius_for(entity), "side": 1.0}
			_follow(running[id], entity.global_position, delta)
	_runners = running  # forgets the dead and those off the ground


## True for a monster whose feet are on dry ground and in plain sight.
func _raises_dust(entity: MonsterEntity) -> bool:
	if entity.resource.is_flying() or entity.burrowed or entity.stealth_hidden:
		return false
	var body: MonsterInstance = entity.monster_instance
	if body != null and (body.get_drop_lift() > 0.0 or body.is_in_maw()):
		return false
	return not GGrid.is_wading(GGrid.world_to_cell(entity.global_position))


func _radius_for(entity: MonsterEntity) -> float:
	var body: MonsterInstance = entity.monster_instance
	var model: UnitModel3D = body.get_model_3d() if body != null else null
	var width: float = model.bounds().size.x if model != null else 0.0
	return clampf(width * RADIUS_PER_WIDTH, RADIUS_RANGE.x, RADIUS_RANGE.y)


func _follow(runner: Dictionary, now: Vector2, delta: float) -> void:
	runner["time"] += delta
	var gap: float = maxf(MIN_GAP_PX, runner["radius"] * GAP_PER_RADIUS)
	var jumped: bool = now.distance_to(runner["seen"]) > gap * JUMP_GAPS
	runner["seen"] = now
	var moved: Vector2 = now - runner["at"]
	if not jumped and moved.length() < gap:
		return
	var speed: float = moved.length() / maxf(runner["time"], 0.001)
	runner["at"] = now
	runner["time"] = 0.0
	if not jumped and speed >= RUN_SPEED_CELLS * MonsterManager.CELL_SIZE:
		_drop_puff(runner, now, moved.normalized())


func _drop_puff(runner: Dictionary, feet: Vector2, way: Vector2) -> void:
	if _puffs.size() >= MAX_PUFFS:
		_puffs.pop_front()
	var radius: float = runner["radius"]
	var side: float = runner["side"]
	runner["side"] = -side
	var across: Vector2 = way.orthogonal() * side
	_puffs.append({"at": feet - way * radius + across * radius * 0.6, "drift": across * 0.5 - way * 0.8,
			"age": 0.0, "radius": radius * randf_range(0.8, 1.15), "mirror": side,
			"tilt": randf_range(-0.5, 0.5)})


func _age_puffs(delta: float) -> void:
	for puff: Dictionary in _puffs:
		puff["age"] += delta / PUFF_SECONDS
	while not _puffs.is_empty() and _puffs[0]["age"] >= 1.0:
		_puffs.pop_front()


func _draw_puffs() -> void:
	# The camera only pans, so facing it is one fixed tilt.
	var facing := Basis(Vector3.RIGHT, -deg_to_rad(_scenery.profile.camera_pitch_deg))
	for i: int in _puffs.size():
		var puff: Dictionary = _puffs[i]
		var t: float = puff["age"]
		var radius: float = puff["radius"] * (0.55 + 0.85 * sqrt(t))
		var at: Vector2 = puff["at"] + puff["drift"] * PUFF_DRIFT_PX * sqrt(t)
		var height: float = radius * 0.7 + puff["radius"] * 0.8 * t
		multimesh.set_instance_transform(i, Transform3D(
				facing * Basis(Vector3.BACK, puff["tilt"]) * Basis.from_scale(Vector3(radius * puff["mirror"], radius, radius)),
				_scenery.to_world(at, _scenery.ground_height(at) + height)))
		multimesh.set_instance_color(i, Color(_tint, PUFF_ALPHA * (1.0 - t * t)))
	multimesh.visible_instance_count = _puffs.size()


static func _cloud_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _cloud()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # every other cloud is mirrored
	return mat


## A white cloud of three lobes (HeroRollDust's) with a darker rim, made once.
static func _cloud() -> ImageTexture:
	if _cloud_texture != null:
		return _cloud_texture
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, true, Image.FORMAT_RGBA8)
	for y: int in TEXTURE_SIZE:
		for x: int in TEXTURE_SIZE:
			var p: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) / TEXTURE_SIZE * 2.0 - Vector2.ONE
			var inside: float = -1.0  # depth under the nearest lobe's edge
			for lobe: Vector2 in HeroRollDust.LOBES:
				inside = maxf(inside, 0.45 - p.distance_to(lobe * 0.55 + Vector2(0.0, 0.08)))
			var shade: float = lerpf(0.5, 1.0, smoothstep(0.06, 0.16, inside))
			image.set_pixel(x, y, Color(shade, shade, shade, smoothstep(0.0, 0.05, inside)))
	image.generate_mipmaps()
	_cloud_texture = ImageTexture.create_from_image(image)
	return _cloud_texture

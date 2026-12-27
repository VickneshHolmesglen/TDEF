class_name TownTrophies
extends Node

## The plinths and statues of the Sanctuary's Trophy Court (trophy-court spec
## 2026-12-27), standing in the town scenery: the bosses' own rigged models,
## cast in bronze, silver or gold by statue.gdshader and fitted to one size.
## TrophyCourt owns it and decides who stands where.
##
## Example:
##   var statues := TownTrophies.new()
##   add_child(statues)
##   statues.setup(scenery, trophies.bosses())
##   statues.place(0, 1)    # boss 0 in bronze, at once
##   statues.drop(0, 2)     # its silver statue comes down on the plinth
##   statues.wake(0)        # it comes to life for a moment

const PLINTH_PATH: String = "res://assets/art/props3d/trophy_plinth.gltf"
const STATUE_SHADER: Shader = preload("res://src/shaders/statue.gdshader")
## Top of the plinth in its own units (TOP_Z in trophy_plinth.py).
const PLINTH_TOP: float = 0.56
const PLINTH_PX: float = 38.0
## The kit's textures are too busy at this size: flat paint by material name.
const PLINTH_PAINT: Dictionary[String, Color] = {
	"tk_stone": Color(0.33, 0.29, 0.25), "tk_stone_lite": Color(0.42, 0.38, 0.32),
	"tk_stone_dark": Color(0.24, 0.21, 0.19), "tk_brass": Color(0.6, 0.41, 0.17),
}
const COLUMNS: int = 6
## Where the front edge of the first plinth's row meets the ground (town px),
## and the step to the next.
const ORIGIN: Vector2 = Vector2(82.0, 208.0)
const STEP: Vector2 = Vector2(58.0, 80.0)
## The court on the ground and everything standing on it (town px).
const AREA: Rect2 = Rect2(50.0, 130.0, 352.0, 166.0)
## The most a statue may take up on screen (town px).
const STATUE_SIZE: Vector2 = Vector2(50.0, 52.0)
## Turned a little from the viewer, so face and flank show.
const FACING: Vector2 = Vector2(0.45, 1.0)
## Flyers dive toward the viewer, who sees their flat wings from above.
const FLYER_DIVE_DEGREES: float = -32.0
## dark, mid and bright of bronze, silver and gold.
const METALS: Array[Array] = [
	[Color(0.23, 0.11, 0.07), Color(0.64, 0.36, 0.18), Color(1.0, 0.77, 0.5)],
	[Color(0.2, 0.23, 0.32), Color(0.62, 0.67, 0.76), Color(1.0, 1.0, 1.0)],
	[Color(0.42, 0.2, 0.03), Color(0.95, 0.66, 0.14), Color(1.0, 0.96, 0.62)],
]
const DROP_HEIGHT_PX: float = 260.0
const DROP_SECONDS: float = 0.34
const SETTLE_SECONDS: float = 0.3
const GLOW_SECONDS: float = 0.5
const WAKE_SECONDS: float = 0.14
const AWAKE_SECONDS: float = 0.85
const HARDEN_SECONDS: float = 0.45

var _scenery: Hd2dScenery = null
var _bosses: Array[StringName] = []
## All plinths in one: few draw calls.
var _plinths: MultiMeshInstance3D = null
## One per boss; null while the plinth is empty.
var _statues: Array[UnitModel3D] = []
var _materials: Array[ShaderMaterial] = []
var _fit: Array[float] = []
var _tweens: Array[Tween] = []
## The time of day's wash over the statues, which light themselves.
var _tint: Color = Color(0.0, 0.0, 0.0, 0.0)


func _exit_tree() -> void:
	_clear()


## Where plinth `index` stands: the middle of its base, town px.
static func spot(index: int) -> Vector2:
	return ORIGIN + STEP * Vector2(index % COLUMNS, index / COLUMNS) - Vector2(0.0, PLINTH_PX * 0.5)


## What plinth and statue cover on screen (town px).
static func screen_rect(index: int) -> Rect2:
	var foot: Vector2 = spot(index) + Vector2(0.0, PLINTH_PX * 0.5)
	var height: float = STEP.y - 4.0
	return Rect2(foot - Vector2(STEP.x * 0.5 - 1.0, height), Vector2(STEP.x - 2.0, height))


## Puts up one empty plinth per boss, dropping what stood there before.
func setup(scenery: Hd2dScenery, bosses: Array[StringName]) -> void:
	_clear()
	_scenery = scenery
	_bosses = bosses
	_plinths = _build_plinths(bosses.size())
	_scenery.get_dynamic_root().add_child(_plinths)
	for index: int in bosses.size():
		_statues.append(null)
		_materials.append(null)
		_fit.append(1.0)
		_tweens.append(null)


## Puts the statues in the light of a time of day.
func set_daylight(time: TownTimeResource) -> void:
	_tint = time.folk_tint
	for statue: UnitModel3D in _statues:
		if statue != null:
			statue.set_base_tint(_tint)


## Stands the statue of boss `index` on its plinth in `metal` (1 bronze to 3
## gold), or takes it away for 0.
func place(index: int, metal: int) -> void:
	_stop(index)
	if metal <= 0:
		if _statues[index] != null:
			_statues[index].queue_free()
			_statues[index] = null
		return
	if _statues[index] == null and not _build(index):
		return
	for shade: int in 3:
		_materials[index].set_shader_parameter([&"dark", &"mid", &"bright"][shade], METALS[metal - 1][shade])
	_rest(index)


## The statue comes down from above in `metal` and rings. `landed` is called as
## it touches the plinth. Under Reduce Motion it is simply there.
func drop(index: int, metal: int, landed: Callable = Callable()) -> void:
	place(index, metal)
	var statue: UnitModel3D = _statues[index]
	if statue == null or ReduceMotion.enabled():
		if landed.is_valid():
			landed.call()
		return
	var rest: Vector3 = statue.position
	var tween: Tween = _restart(index)
	_materials[index].set_shader_parameter(&"glow", 1.0)
	statue.position = rest + Vector3.UP * DROP_HEIGHT_PX
	tween.tween_property(statue, "position", rest, DROP_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if landed.is_valid():
		tween.tween_callback(landed)
	tween.tween_method(_squash.bind(index), 1.0, 0.0, SETTLE_SECONDS)
	tween.parallel().tween_method(_set_material.bind(index, &"glow"), 1.0, 0.0, GLOW_SECONDS)


## The statue gets its colours back, strikes as in battle and hardens again.
## Returns false for an empty plinth.
func wake(index: int) -> bool:
	var statue: UnitModel3D = _statues[index]
	if statue == null:
		return false
	_stop(index)
	_rest(index)
	statue.play_attack(_is_flyer(_bosses[index]))
	var tween: Tween = _restart(index)
	tween.tween_method(_set_material.bind(index, &"life"), 0.0, 1.0, WAKE_SECONDS)
	tween.tween_interval(AWAKE_SECONDS)
	tween.tween_method(_set_material.bind(index, &"life"), 1.0, 0.0, HARDEN_SECONDS)
	return true


## The statue on plinth `index`, or null (for tests and live checks).
func get_statue(index: int) -> UnitModel3D:
	return _statues[index]


func get_plinth_count() -> int:
	return _plinths.multimesh.instance_count if _plinths != null else 0


func _build_plinths(count: int) -> MultiMeshInstance3D:
	var source := (load(PLINTH_PATH) as PackedScene).instantiate() as Node3D
	var model := source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh := model.mesh.duplicate() as ArrayMesh
	for surface: int in mesh.get_surface_count():
		var paint := ShaderMaterial.new()
		paint.shader = TowerModel3D.PAINTED_TOWER_SHADER
		paint.set_shader_parameter(&"albedo_color",
				PLINTH_PAINT.get(mesh.surface_get_material(surface).resource_name, Color.WHITE))
		mesh.surface_set_material(surface, paint)
	source.free()
	var plinths := MultiMeshInstance3D.new()
	plinths.name = "TrophyPlinths"
	plinths.layers = Hd2dScenery.RENDER_LAYER
	plinths.multimesh = MultiMesh.new()
	plinths.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	plinths.multimesh.mesh = mesh
	plinths.multimesh.instance_count = count
	for index: int in count:
		plinths.multimesh.set_instance_transform(index,
				Transform3D(Basis.from_scale(Vector3.ONE * PLINTH_PX), _foot(index)))
	return plinths


## The middle of plinth `index`'s base in the scenery.
func _foot(index: int) -> Vector3:
	return _scenery.to_world(spot(index), _scenery.ground_height(spot(index)))


func _build(index: int) -> bool:
	var boss: StringName = _bosses[index]
	if not UnitModel3D.has_model(boss):
		push_warning("[TownTrophies] no model for %s" % boss)
		return false
	var statue := UnitModel3D.new()
	statue.name = "TrophyStatue_%d" % index
	_scenery.get_dynamic_root().add_child(statue)
	statue.build(boss)
	var pitch: float = deg_to_rad(_scenery.profile.camera_pitch_deg)
	statue.advance(Vector3.ZERO, FACING, 0.0, _scenery.get_z_stretch())  # shows it, sets the facing
	if _is_flyer(boss):
		statue.rotation.z = deg_to_rad(FLYER_DIVE_DEGREES)
	var box: AABB = statue.bounds()
	var on_screen := Vector2(box.size.x, box.size.y * cos(pitch) + box.size.z * sin(pitch) * 0.5)
	_fit[index] = minf(STATUE_SIZE.x / on_screen.x, STATUE_SIZE.y / on_screen.y)
	statue.set_body_scale(_fit[index])
	_statues[index] = statue
	_materials[index] = _cast(statue)
	statue.set_base_tint(_tint)
	return true


## One metal material for the whole statue, keeping its painted texture.
func _cast(statue: UnitModel3D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = STATUE_SHADER
	for node: Node in statue.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var paint := mesh.get_active_material(0) as BaseMaterial3D
		if paint != null:
			material.set_shader_parameter(&"albedo_tex", paint.albedo_texture)
			material.set_shader_parameter(&"albedo_color", paint.albedo_color)
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # the plinth's is enough
	return material


## At rest on the plinth, metal through and through: the middle of the model's
## bounds over the cap, its lowest point on it (flyers are modelled in the air).
func _rest(index: int) -> void:
	var statue: UnitModel3D = _statues[index]
	statue.set_body_scale(_fit[index])
	statue.position = Vector3.ZERO
	var box: AABB = statue.bounds()
	var middle := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	statue.position = _foot(index) + Vector3.UP * PLINTH_TOP * PLINTH_PX - middle
	_set_material(0.0, index, &"life")
	_set_material(0.0, index, &"glow")


func _set_material(value: float, index: int, parameter: StringName) -> void:
	_materials[index].set_shader_parameter(parameter, value)


## Landing: flattened by `amount` and springing back.
func _squash(amount: float, index: int) -> void:
	var give: float = 0.22 * amount * cos(amount * TAU)
	_statues[index].set_body_scale(_fit[index])
	_statues[index].scale *= Vector3(1.0 + give * 0.6, 1.0 - give, 1.0 + give * 0.6)


static func _is_flyer(boss: StringName) -> bool:
	var monster: MonsterResource = GGameDataRegistry.get_monster_resource(boss)
	return monster != null and monster.movement_type == "flying"


func _restart(index: int) -> Tween:
	_stop(index)
	_tweens[index] = create_tween()
	return _tweens[index]


func _stop(index: int) -> void:
	if _tweens[index] != null and _tweens[index].is_valid():
		_tweens[index].kill()


## The models live under Hd2dScenery, so they have to go with this node.
func _clear() -> void:
	for index: int in _tweens.size():
		_stop(index)
	for model: Node3D in _statues + ([_plinths] as Array):
		if is_instance_valid(model):
			model.queue_free()
	_plinths = null
	_statues.clear()
	_materials.clear()
	_fit.clear()
	_tweens.clear()

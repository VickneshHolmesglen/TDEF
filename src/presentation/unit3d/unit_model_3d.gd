class_name UnitModel3D
extends Node3D

## One rigged 3D unit, a monster or the hero (ADR-0045 "Creatures:
## illustrated look"). Lives under Hd2dScenery's dynamic root; its owner
## (MonsterInstance or Hero) places it every frame and frees it with itself.
## Models are glb exports of tools/asset-pipeline/blender/rigged_monster.py
## (and bestiary.py / hero_model.py on top of it): one skinned mesh, an unlit
## painted texture, one "<id>_walk" action, copied to MODEL_DIR. A unit
## without a model keeps its 2D sprite. set_attachments() adds skinned extras
## (the hero's gear) bound to the same skeleton.
##
## Example:
##   if UnitModel3D.has_model(&"goblin_runner"):
##       var m := UnitModel3D.new()
##       scenery.get_dynamic_root().add_child(m)
##       m.build(&"goblin_runner", 1.0)
##       m.advance(scenery.to_world(p), moved_2d, delta, scenery.get_z_stretch())

const MODEL_DIR: String = "res://assets/art/units3d/"
## Skinned extras worn on a model (the hero's gear): each glb holds the same
## armature plus one skinned mesh, rebound to this model's skeleton by bone
## name (tools/asset-pipeline/blender/gear_model.py).
const ATTACHMENT_DIR: String = "res://assets/art/units3d/gear/"
## Blender metres -> scenery pixels (a 1.1 m goblin stands ~0.9 cell tall).
const PX_PER_METRE: float = 52.0
## Per-model size on top of PX_PER_METRE (and the tier scale): small swarm
## creatures are modelled at life size, which would draw them at a third of
## the 2D sprite they replace; this keeps every monster readable at about the
## footprint its sprite had.
const MODEL_SCALE: Dictionary[StringName, float] = {
	&"spore_skitterling": 1.7,
	&"brood_sac": 1.4,
	&"ashwing_moth": 1.3,
	&"rift_hound": 1.1,
	&"bog_lurker_elite": 1.15,
	# Bog slime family (2026-12-16): one model, three sizes.
	&"bog_slime_great": 1.75,
	&"bog_slime": 1.2,
	&"bog_slimelet": 0.8,
	# Broodmother (flying carrier, 2026-12-18): a bigger moth with its sac.
	&"ashwing_broodmother": 1.75,
}
## Monsters drawn with another id's model file (a family that shares one
## mesh at different MODEL_SCALE sizes).
const MODEL_ALIAS: Dictionary[StringName, StringName] = {
	&"bog_slime_great": &"bog_slime",
	&"bog_slimelet": &"bog_slime",
}
## The rig's walk action: frame 1 is the rest pose, frames 2-6 one loop
## (phase 0, 90, 180, 270, back to 0) at 24 fps.
const REST_TIME: float = 1.0 / 24.0
const LOOP_START: float = 2.0 / 24.0
const LOOP_LENGTH: float = 4.0 / 24.0
## Ground travel (2D px) per walk loop: the cycle is driven by distance moved,
## so the feet keep pace with any speed (slows, hastes, water).
const STRIDE_PX: float = 34.0
## Below this many px of travel per frame the creature stands still.
const MOVE_EPSILON: float = 0.05
## Turn rate toward the travel direction (radians per second).
const TURN_SPEED: float = 12.0
const HIT_FLASH_DURATION: float = 0.18

var _player: AnimationPlayer = null
var _walk: StringName = &""
var _phase: float = 0.0
var _yaw: float = 0.0
var _has_yaw: bool = false
var _overlay: StandardMaterial3D = null
var _overlay_tween: Tween = null
## Lasting wash under the play_tint flashes (set_base_tint); null = none.
var _base_overlay: StandardMaterial3D = null
var _meshes: Array[GeometryInstance3D] = []
var _skeleton: Skeleton3D = null
var _alpha: float = 1.0
## Scale set by build(); set_body_scale() multiplies it.
var _base_scale: Vector3 = Vector3.ONE
## Attachment id -> the meshes it added under _skeleton.
var _attachments: Dictionary[StringName, Array] = {}


## True when a model file exists for this monster id.
static func has_model(monster_id: StringName) -> bool:
	return ResourceLoader.exists(_path(monster_id))


static func _path(monster_id: StringName) -> String:
	return MODEL_DIR + String(MODEL_ALIAS.get(monster_id, monster_id)) + ".glb"


## True when an attachment (gear) model exists for this id.
static func has_attachment(attachment_id: StringName) -> bool:
	return ResourceLoader.exists(ATTACHMENT_DIR + String(attachment_id) + ".glb")


## Draws the model at `body_scale` x its built size (a Splitting brood: 0.7).
## Example: `model.set_body_scale(0.7)`
func set_body_scale(body_scale: float) -> void:
	scale = _base_scale * body_scale


## Instances the model. size_scale: 1.0 for STANDARD/ELITE; bosses read larger.
func build(monster_id: StringName, size_scale: float = 1.0) -> void:
	var scene: PackedScene = load(_path(monster_id)) as PackedScene
	var root: Node3D = scene.instantiate() as Node3D
	add_child(root)
	_base_scale = Vector3.ONE * PX_PER_METRE * size_scale * MODEL_SCALE.get(monster_id, 1.0)
	scale = _base_scale
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var mesh := node as GeometryInstance3D
		mesh.layers = Hd2dScenery.RENDER_LAYER
		_meshes.append(mesh)
	var skeletons: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
	_skeleton = skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
	_player = root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player != null:
		for anim_name: StringName in _player.get_animation_list():
			if String(anim_name).ends_with("walk"):
				_walk = anim_name
		if _walk != &"":
			_player.assigned_animation = _walk
			_player.seek(REST_TIME, true)
	visible = false  # until the first advance() places it


## Wears exactly `ids` (attachment ids, see has_attachment): adds the missing
## ones, removes the rest. Each attachment's meshes move onto this model's
## skeleton, so they walk with it and take its flashes and fades.
## Example: hero_model.set_attachments([&"iron_helm", &"hero_hammer"])
func set_attachments(ids: Array[StringName]) -> void:
	for attachment_id: StringName in _attachments.keys():
		if not ids.has(attachment_id):
			for mesh: GeometryInstance3D in _attachments[attachment_id]:
				_meshes.erase(mesh)
				mesh.queue_free()
			_attachments.erase(attachment_id)
	if _skeleton == null:
		return
	for attachment_id: StringName in ids:
		if not _attachments.has(attachment_id) and has_attachment(attachment_id):
			_attachments[attachment_id] = _attach(attachment_id)


## Attachment ids currently worn.
func get_attachments() -> Array[StringName]:
	return _attachments.keys()


## Rest-pose bounds of the body and worn attachments in this model's parent
## space (scale included). Lets a UI viewport frame the whole figure.
func bounds() -> AABB:
	var box := AABB()
	var first: bool = true
	for mesh: GeometryInstance3D in _meshes:
		if not is_instance_valid(mesh) or mesh.is_queued_for_deletion():
			continue
		var to_parent: Transform3D = transform * _relative_transform(mesh)
		var part: AABB = to_parent * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


## `node`'s transform relative to this model (works out of the scene tree).
func _relative_transform(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != self:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


func _attach(attachment_id: StringName) -> Array:
	var scene: PackedScene = load(ATTACHMENT_DIR + String(attachment_id) + ".glb") as PackedScene
	var root: Node = scene.instantiate()
	var added: Array = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var local: Transform3D = mesh.transform
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
		_skeleton.add_child(mesh)
		mesh.transform = local
		mesh.skeleton = NodePath("..")
		mesh.layers = Hd2dScenery.RENDER_LAYER
		mesh.transparency = 1.0 - _alpha
		if not _meshes.is_empty():
			mesh.material_overlay = _meshes[0].material_overlay
		_meshes.append(mesh)
		added.append(mesh)
	root.free()
	return added


## Places the model at `world` (scenery space), turns it toward its 2D travel
## `moved` and steps the walk by the distance covered; standing still shows the
## rest pose. z_stretch: Hd2dScenery.get_z_stretch(), so the facing matches
## what the player sees.
func advance(world: Vector3, moved: Vector2, delta: float, z_stretch: float) -> void:
	position = world
	visible = true
	var dist: float = moved.length()
	if dist > MOVE_EPSILON:
		# Models face +X; a 2D step (dx, dy) is (dx, 0, dy * z_stretch) in 3D.
		var target: float = atan2(-moved.y * z_stretch, moved.x)
		if not _has_yaw:
			_yaw = target
			_has_yaw = true
		else:
			_yaw = lerp_angle(_yaw, target, minf(1.0, TURN_SPEED * delta))
		rotation.y = _yaw
		_phase = fposmod(_phase + dist / STRIDE_PX, 1.0)
		_pose(LOOP_START + _phase * LOOP_LENGTH)
	else:
		_pose(REST_TIME)


func _pose(time: float) -> void:
	if _player != null and _walk != &"":
		_player.seek(time, true)


## Brief white flash when the creature takes damage.
func play_hit_flash() -> void:
	play_tint(Color(1, 1, 1, 0.8), HIT_FLASH_DURATION)


## Colour wash over the whole model that fades out over `seconds`.
func play_tint(color: Color, seconds: float) -> void:
	if _overlay == null:
		_overlay = StandardMaterial3D.new()
		_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Set per wash and removed after: an overlay left on at alpha 0 still
	# costs a transparent pass for the rest of the mission.
	_set_overlay(_overlay)
	if _overlay_tween != null and _overlay_tween.is_valid():
		_overlay_tween.kill()
	_overlay.albedo_color = color
	_overlay_tween = create_tween()
	_overlay_tween.tween_property(_overlay, "albedo_color:a", 0.0, seconds)
	_overlay_tween.tween_callback(func() -> void: _set_overlay(_base_overlay))


## A lasting colour wash (a necromancer's risen body); flashes from play_tint
## fade back to it. A transparent overlay pass, so only for a few units.
## Example: `model.set_base_tint(Color(0.7, 1.0, 0.8, 0.35))`
func set_base_tint(color: Color) -> void:
	if _base_overlay == null:
		_base_overlay = StandardMaterial3D.new()
		_base_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_base_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_base_overlay.albedo_color = color
	if _overlay_tween == null or not _overlay_tween.is_valid():
		_set_overlay(_base_overlay)


func _set_overlay(overlay: Material) -> void:
	for mesh: GeometryInstance3D in _meshes:
		mesh.material_overlay = overlay


## Fades the whole model (stealth): 1.0 opaque, 0.0 invisible.
func set_alpha(alpha: float) -> void:
	_alpha = alpha
	for mesh: GeometryInstance3D in _meshes:
		mesh.transparency = 1.0 - alpha

class_name TowerModel3D
extends Node3D

## One assembled 3D tower (ADR-0043, spec 2026-11-07-3d-towers-design §5.1-5.3,
## §5.6, §5.8). Lives under Hd2dScenery; TowerInstance owns and positions it.
##
## Pieces are .gltf files from tools/asset-pipeline/blender/tower_kit.py:
## base -> shaft on the base's `Seat` -> crown on the shaft's `Seat`. Only the
## crown's `Crown` pivot turns. `Tier2`..`Tier4` groups add detail up to the
## tower's Foundation tier. All units here are kit units (1 = about one cell
## across); the node is scaled by PX_PER_UNIT into Hd2dScenery's pixel world.

const PIECE_DIR: String = "res://assets/art/towers3d/"
const PIECE_EXT: String = ".gltf"
## Kit units -> 2D gameplay pixels (pilot looked right between 38 and 45).
const PX_PER_UNIT: float = 40.0
## Idle sweep speed variation per tower, so neighbours never turn in step.
const IDLE_SPEED_VARIATION: float = 0.2
const PUNCH_SCALE: float = 1.12
const PUNCH_DURATION: float = 0.15
const HIT_FLASH_DURATION: float = 0.18
## TowerCrownMotion.slam_node: height it hangs at (kit units), and the seconds it
## takes to drop, lie and be hauled up again.
const SLAM_LIFT: float = 0.26
const SLAM_DROP_SECONDS: float = 0.06
const SLAM_REST_SECONDS: float = 0.14
const SLAM_HAUL_SECONDS: float = 0.55
## TowerCrownMotion.load_node: seconds it stays away, and takes to grow back.
const LOAD_WAIT_SECONDS: float = 0.5
const LOAD_GROW_SECONDS: float = 0.35
## A crown's `Gem0`, `Gem1`.. pivots hover, turning and bobbing (kit units).
const GEM_TURN_DEG: float = 75.0
const GEM_BOB_HEIGHT: float = 0.05
const GEM_BOB_SECONDS: float = 2.6
## Overlay colour of a jammed tower: the jinx smoke's grey-violet, half strength.
const JAM_TINT: Color = Color(0.42, 0.3, 0.55, 0.5)
## Build animation (2026-12-10): base, shaft and crown drop in one by one,
## each landing with a squash (TowerInstance adds dust and a thud). Kit units.
const BUILD_DROP_HEIGHT: float = 2.4
const BUILD_DROP_SECONDS: float = 0.17
const BUILD_GAP_SECONDS: float = 0.06
const BUILD_SQUASH: Vector3 = Vector3(1.1, 0.84, 1.1)
const BUILD_SQUASH_SECONDS: float = 0.14
## Sell: the pieces lift off in reverse (crown first) and shrink away.
const REMOVE_LIFT: float = 1.4
const REMOVE_PIECE_SECONDS: float = 0.18
const REMOVE_STAGGER: float = 0.09
const RANK_POP_DURATION: float = 0.3
## Pennant pole stands on the base's top ring, left of the shaft: the right
## side is where TowerInstance draws the 2D perk badge.
const RANK_1_SIDE_OFFSET: float = -0.47

## Painted-vector style (ADR-0045): textured tower materials re-shaded with
## banded light. One converted material per source material, shared.
const PAINTED_TOWER_SHADER: Shader = preload("res://src/shaders/painted_tower.gdshader")
## The same for meshes with a second UV map, which says how the wind moves them.
const PAINTED_CLOTH_SHADER: Shader = preload("res://src/shaders/painted_tower_cloth.gdshader")
static var _painted_cache: Dictionary = {}  # [source Material instance id, look id, still, flutters, is a crystal] -> ShaderMaterial
var _painted_style: bool = false
## The look the tower wears (painted style only), null for its own colours. Set
## it before set_painted_style().
var skin: TowerSkinResource = null

## A piece (0 base, 1 shaft, 2 crown) finished its build drop and landed.
signal piece_landed(index: int)

var _crown: Node3D = null
## Base, shaft and crown roots in build order, with their seated positions.
var _pieces: Array[Node3D] = []
var _piece_rest: Array[Vector3] = []
## Kit file of each piece, and the tier shown (TowerMeshMerger).
var _piece_paths: Array[String] = []
var _tier: int = 1
var _build_tween: Tween = null
var _squash_tween: Tween = null
var _spin: Node3D = null
var _slam: Node3D = null
var _load: Node3D = null
var _load_tween: Tween = null
var _gems: Array[Node3D] = []
var _gem_rest: Array[Transform3D] = []
var _gem_seconds: float = 0.0
var _motion: TowerCrownMotion = null
var _aim: TowerAim = null
var _flash_overlay: StandardMaterial3D = null
var _jam_overlay: StandardMaterial3D = null
var _jammed: bool = false
var _punch_tween: Tween = null
var _flash_tween: Tween = null
## Anchor points (kit units, this node's space) found at build time.
var _base_seat: Vector3 = Vector3.ZERO
var _shaft_front: Vector3 = Vector3.ZERO
var _crown_foot: Vector3 = Vector3.ZERO


## True when the base, shaft and crown files for this combination exist.
## crown_key is a weapon key (&"siege") or a family top (&"top_octagon").
static func has_models(shape: StringName, crown_key: StringName) -> bool:
	for path: String in [_base_path(shape), _shaft_path(shape), _crown_path(crown_key)]:
		if not ResourceLoader.exists(path):
			return false
	return true


static func _base_path(shape: StringName) -> String:
	return PIECE_DIR + "base_" + String(shape) + PIECE_EXT


static func _shaft_path(shape: StringName) -> String:
	return PIECE_DIR + "shaft_" + String(shape) + PIECE_EXT


static func _crown_path(crown_key: StringName) -> String:
	var key: String = String(crown_key)
	return PIECE_DIR + (key if key.begins_with("top_") else "weapon_" + key) + PIECE_EXT


## Builds the tower. z_stretch: Hd2dScenery's ground depth stretch, so aim
## directions match what the player sees. rng_seed: per-tower seed for the
## start yaw and idle speed variation.
func build(shape: StringName, crown_key: StringName, tier: int, z_stretch: float, rng_seed: int) -> void:
	build_parts(shape, shape, crown_key, tier, z_stretch, rng_seed)


## True when a single piece file exists: kind is "base", "shaft" or "crown".
static func has_piece(kind: String, key: StringName) -> bool:
	match kind:
		"base":
			return ResourceLoader.exists(_base_path(key))
		"shaft":
			return ResourceLoader.exists(_shaft_path(key))
	return ResourceLoader.exists(_crown_path(key))


## Like build(), with the base and shaft from different families (the
## Inventory preview mixes them; any piece seats on any other via `Seat`).
func build_parts(base_shape: StringName, shaft_shape: StringName, crown_key: StringName, tier: int,
		z_stretch: float, rng_seed: int) -> void:
	_finish_build()
	_pieces.clear()
	_piece_rest.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	scale = Vector3.ONE * PX_PER_UNIT
	var base: Node3D = _add_piece(_base_path(base_shape), Vector3.ZERO)
	var shaft: Node3D = _add_piece(_shaft_path(shaft_shape), _seat_offset(base))
	var crown_root: Node3D = _add_piece(_crown_path(crown_key), shaft.position + _seat_offset(shaft))
	_pieces = [base, shaft, crown_root]
	_piece_rest = [base.position, shaft.position, crown_root.position]
	_piece_paths = [_base_path(base_shape), _shaft_path(shaft_shape), _crown_path(crown_key)]
	_base_seat = _seat_offset(base)
	_crown_foot = crown_root.position
	var shaft_box: AABB = _local_aabb(shaft)
	_shaft_front = Vector3(0.0, shaft_box.get_center().y, shaft_box.end.z)
	_crown = crown_root.find_child("Crown", true, false) as Node3D
	if _crown == null:
		_crown = crown_root
	_motion = TowerCrownMotion.for_crown(crown_key)
	_spin = _crown.find_child(String(_motion.spin_node), true, false) as Node3D if _motion.spin_node != &"" else null
	_slam = _crown.find_child(String(_motion.slam_node), true, false) as Node3D if _motion.slam_node != &"" else null
	if _slam != null:
		_slam.position.y = SLAM_LIFT
	_load = _crown.find_child(String(_motion.load_node), true, false) as Node3D if _motion.load_node != &"" else null
	_gems.clear()
	_gem_rest.clear()
	for gem: Node in _crown.find_children("Gem?", "Node3D", false, false):
		_gems.append(gem as Node3D)
		_gem_rest.append((gem as Node3D).transform)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var idle_speed: float = _motion.idle_speed_deg * (1.0 + rng.randf_range(-IDLE_SPEED_VARIATION, IDLE_SPEED_VARIATION))
	if _motion.idle_mode == TowerCrownMotion.IdleMode.NONE:
		idle_speed = 0.0
	# A crown that never turns keeps its front to the player.
	var turns: bool = _motion.aims or _motion.idle_mode != TowerCrownMotion.IdleMode.NONE
	_aim = TowerAim.new(rng.randf_range(-PI, PI) if turns else 0.0, idle_speed, _motion.track_speed_deg, _motion.aims)
	_aim.z_stretch = z_stretch
	_gem_seconds = rng.randf_range(0.0, GEM_BOB_SECONDS)  # neighbours bob out of step
	_apply_layers(self)
	set_tier(tier)
	show_parts("Glow", 0)  # a Prism Horn starts cold
	_apply_yaw(0.0)


func _add_piece(path: String, offset: Vector3) -> Node3D:
	var scene: PackedScene = load(path) as PackedScene
	var piece: Node3D = scene.instantiate() as Node3D
	add_child(piece)
	piece.position = offset
	return piece


func _seat_offset(piece: Node3D) -> Vector3:
	var seat: Node3D = piece.find_child("Seat", true, false) as Node3D
	return seat.position if seat != null else Vector3.ZERO


func _apply_layers(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
	for child: Node in node.get_children():
		_apply_layers(child)


## Shows every TierN detail group with N <= tier.
func set_tier(tier: int) -> void:
	_tier = tier
	for t: int in [2, 3, 4]:
		for group: Node in find_children("Tier%d" % t, "", true, false):
			(group as Node3D).visible = t <= tier
	if _painted_style:
		_merge_pieces()


## One draw per moving part instead of one per kit material (ADR-0050).
func _merge_pieces() -> void:
	for i: int in _pieces.size():
		TowerMeshMerger.merge(_pieces[i], _piece_paths[i], _tier, skin)


## Turns toward a 2D gameplay direction; tracking lapses after hold_seconds.
func aim_at(direction_2d: Vector2, hold_seconds: float) -> void:
	if _aim != null:
		_aim.set_target(direction_2d, hold_seconds)


## Drops the target; the crown resumes its idle sweep from where it points.
func clear_aim() -> void:
	if _aim != null:
		_aim.clear_target()


func is_tracking() -> bool:
	return _aim != null and _aim.is_tracking()


func _process(delta: float) -> void:
	if _aim == null:
		return
	_apply_yaw(delta)
	if not _gems.is_empty() and not ReduceMotion.enabled():
		_float_gems(delta)


## Turns the crown's gems about their own axis and bobs them, one after another.
func _float_gems(delta: float) -> void:
	_gem_seconds += delta
	var turn := Basis(Vector3.UP, deg_to_rad(GEM_TURN_DEG) * _gem_seconds)
	for i: int in _gems.size():
		var rest: Transform3D = _gem_rest[i]
		var bob: float = GEM_BOB_HEIGHT * sin(TAU * (_gem_seconds / GEM_BOB_SECONDS + i / 3.0))
		_gems[i].transform = Transform3D(rest.basis * turn, rest.origin + Vector3.UP * bob)


func _apply_yaw(delta: float) -> void:
	var tracking: bool = _aim.is_tracking()
	var yaw: float = _aim.step(delta)
	if _spin != null and not tracking:
		# SPIN crowns turn only their spinning part while idle.
		_spin.rotation.y = yaw
	else:
		_crown.rotation.y = yaw


## Short scale pulse on the crown when the tower fires; a slam_node drops instead.
func play_punch() -> void:
	if _crown == null:
		return
	if _punch_tween != null and _punch_tween.is_valid():
		_punch_tween.kill()
	_send_load()
	if _slam != null:
		_punch_tween = create_tween()
		_punch_tween.tween_property(_slam, "position:y", 0.0, SLAM_DROP_SECONDS).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		_punch_tween.tween_property(_slam, "position:y", SLAM_LIFT, SLAM_HAUL_SECONDS).set_delay(SLAM_REST_SECONDS) \
				.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		return
	_crown.scale = Vector3.ONE
	_punch_tween = create_tween()
	_punch_tween.tween_property(_crown, "scale", Vector3.ONE * PUNCH_SCALE, PUNCH_DURATION * 0.4)
	_punch_tween.tween_property(_crown, "scale", Vector3.ONE, PUNCH_DURATION * 0.6)


## Hides the load_node, if the crown has one, and grows it back.
func _send_load() -> void:
	if _load == null:
		return
	if _load_tween != null and _load_tween.is_valid():
		_load_tween.kill()
	_load.scale = Vector3.ONE * 0.01
	_load_tween = create_tween()
	_load_tween.tween_property(_load, "scale", Vector3.ONE, LOAD_GROW_SECONDS).set_delay(LOAD_WAIT_SECONDS) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## Hides the load_node for good (a moth of its own stands in for it) and returns
## how high over the tower's foot it sat, in world units; 0 without one.
## Example: var perch: float = model.take_load()
func take_load() -> float:
	if _load == null:
		return 0.0
	_load.visible = false
	return (_crown_foot.y + _crown.position.y + _load.position.y) * PX_PER_UNIT


## Shows the first `count` of the crown's nodes named `prefix`0, `prefix`1 and so
## on, and hides the rest. One that was hidden swells up.
## Example: model.show_parts("Egg", 3)
func show_parts(prefix: String, count: int) -> void:
	var index: int = 0
	var part: Node3D = find_child(prefix + "0", true, false) as Node3D
	while part != null:
		if index < count and not part.visible:
			part.scale = Vector3.ONE * 0.05
			create_tween().tween_property(part, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		part.visible = index < count
		index += 1
		part = find_child(prefix + str(index), true, false) as Node3D


## Brief white flash over the whole tower when it takes damage.
func play_hit_flash() -> void:
	if _flash_overlay == null:
		_flash_overlay = StandardMaterial3D.new()
		_flash_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Assigned per flash and removed after: an overlay left on at alpha 0 still
	# costs a transparent pass per mesh for the rest of the mission.
	_set_flash_overlay(_flash_overlay)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_overlay.albedo_color = Color(1, 1, 1, 0.8)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_overlay, "albedo_color:a", 0.0, HIT_FLASH_DURATION)
	_flash_tween.tween_callback(_restore_overlay)


## Saboteur jam (2026-12-09): holds a smoky violet wash over the whole tower
## while it is jammed, so a silent tower reads as disabled at a glance. A hit
## flash still shows on top and hands the overlay back to the wash after.
## Example: model.set_jammed(true)
func set_jammed(jammed: bool) -> void:
	_jammed = jammed
	if jammed and _jam_overlay == null:
		_jam_overlay = StandardMaterial3D.new()
		_jam_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_jam_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_jam_overlay.albedo_color = JAM_TINT
	if _flash_tween != null and _flash_tween.is_valid():
		return
	_restore_overlay()


## True while set_jammed(true) holds the jam wash.
func is_jammed() -> bool:
	return _jammed


func _restore_overlay() -> void:
	_set_flash_overlay(_jam_overlay if _jammed else null)


func _set_flash_overlay(overlay: Material) -> void:
	for mesh: Node in find_children("*", "GeometryInstance3D", true, false):
		(mesh as GeometryInstance3D).material_overlay = overlay


## Sell (2026-12-10): the build in reverse. The crown lifts off and shrinks
## away first, then the shaft, then the base; on_done runs when the base is
## gone (the owner frees itself).
## Example: model.play_remove(queue_free)
func play_remove(on_done: Callable) -> void:
	_finish_build()
	if _pieces.is_empty():
		on_done.call()
		return
	var tween: Tween = create_tween().set_parallel(true)
	var count: int = _pieces.size()
	for i: int in count:
		var piece: Node3D = _pieces[count - 1 - i]
		var delay: float = REMOVE_STAGGER * i
		tween.tween_property(piece, "position:y", piece.position.y + REMOVE_LIFT, REMOVE_PIECE_SECONDS) \
				.set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(piece, "scale", Vector3.ONE * 0.05, REMOVE_PIECE_SECONDS) \
				.set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	# Rank flourishes stand on the base: they go with the crown.
	for r: int in [1, 2, 3]:
		var flourish: Node3D = get_node_or_null("Rank%d" % r) as Node3D
		if flourish != null and flourish.visible:
			tween.tween_property(flourish, "scale", Vector3.ONE * 0.05, REMOVE_PIECE_SECONDS)
	tween.chain().tween_callback(on_done)


## Total seconds play_remove() takes before it calls on_done.
static func remove_seconds() -> float:
	return REMOVE_STAGGER * 2.0 + REMOVE_PIECE_SECONDS


## Build animation (2026-12-10): hides the pieces, then drops base, shaft and
## crown in one by one from BUILD_DROP_HEIGHT. Each lands with a squash of the
## whole tower and emits piece_landed(index) for the owner's dust and thud.
## still (Reduce Motion): everything shows at once and only the last landing
## (index 2) is announced.
## Example: model.piece_landed.connect(_on_piece_landed); model.play_build()
func play_build(still: bool = false) -> void:
	_finish_build()
	if _pieces.is_empty():
		return
	if still:
		piece_landed.emit(_pieces.size() - 1)
		return
	for i: int in _pieces.size():
		_pieces[i].visible = false
		_pieces[i].position = _piece_rest[i] + Vector3.UP * BUILD_DROP_HEIGHT
	_build_tween = create_tween()
	for i: int in _pieces.size():
		var piece: Node3D = _pieces[i]
		_build_tween.tween_callback(piece.show)
		_build_tween.tween_property(piece, "position", _piece_rest[i], BUILD_DROP_SECONDS) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_build_tween.tween_callback(_land_piece.bind(i))
		if i < _pieces.size() - 1:
			_build_tween.tween_interval(BUILD_GAP_SECONDS)


## True while play_build() is still dropping pieces.
func is_building() -> bool:
	return _build_tween != null and _build_tween.is_valid() and _build_tween.is_running()


## Total seconds play_build() takes until the crown lands.
static func build_seconds() -> float:
	return BUILD_DROP_SECONDS * 3.0 + BUILD_GAP_SECONDS * 2.0


func _land_piece(index: int) -> void:
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	var rest: Vector3 = Vector3.ONE * PX_PER_UNIT
	# Lighter squash for the higher pieces: the base thumps hardest.
	var weight: float = 1.0 - 0.3 * index
	scale = rest * Vector3.ONE.lerp(BUILD_SQUASH, weight)
	_squash_tween = create_tween()
	_squash_tween.tween_property(self, "scale", rest, BUILD_SQUASH_SECONDS) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	piece_landed.emit(index)


## Stops a running build and seats every piece where it belongs.
func _finish_build() -> void:
	if _build_tween != null and _build_tween.is_valid():
		_build_tween.kill()
	_build_tween = null
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_tween = null
	if not _pieces.is_empty():
		scale = Vector3.ONE * PX_PER_UNIT
	for i: int in _pieces.size():
		if is_instance_valid(_pieces[i]):
			_pieces[i].visible = true
			_pieces[i].position = _piece_rest[i]


## Veterancy flourishes (spec §5.8): Rank1 pennant, Rank2 crest, Rank3
## laurel, shown for every N <= rank. animate pops the newly shown ones.
func set_rank(rank: int, animate: bool) -> void:
	for r: int in [1, 2, 3]:
		var node: Node3D = get_node_or_null("Rank%d" % r) as Node3D
		if r > rank:
			if node != null:
				node.visible = false
			continue
		var newly_shown: bool = node == null or not node.visible
		if node == null:
			node = _add_flourish(r)
		node.visible = true
		if animate and newly_shown:
			node.scale = Vector3.ONE * 0.01
			var tween: Tween = node.create_tween()
			tween.tween_property(node, "scale", Vector3.ONE * 1.15, RANK_POP_DURATION * 0.6) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(node, "scale", Vector3.ONE, RANK_POP_DURATION * 0.4)
	if _painted_style:
		repaint(self)  # what is new here: flourishes keep their gold in every look


## Re-shades the model for the painted-vector scenery (ADR-0045); flourishes
## added later (rank-ups) are repainted as they appear.
## Example: model.set_painted_style(scenery.profile.art_style == "painted")
func set_painted_style(enabled: bool) -> void:
	_painted_style = enabled
	if enabled:
		for piece: Node3D in _pieces:
			repaint(piece, skin)
		repaint(self)
		_merge_pieces()


## Re-shades every textured mesh under `root` with the painted tower shader, in
## the colours of `look` if there is one.
## Example: TowerModel3D.repaint(chest_model)
static func repaint(root: Node, look: TowerSkinResource = null) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.name == TowerMeshMerger.NODE_NAME:
			continue
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.get_active_material(i)
			if src is BaseMaterial3D:
				mi.set_surface_override_material(i, _painted_for(src as BaseMaterial3D, look, flutters(mi.mesh, i),
						is_turning_crystal(mi)))


## True for a surface with cloth in it: only those carry a second UV map.
static func flutters(mesh: Mesh, surface: int) -> bool:
	return mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_format(surface) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0


## True for the stones that turn on a crown: the hovering gems, and the family
## tops' ice star and amber cluster.
static func is_turning_crystal(mesh: MeshInstance3D) -> bool:
	var pivot: String = String(mesh.get_parent().name)
	return pivot.begins_with("Gem") or pivot == "Star" or pivot == "Crystal"


## True for the kit's flames, which flicker (painted_tower_body.gdshaderinc).
static func is_fire(src: BaseMaterial3D) -> bool:
	return src.emission_enabled and src.resource_name.contains("flame")


## The PBR surface (Hd2dScenery.surface_texture) a kit material gets, "" for none:
## glowing and soft parts stay smooth.
static func surface_for(src: BaseMaterial3D) -> String:
	if src.emission_enabled:
		return ""
	if src.metallic >= 0.5:
		return "metal"
	if src.resource_name.contains("stone") or src.resource_name.contains("clay"):
		return "rock"
	return "wood" if src.resource_name.contains("wood") else ""


static func _painted_for(src: BaseMaterial3D, look: TowerSkinResource = null, flutters: bool = false,
		crystal: bool = false) -> ShaderMaterial:
	var still: bool = ReduceMotion.enabled()
	var key: Array = [src.get_instance_id(), look.skin_id if look != null else &"", still, flutters, crystal]
	if _painted_cache.has(key):
		return _painted_cache[key]
	var m := ShaderMaterial.new()
	m.shader = PAINTED_CLOTH_SHADER if flutters and not still else PAINTED_TOWER_SHADER
	m.set_shader_parameter(&"albedo_tex", src.albedo_texture)
	m.set_shader_parameter(&"albedo_color", src.albedo_color)
	m.set_shader_parameter(&"metal", src.metallic)
	m.set_shader_parameter(&"roughness", src.roughness)
	var surface: String = surface_for(src)
	if surface != "":
		m.set_shader_parameter(&"surface", Hd2dScenery.surface_texture(surface))
		m.set_shader_parameter(&"relief", 1.0)
	if src.emission_enabled:
		m.set_shader_parameter(&"emission_color", src.emission)
		m.set_shader_parameter(&"emission_energy", src.emission_energy_multiplier)
		m.set_shader_parameter(&"emission_tex", src.emission_texture)
		m.set_shader_parameter(&"facets", crystal)
		m.set_shader_parameter(&"fire", is_fire(src) and not crystal and not still)
	elif look != null:
		m.set_shader_parameter(&"skin_tint", look.tint_for("cloth" if src.resource_name.contains("pennant") else surface))
		m.set_shader_parameter(&"skin_cover", look.cover)
		m.set_shader_parameter(&"skin_glint", look.glint if surface == "metal" and not still else 0.0)
	_painted_cache[key] = m
	return m


func _add_flourish(rank: int) -> Node3D:
	var node: Node3D = _add_piece(PIECE_DIR + "rank_%d" % rank + PIECE_EXT, Vector3.ZERO)
	node.name = "Rank%d" % rank
	match rank:
		1:
			node.position = _base_seat + Vector3(RANK_1_SIDE_OFFSET, 0.0, 0.0)
			node.rotation.y = PI  # flag flies outward (authored pointing +X)
		2:
			node.position = _shaft_front
		3:
			node.position = _crown_foot
	_apply_layers(node)
	if _painted_style:
		TowerMeshMerger.merge(node, PIECE_DIR + "rank_%d" % rank + PIECE_EXT, 1, null)
	return node


## AABB of every visual under `node`, in this node's local space.
func _local_aabb(node: Node) -> AABB:
	var box := AABB()
	var first: bool = true
	var inv: Transform3D = global_transform.affine_inverse()
	for child: Node in node.find_children("*", "VisualInstance3D", true, false):
		var vis := child as VisualInstance3D
		var local: AABB = (inv * vis.global_transform) * vis.get_aabb()
		box = local if first else box.merge(local)
		first = false
	return box


## The tower's bounds in its parent's units (pixels), base at y = 0.
## Example: var box := model.bounds_px()  # box.end.y == model.world_height()
func bounds_px() -> AABB:
	var box: AABB = _local_aabb(self)
	return AABB(box.position * PX_PER_UNIT, box.size * PX_PER_UNIT)


## Top of the tower above its base, in this node's parent units (pixels).
func world_height() -> float:
	return _local_aabb(self).end.y * PX_PER_UNIT


## On-screen height in 2D pixels under an orthographic camera at pitch_deg.
func screen_height_px(pitch_deg: float) -> float:
	var box: AABB = _local_aabb(self)
	var pitch: float = deg_to_rad(pitch_deg)
	return (box.size.y * cos(pitch) + box.size.z * sin(pitch)) * PX_PER_UNIT

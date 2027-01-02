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
const EDGE_GLOW_SHADER: Shader = preload("res://src/shaders/dared_body.gdshader")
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
	# Cragcurl (The Narrows, 2026-12-20): a chunky plated crawler.
	&"cragcurl": 1.3,
	# Shardback (The Shardplain, 2026-12-20): a broad crystal-backed beetle.
	&"shardback": 1.3,
	# Rift Warper (The Riftgate, 2026-12-21): a tall stilt-legged rift strider.
	&"rift_warper": 1.2,
	# Runeling (The Gap, 2026-12-21): a small round stone critter.
	&"runeling": 1.15,
	# Mire Matriarch (The Mirefen boss, 2026-12-21): the mother of the bog slimes.
	&"mire_matriarch_boss": 1.3,
	# Gloamhart (The Duskwood boss, 2026-12-22): a tall shadow stag.
	&"gloamhart_boss": 1.1,
	# Sporemaw (The Coilmarsh boss, 2026-12-22): a huge fungus-backed bog toad.
	&"sporemaw_boss": 1.15,
	# Hollowbark Elder (The Hollow boss, 2026-12-22): the troll build grown old and tree-like.
	&"hollowbark_elder_boss": 1.3,
	# Pyrewing (The Ashfields boss, 2026-12-22): a great ember moth, wider than the Broodmother.
	&"pyrewing_boss": 2.2,
	# Warren Queen (The Broodwarrens boss, 2026-12-22): the egg-laden bug queen, about two brood sacs long.
	&"warren_queen_boss": 1.6,
	# Prismhorn (The Shardplain boss, 2026-12-22): the shardback build grown into a great geode beetle.
	&"prismhorn_boss": 2.3,
}
## Monsters drawn with another id's model file (a family that shares one
## mesh at different MODEL_SCALE sizes).
const MODEL_ALIAS: Dictionary[StringName, StringName] = {
	&"bog_slime_great": &"bog_slime",
	&"bog_slimelet": &"bog_slime",
}
## Ground travel (px) per walk loop of a body without feet; the others get theirs from
## WalkCycle. The cycle is driven by distance moved, so it keeps pace with any speed
## (slows, hastes, water).
const STRIDE_PX: float = 34.0
## Below this many px of travel per frame the creature stands still.
const MOVE_EPSILON: float = 0.05
## Turn rate toward the travel direction (radians per second).
const TURN_SPEED: float = 12.0
const HIT_FLASH_DURATION: float = 0.18

## How a monster's body goes down when it dies (play_death).
enum DeathStyle {
	TOPPLE,  ## two-legged: tips onto its side and sinks into the ground
	SPLAT,   ## jelly and sacs: squashes flat and spreads out
	FLIP,    ## small critters: hops up, flips belly-up and lands
	FALL,    ## flyers: spirals down to the ground
}
## Model ids that don't topple (flyers fall whatever their id says).
const DEATH_STYLE_BY_MODEL: Dictionary[StringName, DeathStyle] = {
	&"bog_slime": DeathStyle.SPLAT,
	&"brood_sac": DeathStyle.SPLAT,
	&"mire_matriarch_boss": DeathStyle.SPLAT,
	&"warren_queen_boss": DeathStyle.SPLAT,
	&"spore_skitterling": DeathStyle.FLIP,
	&"rift_hound": DeathStyle.FLIP,
	&"shardback": DeathStyle.FLIP,
	&"prismhorn_boss": DeathStyle.FLIP,
	&"rift_warper": DeathStyle.FLIP,
	&"runeling": DeathStyle.FLIP,
	&"mossback_toad": DeathStyle.FLIP,
	&"duskfang_fox": DeathStyle.FLIP,
	&"glimmer_hare": DeathStyle.FLIP,
}
## Death length in seconds (motion, then the last DEATH_FADE_SHARE fades out).
const DEATH_SECONDS: float = 0.75
const DEATH_SECONDS_BOSS: float = 1.4
const DEATH_FADE_SHARE: float = 0.4
## Reduce Motion: no movement, a short fade only.
const DEATH_SECONDS_REDUCED: float = 0.25
## Topple: sideways tilt (degrees) and how far the body sinks (metres).
const TOPPLE_DEGREES: float = 88.0
## Fall of a body that stays (set_downed).
const DOWNED_SECONDS: float = 0.8
const TOPPLE_SINK_M: float = 0.35
## Flip: hop height (metres) and roll (degrees, belly-up).
const FLIP_HOP_M: float = 0.45
const FLIP_DEGREES: float = 180.0
## Fall: spin (degrees) and tilt on the way down to the ground.
const FALL_SPIN_DEGREES: float = 360.0
const FALL_TILT_DEGREES: float = 70.0
## Hurt flinch: body squashes and leans back for FLINCH_SECONDS.
const FLINCH_SECONDS: float = 0.14
const FLINCH_SQUASH: float = 0.86
const FLINCH_LEAN_DEGREES: float = 12.0

## How a monster's body strikes (play_attack): at the hero, a tower or the gate.
enum StrikeStyle {
	SWING,   ## two-legged: rears back, then lunges and leans into the blow
	POUNCE,  ## small critters: crouch, then a forward leap
	SLAM,    ## jelly and sacs: stretch tall, then flatten onto the target
	DIVE,    ## flyers: rise, then swoop down and forward
}
## Model ids that don't swing (flyers dive whatever their id says).
const STRIKE_STYLE_BY_MODEL: Dictionary[StringName, StrikeStyle] = {
	&"bog_slime": StrikeStyle.SLAM,
	&"brood_sac": StrikeStyle.SLAM,
	&"mire_matriarch_boss": StrikeStyle.SLAM,
	&"spore_skitterling": StrikeStyle.POUNCE,
	&"rift_hound": StrikeStyle.POUNCE,
	&"cragcurl": StrikeStyle.POUNCE,
	&"boulderback_boss": StrikeStyle.POUNCE,
	&"gloamhart_boss": StrikeStyle.POUNCE,
	&"sporemaw_boss": StrikeStyle.POUNCE,
	&"warren_queen_boss": StrikeStyle.POUNCE,
	&"prismhorn_boss": StrikeStyle.POUNCE,
	&"shardback": StrikeStyle.POUNCE,
	&"rift_warper": StrikeStyle.POUNCE,
	&"runeling": StrikeStyle.POUNCE,
	&"mossback_toad": StrikeStyle.POUNCE,
	&"duskfang_fox": StrikeStyle.POUNCE,
	&"glimmer_hare": StrikeStyle.POUNCE,
}
## Attack beats in seconds: wind back, strike, hold the impact pose, settle.
const ATTACK_WINDUP_SECONDS: float = 0.12
const ATTACK_STRIKE_SECONDS: float = 0.07
const ATTACK_HOLD_SECONDS: float = 0.06
const ATTACK_SETTLE_SECONDS: float = 0.22
## Swing: lean back, then lean into the blow (degrees) and step in (metres).
const SWING_BACK_DEGREES: float = 16.0
const SWING_FORWARD_DEGREES: float = -26.0
const SWING_STEP_M: float = 0.18
## Pounce: crouch squash, leap length and height (metres).
const POUNCE_CROUCH: float = 0.78
const POUNCE_LEAP_M: float = 0.38
const POUNCE_HOP_M: float = 0.22
## Slam: stretch (y) before, then the flatten (y) and spread (x/z) on impact.
const SLAM_STRETCH: float = 1.3
const SLAM_SQUASH: float = 0.6
const SLAM_SPREAD: float = 1.35
## Dive: rise, then swoop down and forward (metres), nose down (degrees).
const DIVE_RISE_M: float = 0.15
const DIVE_DROP_M: float = 0.3
const DIVE_FORWARD_M: float = 0.25
const DIVE_PITCH_DEGREES: float = -20.0
## A hop for joy: height (metres) and seconds up (and down).
const HOP_JOY_M: float = 0.3
const HOP_JOY_SECONDS: float = 0.16
## A breaching body fades over this long once its gate strike lands.
const GATE_FADE_SECONDS: float = 0.25

## How a body moves on top of its walk cycle (advance): a per-family gait on
## the "Gait" pivot, so the same rigged walk reads as a goblin's bob, a brute's
## stomp, a slime's hop, a critter's scurry or a flyer's flutter.
enum GaitStyle {
	NONE,     ## walk cycle only
	STRIDE,   ## the hero and the stag: a light rise on every step, no idle shuffle
	MARCH,    ## two-legged: a bob on every footfall and a light side roll
	STOMP,    ## heavy brutes and bosses: a wide sway and a dip on each footfall
	HOP,      ## jelly and sacs: one squash-and-stretch hop per stride
	SCURRY,   ## small critters: quick low bounds, nose rocking up and down
	FLUTTER,  ## flyers: bob and pitch in the air, moving or not
}
## Model ids that don't march (flyers flutter whatever their id says).
const GAIT_STYLE_BY_MODEL: Dictionary[StringName, GaitStyle] = {
	&"hero_warden": GaitStyle.STRIDE,
	&"aurora_stag": GaitStyle.STRIDE,
	&"armored_brute": GaitStyle.STOMP,
	&"forest_troll_elite": GaitStyle.STOMP,
	&"iron_colossus_elite": GaitStyle.STOMP,
	&"bog_lurker_elite": GaitStyle.STOMP,
	&"goblin_wallbreaker": GaitStyle.STOMP,
	&"goblin_warlord_boss": GaitStyle.STOMP,
	&"rift_sentinel_boss": GaitStyle.STOMP,
	&"cairn_ogre_boss": GaitStyle.STOMP,
	&"boulderback_boss": GaitStyle.STOMP,
	&"gloamhart_boss": GaitStyle.STOMP,
	&"sporemaw_boss": GaitStyle.STOMP,
	&"hollowbark_elder_boss": GaitStyle.STOMP,
	&"warren_queen_boss": GaitStyle.STOMP,
	&"prismhorn_boss": GaitStyle.STOMP,
	&"twinhead_warden_boss": GaitStyle.STOMP,
	&"bog_slime": GaitStyle.HOP,
	&"brood_sac": GaitStyle.HOP,
	&"mire_matriarch_boss": GaitStyle.HOP,
	&"spore_skitterling": GaitStyle.SCURRY,
	&"rift_hound": GaitStyle.SCURRY,
	&"cragcurl": GaitStyle.SCURRY,
	&"shardback": GaitStyle.SCURRY,
	&"rift_warper": GaitStyle.SCURRY,
	&"runeling": GaitStyle.SCURRY,
	&"mossback_toad": GaitStyle.SCURRY,
	&"duskfang_fox": GaitStyle.SCURRY,
	&"glimmer_hare": GaitStyle.SCURRY,
}
## How fast the gait fades in when walking and out when standing (per second).
const GAIT_BLEND_SPEED: float = 8.0
## March: bob height (metres, twice per walk loop) and side roll (degrees).
const MARCH_BOB_M: float = 0.05
const MARCH_ROLL_DEGREES: float = 3.0
## Stomp: side sway (degrees), footfall dip (metres) and a slight yaw twist.
const STOMP_ROLL_DEGREES: float = 7.0
const STOMP_DIP_M: float = 0.06
const STOMP_YAW_DEGREES: float = 4.0
## Hop: hop height (metres) and squash/stretch (share of height) per stride.
const HOP_HEIGHT_M: float = 0.14
const HOP_STRETCH: float = 0.18
## Scurry: bound height (metres) and nose rock (degrees), two bounds per loop.
const SCURRY_BOUND_M: float = 0.06
const SCURRY_PITCH_DEGREES: float = 6.0
## Flutter: bob height (metres), pitch (degrees) and beats per second.
const FLUTTER_BOB_M: float = 0.08
const FLUTTER_PITCH_DEGREES: float = 5.0
## Wing beats per second of a flyer of normal size; bigger ones beat slower.
const FLAP_HZ: float = 3.2
## The body rises this long (radians of the beat) after the wings press down.
const FLAP_LAG: float = 0.6
## Stride: rise (metres) and hip roll (degrees).
const STRIDE_BOB_M: float = 0.022
const STRIDE_ROLL_DEGREES: float = 1.6
## Weight (2026-12-31), on the "Sway" pivot: roll into a turn and rock when starting or
## stopping (degrees). The body is a spring: it lags, passes the mark a little, settles.
const BANK_DEGREES: float = 11.0
const BANK_FLYER_DEGREES: float = 26.0
const ROCK_DEGREES: float = 9.0
const SWAY_SPEED: float = 13.0
const SWAY_DAMPING: float = 0.5
## Turning speed (radians per second) that counts as a full turn.
const FULL_TURN_SPEED: float = 7.0
## A stride measured from the model's own feet stays within these (px).
const STRIDE_MIN_PX: float = 24.0
const STRIDE_MAX_PX: float = 120.0

## Idle shuffle while a body stands held or blocked (on the same Gait pivot):
## it starts after IDLE_DELAY_SECONDS of standing, so a brief stop stays still,
## and fades in at IDLE_BLEND_SPEED. Each body gets its own phase so a held
## crowd doesn't shuffle in step. Flyers keep fluttering instead; NONE stays.
const IDLE_DELAY_SECONDS: float = 0.5
const IDLE_BLEND_SPEED: float = 3.0
## MARCH: shifts its weight from foot to foot, breathes, glances around.
const IDLE_MARCH_ROLL_DEGREES: float = 4.0
const IDLE_MARCH_HZ: float = 0.7
const IDLE_LOOK_DEGREES: float = 12.0
const IDLE_LOOK_HZ: float = 0.23
const IDLE_BREATH: float = 0.025
const IDLE_BREATH_HZ: float = 0.9
## STOMP: heavy, slow breaths that heave the shoulders, a slow head turn.
const IDLE_STOMP_BREATH: float = 0.045
const IDLE_STOMP_HZ: float = 0.45
const IDLE_STOMP_ROLL_DEGREES: float = 3.0
const IDLE_STOMP_LOOK_DEGREES: float = 8.0
## HOP: a restless jelly wobble.
const IDLE_WOBBLE: float = 0.07
const IDLE_WOBBLE_HZ: float = 1.8
## SCURRY: twitchy nose bobs and quick glances.
const IDLE_TWITCH_DEGREES: float = 5.0
const IDLE_TWITCH_HZ: float = 3.0
const IDLE_GLANCE_DEGREES: float = 18.0
const IDLE_GLANCE_HZ: float = 0.4

var _player: AnimationPlayer = null
## Pivot between this node and the glb: flinches and deaths move it, so they
## never fight advance()'s placement and facing or set_body_scale().
var _rig: Node3D = null
## Curl pivot between the Rig and the Gait: a Curler rolls up into a ball on
## it (set_curled), so flinches on the Rig play over the curled pose.
var _curl: Node3D = null
var _curl_tween: Tween = null
var _curled: bool = false
## Gait pivot between the Curl pivot and the glb (see GaitStyle).
var _gait: Node3D = null
## Under Gait: banking and rocking.
var _sway: Node3D = null
var _turn: float = 0.0
var _turn_speed: float = 0.0
var _rock: float = 0.0
var _rock_speed: float = 0.0
var _cycle: WalkCycle = null
var _stride_px: float = STRIDE_PX
## 0 standing, 1 walking.
var _walk_amount: float = 0.0
var _gait_style: GaitStyle = GaitStyle.MARCH
var _gait_amount: float = 0.0
var _gait_time: float = 0.0
var _idle_amount: float = 0.0
var _still_seconds: float = 0.0
## Per-body idle phase (0..1) from the instance id, so held crowds desync.
var _idle_offset: float = 0.0
var _flying: bool = false
var _model_id: StringName = &""
var _flinch_tween: Tween = null
var _death_tween: Tween = null
var _attack_tween: Tween = null
var _attacks: int = 0
var _dying: bool = false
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
## The hero's basic attack swings; null until the first play_swing.
var _swing: HeroSwing = null
var _swing_yaw: float = 0.0
var _alpha: float = 1.0
## Scale set by build(); set_body_scale() multiplies it.
var _base_scale: Vector3 = Vector3.ONE
## Attachment id -> the meshes it added under _skeleton.
var _attachments: Dictionary[StringName, Array] = {}
## Attachment id -> the glowing rune marks on it (RuneEngraving) and their count.
var _rune_shells: Dictionary[StringName, MeshInstance3D] = {}
var _rune_marks: Dictionary[StringName, int] = {}
## Painted material -> its glowing twin (set_edge_glow).
static var _edge_glow_materials: Dictionary[BaseMaterial3D, ShaderMaterial] = {}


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
	_model_id = MODEL_ALIAS.get(monster_id, monster_id)
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)
	_curl = Node3D.new()
	_curl.name = "Curl"
	_rig.add_child(_curl)
	_gait = Node3D.new()
	_gait.name = "Gait"
	_curl.add_child(_gait)
	_sway = Node3D.new()
	_sway.name = "Sway"
	_gait.add_child(_sway)
	_sway.add_child(root)
	_gait_style = gait_style_for(_model_id, _flying)
	_idle_offset = fposmod(float(get_instance_id()) * 0.618034, 1.0)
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
		_walk = _own_walk()
		_cycle = WalkCycle.make(_player, _skeleton, _walk)
		if _cycle != null and _cycle.stride_m() > 0.0:
			_stride_px = clampf(_cycle.stride_m() * _base_scale.x, STRIDE_MIN_PX, STRIDE_MAX_PX)
	visible = false  # until the first advance() places it


## This model's walk action. Many exports also carry the walks of the models built
## before them in the same Blender session, so its own name comes first; any other
## walk is only for a file without one.
func _own_walk() -> StringName:
	var own := StringName("%s_walk" % _model_id)
	if _player.has_animation(own):
		return own
	for anim_name: StringName in _player.get_animation_list():
		if String(anim_name).ends_with("walk"):
			return anim_name
	return &""


## Ground covered by one walk loop, in flat-map px.
func get_stride_px() -> float:
	return _stride_px


## The walk action in use, empty for a model without one.
func get_walk_name() -> StringName:
	return _walk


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
			_drop_rune_marks(attachment_id)
	if _skeleton == null:
		return
	for attachment_id: StringName in ids:
		if not _attachments.has(attachment_id) and has_attachment(attachment_id):
			_attachments[attachment_id] = _attach(attachment_id)


## Tells the swings which worn attachment is the weapon in the right hand, so
## the wrist suits how it is held: `held` below the fist or standing up from it.
## Call it after set_attachments.
## Example: hero_model.set_held_weapon(&"iron_sword")
func set_held_weapon(held: StringName) -> void:
	_wrist_offset = 0.0
	var hand: int = _skeleton.find_bone("hand.R") if _skeleton != null else -1
	if hand >= 0 and _attachments.has(held):
		var weapon: MeshInstance3D = _attachments[held][0]
		var centre: Vector3 = (weapon.transform * weapon.get_aabb()).get_center()
		if centre.y < _skeleton.get_bone_global_rest(hand).origin.y - LOW_WEAPON_MARGIN_M:
			_wrist_offset = HeroSwing.LOW_WEAPON_DEGREES
	if _swing != null:
		_swing.wrist_offset = _wrist_offset


## Attachment ids currently worn.
func get_attachments() -> Array[StringName]:
	return _attachments.keys()


## Marks worn attachments with one glowing line per imbued rune: `marks` is
## attachment id -> rune count, everything else loses its marks. `held` is the
## weapon, marked along its length. Call it after set_attachments.
## Example: hero_model.set_rune_marks({&"iron_sword": 2}, &"iron_sword")
func set_rune_marks(marks: Dictionary[StringName, int], held: StringName = &"") -> void:
	for attachment_id: StringName in _rune_marks.keys():
		if marks.get(attachment_id, 0) != _rune_marks[attachment_id]:
			_drop_rune_marks(attachment_id)
	for attachment_id: StringName in marks:
		if marks[attachment_id] <= 0 or _rune_marks.has(attachment_id) or not _attachments.has(attachment_id):
			continue
		var worn: MeshInstance3D = _attachments[attachment_id][0]
		var shell: MeshInstance3D = RuneEngraving.build(worn, attachment_id, marks[attachment_id], attachment_id == held)
		if shell == null:
			continue
		_skeleton.add_child(shell)
		shell.skeleton = NodePath("..")
		shell.transparency = 1.0 - _alpha
		_rune_shells[attachment_id] = shell
		_rune_marks[attachment_id] = marks[attachment_id]


## Attachment id -> glowing rune marks shown on it.
func get_rune_marks() -> Dictionary[StringName, int]:
	return _rune_marks.duplicate()


func _drop_rune_marks(attachment_id: StringName) -> void:
	if _rune_shells.has(attachment_id):
		_skeleton.remove_child(_rune_shells[attachment_id])
		_rune_shells[attachment_id].queue_free()
		_rune_shells.erase(attachment_id)
		_rune_marks.erase(attachment_id)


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


## bounds() with the headroom a hopping body needs while it walks (the same
## box for every other gait).
func walking_bounds() -> AABB:
	var box: AABB = bounds()
	if _gait_style == GaitStyle.HOP:
		box.size.y = box.size.y * (1.0 + HOP_STRETCH) + HOP_HEIGHT_M * _base_scale.y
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
	if _dying:
		return
	position = world
	visible = true
	var dist: float = moved.length()
	var moving: bool = dist > MOVE_EPSILON
	var yaw_before: float = _yaw
	var had_yaw: bool = _has_yaw
	var swinging: bool = _swing != null and _swing.is_active()
	if swinging:
		_yaw = lerp_angle(_yaw, _swing_yaw, minf(1.0, SWING_TURN_SPEED * delta))
		rotation.y = _yaw
	if moving:
		# Models face +X; a 2D step (dx, dy) is (dx, 0, dy * z_stretch) in 3D.
		var target: float = atan2(-moved.y * z_stretch, moved.x)
		if not _has_yaw:
			_yaw = target
			_has_yaw = true
		elif not swinging:
			_yaw = lerp_angle(_yaw, target, minf(1.0, TURN_SPEED * delta))
		rotation.y = _yaw
		var stride: float = _stride_px * lerpf(1.0, SPRINT_STRIDE, _sprint_amount)
		if not _beats_wings():
			_phase = fposmod(_phase + Vector2(moved.x, moved.y * z_stretch).length() / stride, 1.0)
	if _beats_wings():
		_phase = fposmod(_phase + FLAP_HZ / sqrt(maxf(_base_scale.y / PX_PER_METRE, 0.25)) * delta, 1.0)
	_walk_amount = move_toward(_walk_amount, 1.0 if moving or _beats_wings() else 0.0, GAIT_BLEND_SPEED * delta)
	if _cycle != null:
		_cycle.pose(_phase, smoothstep(0.0, 1.0, _walk_amount) * (1.0 + SPRINT_REACH * _sprint_amount))
	_apply_gait(moving, delta)
	_apply_sway(moving, angle_difference(yaw_before, _yaw) if had_yaw else 0.0, delta)
	if _lively:
		_advance_idle(moving, delta)
	if _swing != null and _swing.is_active():
		var hop: float = _swing.apply(delta)
		if _gait != null:
			_gait.position.y += hop


## Turns a standing body toward the 2D `direction` at walking turn speed.
## Example: `model.turn_toward(hero - monster, delta, scenery.get_z_stretch())`
func turn_toward(direction: Vector2, delta: float, z_stretch: float) -> void:
	if _dying or direction == Vector2.ZERO:
		return
	_yaw = lerp_angle(_yaw, atan2(-direction.y * z_stretch, direction.x), minf(1.0, TURN_SPEED * delta))
	_has_yaw = true
	rotation.y = _yaw


## Idle life (2026-12-24, GDD hero.md Rule 26f): seconds of quiet standing
## before the first small move and between two of them.
const FIDGET_FIRST_SECONDS: float = 4.0
const FIDGET_GAP_SECONDS: float = 6.0
var _lively: bool = false
var _relaxed: bool = false
var _breath_amount: float = 0.0
var _fidget_wait: float = FIDGET_FIRST_SECONDS
var _next_fidget: int = 0


## Turns on the hero's idle life: breathing while standing and, while relaxed,
## a small move now and then. Only for models on the hero's rig.
## Example: `hero_model.enable_idle_life()`
func enable_idle_life() -> void:
	if _skeleton == null:
		return
	_lively = true
	if _swing == null:
		_swing = HeroSwing.new(_skeleton)


## Whether the hero has nothing to do, so small idle moves may start. Going
## tense cuts a running one short.
func set_relaxed(relaxed: bool) -> void:
	_relaxed = relaxed


func _advance_idle(moving: bool, delta: float) -> void:
	var reduced: bool = ReduceMotion.enabled()
	_breath_amount = move_toward(_breath_amount, 0.0 if moving or reduced else 1.0, IDLE_BLEND_SPEED * delta)
	if _breath_amount > 0.0:
		_swing.breathe(_gait_time, _breath_amount)
	if moving and _swing.is_pastime():
		_swing.release()
	if moving or not _relaxed or reduced:
		_fidget_wait = FIDGET_FIRST_SECONDS
		if _swing.get_step() in HeroSwing.FIDGETS:
			_swing.release()
		return
	if _swing.is_active():
		return
	_fidget_wait -= delta
	if _fidget_wait > 0.0:
		return
	_fidget_wait = FIDGET_GAP_SECONDS
	_swing_yaw = _yaw
	var step: int = HeroSwing.FIDGETS[_next_fidget]
	_next_fidget = (_next_fidget + 1) % HeroSwing.FIDGETS.size()
	_swing.start(step, HeroSwing.windup_seconds(step))


## Sprint (2026-12-24), on top of whatever gait the model has (the hero has
## none): strides this much longer, a bound on every footfall this high and a
## forward lean of this many degrees.
const SPRINT_STRIDE: float = 1.5
## How much wider the limbs swing (share of the walk).
const SPRINT_REACH: float = 0.3
const SPRINT_BOUND_M: float = 0.12
const SPRINT_LEAN_DEGREES: float = -20.0
var _sprinting: bool = false
var _sprint_amount: float = 0.0


## Leans the body into a run, or back upright. Reduce Motion: longer strides only.
## Example: `hero_model.set_sprinting(true)`
func set_sprinting(active: bool) -> void:
	_sprinting = active


## The model's gait (GaitStyle). Flyers always flutter.
## Example: `UnitModel3D.gait_style_for(&"bog_slime", false)` -> HOP
static func gait_style_for(model_id: StringName, flying: bool) -> GaitStyle:
	if flying:
		return GaitStyle.FLUTTER
	return GAIT_STYLE_BY_MODEL.get(model_id, GaitStyle.MARCH) as GaitStyle


## Tells the body it flies (MonsterInstance.set_flying): it flutters in place.
func set_flying(flying: bool) -> void:
	_flying = flying
	_gait_style = gait_style_for(_model_id, flying)


## Current gait (after set_flying).
func get_gait_style() -> GaitStyle:
	return _gait_style


## True for a flyer whose wings beat by the clock, hovering or not.
func _beats_wings() -> bool:
	return _gait_style == GaitStyle.FLUTTER and not ReduceMotion.enabled()


## Weight: rolls the body into a turn of `turned` radians, rocks it as it starts and
## stops, and passes both on to head, ears and tail.
func _apply_sway(moving: bool, turned: float, delta: float) -> void:
	if ReduceMotion.enabled():
		_sway.rotation = Vector3.ZERO
		_turn = 0.0
		_rock = 1.0 if moving else 0.0
		return
	var turn_to: float = clampf(turned / delta / FULL_TURN_SPEED, -1.0, 1.0) if delta > 0.0 else 0.0
	var rock_to: float = 1.0 if moving else 0.0
	# Small steps keep the springs steady on a slow frame.
	var steps: int = clampi(ceili(delta * 60.0), 1, 12)
	var dt: float = minf(delta, 0.2) / steps
	for _i: int in steps:
		_turn_speed += ((turn_to - _turn) * SWAY_SPEED - 2.0 * SWAY_DAMPING * _turn_speed) * SWAY_SPEED * dt
		_turn += _turn_speed * dt
		_rock_speed += ((rock_to - _rock) * SWAY_SPEED - 2.0 * SWAY_DAMPING * _rock_speed) * SWAY_SPEED * dt
		_rock += _rock_speed * dt
	var bank: float = BANK_FLYER_DEGREES if _gait_style == GaitStyle.FLUTTER else BANK_DEGREES
	# Models face +X: rolling left is a negative turn about X, leaning forward one about Z.
	_sway.rotation = Vector3(-_turn * deg_to_rad(bank), 0.0, (_rock - rock_to) * deg_to_rad(ROCK_DEGREES))
	if _cycle != null:
		_cycle.follow(_turn, _phase, _walk_amount, _idle_amount, _gait_time + _idle_offset * 10.0)


## Poses the Gait pivot: fades the gait in while walking (flutter always), out
## while standing; Reduce Motion keeps the rest pose.
func _apply_gait(moving: bool, delta: float) -> void:
	if _gait == null:
		return
	var active: bool = _gait_style != GaitStyle.NONE and not ReduceMotion.enabled() \
			and (moving or _gait_style == GaitStyle.FLUTTER)
	_gait_amount = move_toward(_gait_amount, 1.0 if active else 0.0, GAIT_BLEND_SPEED * delta)
	_gait_time += delta
	_still_seconds = 0.0 if moving else _still_seconds + delta
	var idling: bool = not moving and _still_seconds >= IDLE_DELAY_SECONDS \
			and not ReduceMotion.enabled() and _gait_style != GaitStyle.NONE \
			and _gait_style != GaitStyle.FLUTTER and _gait_style != GaitStyle.STRIDE
	_idle_amount = move_toward(_idle_amount, 1.0 if idling else 0.0, IDLE_BLEND_SPEED * delta)
	var a: float = _gait_amount
	var step: float = sin(TAU * _phase)  # 0 at each footfall, two per loop
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO
	var stretch: float = 1.0
	match _gait_style:
		GaitStyle.STRIDE:
			pos.y = absf(step) * STRIDE_BOB_M
			rot.x = step * deg_to_rad(STRIDE_ROLL_DEGREES)
		GaitStyle.MARCH:
			pos.y = absf(step) * MARCH_BOB_M
			rot.x = step * deg_to_rad(MARCH_ROLL_DEGREES)
		GaitStyle.STOMP:
			pos.y = -pow(1.0 - absf(step), 4.0) * STOMP_DIP_M
			rot.x = step * deg_to_rad(STOMP_ROLL_DEGREES)
			rot.y = step * deg_to_rad(STOMP_YAW_DEGREES)
		GaitStyle.HOP:
			var air: float = sin(PI * _phase)  # one hop per stride
			pos.y = air * HOP_HEIGHT_M
			stretch = 1.0 + (air - 0.5) * 2.0 * HOP_STRETCH
		GaitStyle.SCURRY:
			pos.y = absf(sin(TAU * 2.0 * _phase)) * SCURRY_BOUND_M
			rot.z = sin(TAU * 2.0 * _phase) * deg_to_rad(SCURRY_PITCH_DEGREES)
		GaitStyle.FLUTTER:
			var beat: float = -sin(TAU * _phase - FLAP_LAG)
			pos.y = beat * FLUTTER_BOB_M
			rot.z = beat * deg_to_rad(FLUTTER_PITCH_DEGREES)
	var b: float = _idle_amount
	var idle_rot := Vector3.ZERO
	var idle_stretch: float = 1.0
	if b > 0.0:
		var t: float = _gait_time + _idle_offset * 10.0
		match _gait_style:
			GaitStyle.MARCH:
				idle_rot.x = sin(TAU * IDLE_MARCH_HZ * t) * deg_to_rad(IDLE_MARCH_ROLL_DEGREES)
				idle_rot.y = sin(TAU * IDLE_LOOK_HZ * t) * deg_to_rad(IDLE_LOOK_DEGREES)
				idle_stretch = 1.0 + sin(TAU * IDLE_BREATH_HZ * t) * IDLE_BREATH
			GaitStyle.STOMP:
				var heave: float = sin(TAU * IDLE_STOMP_HZ * t)
				idle_stretch = 1.0 + heave * IDLE_STOMP_BREATH
				idle_rot.x = heave * deg_to_rad(IDLE_STOMP_ROLL_DEGREES)
				idle_rot.y = sin(TAU * IDLE_LOOK_HZ * t) * deg_to_rad(IDLE_STOMP_LOOK_DEGREES)
			GaitStyle.HOP:
				idle_stretch = 1.0 + sin(TAU * IDLE_WOBBLE_HZ * t) * IDLE_WOBBLE
			GaitStyle.SCURRY:
				idle_rot.z = absf(sin(TAU * IDLE_TWITCH_HZ * t)) * deg_to_rad(IDLE_TWITCH_DEGREES)
				idle_rot.y = sin(TAU * IDLE_GLANCE_HZ * t) * deg_to_rad(IDLE_GLANCE_DEGREES)
	_gait.position = pos * a
	_gait.rotation = rot * a + idle_rot * b
	var sy: float = lerpf(1.0, stretch, a) * lerpf(1.0, idle_stretch, b)
	_gait.scale = Vector3(1.0 / sqrt(sy), sy, 1.0 / sqrt(sy))
	var running: bool = _sprinting and moving and not ReduceMotion.enabled()
	_sprint_amount = move_toward(_sprint_amount, 1.0 if running else 0.0, GAIT_BLEND_SPEED * delta)
	_gait.position.y += absf(step) * SPRINT_BOUND_M * _sprint_amount
	_gait.rotation.z += deg_to_rad(SPRINT_LEAN_DEGREES) * _sprint_amount


## How far the idle shuffle has faded in (0 walking, 1 fully idling).
func get_idle_amount() -> float:
	return _idle_amount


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
## Alpha 0 takes the wash, and its pass, away again.
## Example: `model.set_base_tint(Color(0.7, 1.0, 0.8, 0.35))`
func set_base_tint(color: Color) -> void:
	if color.a <= 0.0:
		_base_overlay = null
		if _overlay_tween == null or not _overlay_tween.is_valid():
			_set_overlay(null)
		return
	if _base_overlay == null:
		_base_overlay = StandardMaterial3D.new()
		_base_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_base_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_base_overlay.albedo_color = color
	if _overlay_tween == null or not _overlay_tween.is_valid():
		_set_overlay(_base_overlay)


## Swaps the painted body for one with a burning edge in `color`, for good: the
## look of a dared wave. No extra pass, and washes and fades still work on top.
## Example: `model.set_edge_glow(WaveDares.color_of(&"wildblood"))`
func set_edge_glow(color: Color) -> void:
	for mesh: GeometryInstance3D in _meshes:
		var body := mesh as MeshInstance3D
		if body == null or body.mesh == null:
			continue
		for surface: int in body.mesh.get_surface_count():
			var paint := body.mesh.surface_get_material(surface) as BaseMaterial3D
			if paint != null and paint.albedo_texture != null:
				body.set_surface_override_material(surface, _edge_glow_material(paint))
		body.set_instance_shader_parameter(&"edge_color", color)


## One glowing twin per painted material, shared by every monster that wears it.
static func _edge_glow_material(paint: BaseMaterial3D) -> ShaderMaterial:
	var glowing: ShaderMaterial = _edge_glow_materials.get(paint)
	if glowing == null:
		glowing = ShaderMaterial.new()
		glowing.shader = EDGE_GLOW_SHADER
		glowing.set_shader_parameter(&"paint", paint.albedo_texture)
		glowing.set_shader_parameter(&"paint_tint", paint.albedo_color)
		glowing.set_shader_parameter(&"vertex_paint", 1.0 if paint.vertex_color_use_as_albedo else 0.0)
		_edge_glow_materials[paint] = glowing
	glowing.set_shader_parameter(&"flicker", 0.0 if ReduceMotion.enabled() else 1.0)
	return glowing


func _set_overlay(overlay: Material) -> void:
	for mesh: GeometryInstance3D in _meshes:
		mesh.material_overlay = overlay


## Fades the whole model (stealth): 1.0 opaque, 0.0 invisible.
func set_alpha(alpha: float) -> void:
	_alpha = alpha
	for mesh: GeometryInstance3D in _meshes:
		mesh.transparency = 1.0 - alpha
	for shell: MeshInstance3D in _rune_shells.values():
		shell.transparency = 1.0 - alpha


## The death style for a model id; flyers always fall.
## Example: `UnitModel3D.death_style_for(&"bog_slime", false)` -> SPLAT
static func death_style_for(model_id: StringName, flying: bool) -> DeathStyle:
	if flying:
		return DeathStyle.FALL
	return DEATH_STYLE_BY_MODEL.get(model_id, DeathStyle.TOPPLE)


## Seconds play_death() takes before the model frees itself.
static func death_seconds(boss: bool) -> float:
	if ReduceMotion.enabled():
		return DEATH_SECONDS_REDUCED
	return DEATH_SECONDS_BOSS if boss else DEATH_SECONDS


## A quick squash-and-lean-back when the creature is hit (skipped under
## Reduce Motion and while dying). Rides on the rig, so the walk goes on.
## Example: `model.play_flinch()`
func play_flinch() -> void:
	if _rig == null or _dying or ReduceMotion.enabled() or is_attacking():
		return
	if _flinch_tween != null and _flinch_tween.is_valid():
		_flinch_tween.kill()
	_rig.scale = Vector3(1.0 / sqrt(FLINCH_SQUASH), FLINCH_SQUASH, 1.0 / sqrt(FLINCH_SQUASH))
	# Models face +X: leaning back is a turn about Z.
	_rig.rotation = Vector3(0.0, 0.0, deg_to_rad(FLINCH_LEAN_DEGREES))
	_flinch_tween = create_tween().set_parallel(true)
	_flinch_tween.tween_property(_rig, "scale", Vector3.ONE, FLINCH_SECONDS) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_flinch_tween.tween_property(_rig, "rotation", Vector3.ZERO, FLINCH_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Curled pose: short and round (models face +X, so X is the body length),
## head tucked down by a turn about Z.
const CURL_SCALE: Vector3 = Vector3(0.5, 1.15, 0.95)
const CURL_TUCK_DEGREES: float = -38.0
const CURL_SECONDS: float = 0.22
const UNCURL_SECONDS: float = 0.3


## Rolls the creature up into a ball (true) or back out (false) on the Curl
## pivot; a quick squash in, a springy unroll. Reduce Motion snaps.
## Example: `model.set_curled(true)`
func set_curled(curled: bool) -> void:
	if _curl == null or curled == _curled:
		return
	_curled = curled
	if _curl_tween != null and _curl_tween.is_valid():
		_curl_tween.kill()
	var to_scale: Vector3 = CURL_SCALE if curled else Vector3.ONE
	var to_rot := Vector3(0.0, 0.0, deg_to_rad(CURL_TUCK_DEGREES) if curled else 0.0)
	if ReduceMotion.enabled():
		_curl.scale = to_scale
		_curl.rotation = to_rot
		return
	var seconds: float = CURL_SECONDS if curled else UNCURL_SECONDS
	_curl_tween = create_tween().set_parallel(true)
	_curl_tween.tween_property(_curl, "scale", to_scale, seconds) \
			.set_trans(Tween.TRANS_QUAD if curled else Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_curl_tween.tween_property(_curl, "rotation", to_rot, seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Dodge roll: the body tucks to this scale and turns about this share of its height.
const ROLL_TUCK_SCALE: float = 0.72
const ROLL_PIVOT_SHARE: float = 0.45
const ROLL_TINT: Color = Color(0.72, 0.92, 1.0, 0.45)
var _roll_pivot_m: float = 0.0


## One tucked forward somersault along the 2D `direction` over `seconds`, with
## a pale wash while it lasts. The body snaps to face the roll. Reduce Motion:
## the wash only.
## Example: `hero_model.play_roll(Vector2.RIGHT, 0.35, scenery.get_z_stretch())`
func play_roll(direction: Vector2, seconds: float, z_stretch: float) -> void:
	if _dying or _curl == null:
		return
	_yaw = atan2(-direction.y * z_stretch, direction.x)
	_has_yaw = true
	play_tint(ROLL_TINT, seconds)
	if ReduceMotion.enabled():
		return
	if _curl_tween != null and _curl_tween.is_valid():
		_curl_tween.kill()
	_pose_roll(0.0)
	_roll_pivot_m = bounds().size.y / maxf(scale.y, 0.001) * ROLL_PIVOT_SHARE
	_curl_tween = create_tween()
	_curl_tween.tween_method(_pose_roll, 0.0, 1.0, seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Poses the Curl pivot `t` (0..1) through the somersault: it turns about the
## body's middle, not its feet, and stays low on the ground while tucked.
func _pose_roll(t: float) -> void:
	var tuck: float = lerpf(1.0, ROLL_TUCK_SCALE, sin(PI * t))
	var turn := Basis(Vector3.BACK, -TAU * t).scaled(Vector3.ONE * tuck)
	var middle := Vector3(0.0, _roll_pivot_m, 0.0)
	_curl.transform = Transform3D(turn, middle * tuck - turn * middle)


## How fast the body turns to face its blow (radians per second share, like
## TURN_SPEED but snappier).
const SWING_TURN_SPEED: float = 26.0


## The hero's basic attack (HeroSwing): swing `step` (0-2) toward the 2D
## `direction`, the blow landing in `lead` seconds. The legs keep walking.
## Reduce Motion: only the turn toward the target.
## Example: `hero_model.play_swing(2, target - hero_position, 0.3, z_stretch)`
func play_swing(step: int, direction: Vector2, lead: float, z_stretch: float) -> void:
	if _dying or _skeleton == null:
		return
	if direction != Vector2.ZERO:
		_swing_yaw = atan2(-direction.y * z_stretch, direction.x)
		_has_yaw = true
	if ReduceMotion.enabled():
		_yaw = _swing_yaw
		rotation.y = _yaw
		return
	if _swing == null:
		_swing = HeroSwing.new(_skeleton)
	_swing.wrist_offset = _wrist_offset
	_swing.start(step, lead)


## A weapon whose middle is this far below the wrist hangs low.
const LOW_WEAPON_MARGIN_M: float = 0.05
## See set_held_weapon().
var _wrist_offset: float = 0.0

const CHEER_TINT: Color = Color(1.0, 0.72, 0.2, 0.5)
const CHEER_TINT_SECONDS: float = 0.5


## Level-up: a leap with both fists up and a golden wash, facing the 2D
## `direction` (ZERO keeps the heading). A blow that starts meanwhile takes over.
## Reduce Motion: the wash only.
## Example: `hero_model.play_cheer(Vector2.DOWN, scenery.get_z_stretch())`
func play_cheer(direction: Vector2, z_stretch: float) -> void:
	if _dying or _skeleton == null:
		return
	play_tint(CHEER_TINT, CHEER_TINT_SECONDS)
	if ReduceMotion.enabled():
		return
	if direction == Vector2.ZERO:
		_swing_yaw = _yaw
	play_swing(HeroSwing.CHEER, direction, HeroSwing.windup_seconds(HeroSwing.CHEER), z_stretch)


## The hero's swing player, or null before enable_idle_life() or play_swing().
func get_swing() -> HeroSwing:
	return _swing


## True while rolled up (set_curled).
func is_curled() -> bool:
	return _curled


var _downed: bool = false


## Lays the body on its side and lets it lie, or stands it up again at once. Unlike
## play_death() the model stays. Call it every frame if you like; only a change acts.
func set_downed(downed: bool) -> void:
	if downed == _downed or _rig == null:
		return
	_downed = downed
	for running: Tween in [_flinch_tween, _attack_tween]:
		if running != null and running.is_valid():
			running.kill()
	if _death_tween != null and _death_tween.is_valid():
		_death_tween.kill()
	if not downed or ReduceMotion.enabled():
		_rig.rotation.x = deg_to_rad(TOPPLE_DEGREES) if downed else 0.0
		return
	_death_tween = create_tween()
	_death_tween.tween_property(_rig, "rotation:x", deg_to_rad(TOPPLE_DEGREES), DOWNED_SECONDS) \
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## True once play_death() has started.
func is_dying() -> bool:
	return _dying


## Plays this body's death where it stands (see DeathStyle), fades it out and
## frees the model. The owner lets go of it first: from here the model runs
## on its own, so it outlives the monster node.
## fall_px: how high it flew above the ground (2D px; 0 = a ground monster),
## a flyer falls that far; boss: a slower, heavier death.
## Example: `model.play_death(0.0, false)`
func play_death(fall_px: float, boss: bool) -> void:
	if _dying:
		return
	_dying = true
	if _gait != null:
		_gait.transform = Transform3D.IDENTITY
	if _flinch_tween != null and _flinch_tween.is_valid():
		_flinch_tween.kill()
	if _attack_tween != null and _attack_tween.is_valid():
		_attack_tween.kill()
	var seconds: float = death_seconds(boss)
	_death_tween = create_tween()
	if _rig == null or ReduceMotion.enabled():
		_death_tween.tween_method(set_alpha, _alpha, 0.0, seconds)
		_death_tween.tween_callback(queue_free)
		return
	_rig.scale = Vector3.ONE
	_rig.rotation = Vector3.ZERO
	var motion: float = seconds * (1.0 - DEATH_FADE_SHARE)
	var fade: float = seconds * DEATH_FADE_SHARE
	var moves := _death_tween.set_parallel(true)
	match death_style_for(_model_id, fall_px > 0.0):
		DeathStyle.SPLAT:
			moves.tween_property(_rig, "scale", Vector3(1.5, 0.12, 1.5), motion * 0.6) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		DeathStyle.FLIP:
			moves.tween_property(_rig, "rotation:x", deg_to_rad(FLIP_DEGREES), motion) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			moves.tween_property(_rig, "position:y", FLIP_HOP_M, motion * 0.4) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			moves.tween_property(_rig, "position:y", 0.0, motion * 0.6).set_delay(motion * 0.4) \
					.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		DeathStyle.FALL:
			moves.tween_property(_rig, "rotation:y", deg_to_rad(FALL_SPIN_DEGREES), motion) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			moves.tween_property(_rig, "rotation:x", deg_to_rad(FALL_TILT_DEGREES), motion)
			moves.tween_property(_rig, "position:y", -fall_px / maxf(scale.y, 0.001), motion) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_:
			# Topple onto its side (models face +X, so a roll about X).
			moves.tween_property(_rig, "rotation:x", deg_to_rad(TOPPLE_DEGREES), motion) \
					.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			moves.tween_property(_rig, "position:y", -TOPPLE_SINK_M, fade).set_delay(motion)
	moves.tween_method(set_alpha, _alpha, 0.0, fade).set_delay(motion)
	_death_tween.chain().tween_callback(queue_free)


## The attack style for a model id; flyers always dive.
## Example: `UnitModel3D.strike_style_for(&"rift_hound", false)` -> POUNCE
static func strike_style_for(model_id: StringName, flying: bool) -> StrikeStyle:
	if flying:
		return StrikeStyle.DIVE
	return STRIKE_STYLE_BY_MODEL.get(model_id, StrikeStyle.SWING)


## Seconds one play_attack() motion takes.
static func attack_seconds() -> float:
	return ATTACK_WINDUP_SECONDS + ATTACK_STRIKE_SECONDS + ATTACK_HOLD_SECONDS + ATTACK_SETTLE_SECONDS


## True while an attack motion is playing (flinches wait for it).
func is_attacking() -> bool:
	return _attack_tween != null and _attack_tween.is_valid() and _attack_tween.is_running()


## Attack motions started so far (for tests; counted under Reduce Motion too).
func get_attack_count() -> int:
	return _attacks


## Strikes along its facing in its family's style (see StrikeStyle): wind
## back, strike, hold the impact, settle. Rides on the rig, so the walk and placement go on.
## Reduce Motion skips the motion. flying: dive instead of the model's style.
## Example: `model.play_attack(false)`
func play_attack(flying: bool) -> void:
	if _dying:
		return
	_attacks += 1
	if _rig == null or ReduceMotion.enabled():
		return
	if _flinch_tween != null and _flinch_tween.is_valid():
		_flinch_tween.kill()
	if _attack_tween != null and _attack_tween.is_valid():
		_attack_tween.kill()
	_rig.position = Vector3.ZERO
	_rig.rotation = Vector3.ZERO
	_rig.scale = Vector3.ONE
	_attack_tween = create_tween()
	# Models face +X: forward is +X, leaning forward is a negative turn about Z.
	var wind: Dictionary = {}
	var strike: Dictionary = {}
	match strike_style_for(_model_id, flying):
		StrikeStyle.POUNCE:
			wind = {"scale": Vector3(1.1, POUNCE_CROUCH, 1.1)}
			strike = {"scale": Vector3(0.92, 1.12, 0.92),
					"position": Vector3(POUNCE_LEAP_M, POUNCE_HOP_M, 0.0)}
		StrikeStyle.SLAM:
			wind = {"scale": Vector3(0.85, SLAM_STRETCH, 0.85)}
			strike = {"scale": Vector3(SLAM_SPREAD, SLAM_SQUASH, SLAM_SPREAD),
					"position": Vector3(SWING_STEP_M, 0.0, 0.0)}
		StrikeStyle.DIVE:
			wind = {"position": Vector3(-0.05, DIVE_RISE_M, 0.0),
					"rotation": Vector3(0.0, 0.0, deg_to_rad(10.0))}
			strike = {"position": Vector3(DIVE_FORWARD_M, -DIVE_DROP_M, 0.0),
					"rotation": Vector3(0.0, 0.0, deg_to_rad(DIVE_PITCH_DEGREES))}
		_:
			wind = {"rotation": Vector3(0.0, 0.0, deg_to_rad(SWING_BACK_DEGREES)),
					"position": Vector3(-0.05, 0.0, 0.0)}
			strike = {"rotation": Vector3(0.0, 0.0, deg_to_rad(SWING_FORWARD_DEGREES)),
					"position": Vector3(SWING_STEP_M, 0.0, 0.0)}
	_tween_rig(wind, ATTACK_WINDUP_SECONDS, Tween.TRANS_SINE, Tween.EASE_OUT)
	_tween_rig(strike, ATTACK_STRIKE_SECONDS, Tween.TRANS_QUAD, Tween.EASE_IN)
	_attack_tween.tween_interval(ATTACK_HOLD_SECONDS)
	_tween_rig({"position": Vector3.ZERO, "rotation": Vector3.ZERO, "scale": Vector3.ONE},
			ATTACK_SETTLE_SECONDS, Tween.TRANS_BACK, Tween.EASE_OUT)


## A leaking monster's last blow: it strikes the gate, then fades and frees
## itself (the owner lets go of it first, like play_death).
## Example: `model.play_gate_strike(false)`
func play_gate_strike(flying: bool) -> void:
	if _dying:
		return
	play_attack(flying)
	_dying = true
	var hold: float = 0.0 if ReduceMotion.enabled() else ATTACK_WINDUP_SECONDS + ATTACK_STRIKE_SECONDS
	_death_tween = create_tween()
	_death_tween.tween_method(set_alpha, _alpha, 0.0, GATE_FADE_SECONDS).set_delay(hold)
	_death_tween.tween_callback(queue_free)


## Plays `beats` on the rig, one after another, then settles in the rest pose. A
## beat is {"to": rig properties, "s": seconds, "trans": Tween.TransitionType,
## "ease": Tween.EaseType}; the last two are optional. Reduce Motion, an attack or
## dying skips it; a new motion replaces the running one. See CreatureMotions.
## Example: `model.play_motion(CreatureMotions.joy(&"glimmer_hare"))`
func play_motion(beats: Array[Dictionary]) -> void:
	if _dying or _rig == null or ReduceMotion.enabled() or not is_inside_tree():
		return
	if _attack_tween != null and _attack_tween.is_valid():
		_attack_tween.kill()
	_rest_rig()
	_attack_tween = create_tween()
	for beat: Dictionary in beats:
		_tween_rig(beat["to"], beat["s"], beat.get("trans", Tween.TRANS_SINE), beat.get("ease", Tween.EASE_IN_OUT))
	_attack_tween.tween_callback(_rest_rig)


func _rest_rig() -> void:
	_rig.position = Vector3.ZERO
	_rig.rotation = Vector3.ZERO
	_rig.scale = Vector3.ONE


## Two happy little hops on the spot (the companion joining in an emote).
## Skipped under Reduce Motion and while attacking or dying.
## Example: `companion_model.play_hop()`
func play_hop() -> void:
	if _dying or _rig == null or is_attacking() or ReduceMotion.enabled() or not is_inside_tree():
		return
	_attack_tween = create_tween()
	for i: int in 2:
		_tween_rig({"position:y": HOP_JOY_M}, HOP_JOY_SECONDS, Tween.TRANS_QUAD, Tween.EASE_OUT)
		_tween_rig({"position:y": 0.0}, HOP_JOY_SECONDS, Tween.TRANS_QUAD, Tween.EASE_IN)


## One beat of the attack: tweens every rig property in `to` together.
func _tween_rig(to: Dictionary, seconds: float, trans: Tween.TransitionType,
		ease_type: Tween.EaseType) -> void:
	var first: bool = true
	for property: String in to:
		var chain: Tween = _attack_tween if first else _attack_tween.parallel()
		chain.tween_property(_rig, property, to[property], seconds) \
				.set_trans(trans).set_ease(ease_type)
		first = false

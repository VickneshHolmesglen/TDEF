class_name WalkCycle
extends RefCounted

## The walk of one rigged model, smoothed (ADR-0050). The models carry four walk poses,
## taken from sine curves in Blender; played straight they move in jerks. This rebuilds
## the curves from the four poses, eases between standing and walking, and lets heads,
## ears and tails react to the body. UnitModel3D owns one per model.
##
## Example:
##   var cycle := WalkCycle.make(player, skeleton, &"goblin_runner_walk")
##   cycle.pose(0.25, 1.0)          # a quarter through the stride, fully walking
##   cycle.follow(turn, 0.25, 1.0, 0.0, clock)

## The model file's own keys, in seconds: standing, then four poses of one loop.
const REST_TIME: float = 1.0 / 24.0
const LOOP_START: float = 2.0 / 24.0
const POSE_STEP: float = 1.0 / 24.0
## The smoothed action, added to the model file's library: the loop runs over 0..1.
const NAME: StringName = &"smooth_cycle"
const KEYS: int = 16
## Ground covered per loop for each metre a foot swings: between 2 (the average speed of
## a planted foot) and PI (its fastest), so feet neither skate nor drag.
const GROUND_PER_SWING: float = 2.5
const FOOT_PREFIXES: Array[String] = ["foot.", "paw_"]
const FOLLOW_BONES: Array[StringName] = [&"head", &"tail", &"ear.L", &"ear.R"]
## Degrees: how far the head looks into a turn and the tail trails out of it.
const HEAD_TURN: float = 16.0
const TAIL_TURN: float = 34.0
const TAIL_SWAY: float = 9.0
const TAIL_IDLE: float = 11.0
const EAR_FLOP: float = 11.0
const EAR_DRAG: float = 6.0
const EAR_FLICK: float = 22.0

var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _rest: Dictionary = {}  # bone index -> Quaternion while standing
var _rig: Node3D = null  # the node the bob is keyed on
var _rig_rest: Vector3 = Vector3.ZERO
var _frames: Dictionary[StringName, Quaternion] = {}  # follow bone -> its parent's rest frame
var _bones: Dictionary[StringName, int] = {}
var _swing_m: float = 0.0


## The cycle of the action `walk`, or null when the model has none.
static func make(player: AnimationPlayer, skeleton: Skeleton3D, walk: StringName) -> WalkCycle:
	if player == null or skeleton == null or walk == &"":
		return null
	var library: AnimationLibrary = player.get_animation_library(&"")
	if not library.has_animation(NAME):
		library.add_animation(NAME, _bake(player, skeleton, player.get_animation(walk)))
	return WalkCycle.new(player, skeleton, library.get_animation(NAME))


func _init(player: AnimationPlayer, skeleton: Skeleton3D, cycle: Animation) -> void:
	_player = player
	_skeleton = skeleton
	_rest = cycle.get_meta(&"rest")
	if cycle.has_meta(&"rig"):
		_rig = player.get_node(player.root_node).get_node_or_null(cycle.get_meta(&"rig")) as Node3D
		_rig_rest = cycle.get_meta(&"rig_rest")
	for bone: StringName in FOLLOW_BONES:
		var index: int = skeleton.find_bone(bone)
		if index < 0:
			continue
		_bones[bone] = index
		var parent: int = skeleton.get_bone_parent(index)
		_frames[bone] = skeleton.get_bone_global_rest(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	_player.assigned_animation = NAME
	if not cycle.has_meta(&"swing"):
		cycle.set_meta(&"swing", _measure_swing())
	_swing_m = cycle.get_meta(&"swing")
	pose(0.0, 0.0)


## Ground covered by one loop, metres of the model file; 0 for a body without feet.
func stride_m() -> float:
	return _swing_m * GROUND_PER_SWING


## Poses the body at `phase` (0..1) of the loop. `weight`: 0 stands, 1 walks, above 1
## swings wider than the walk (a sprint).
func pose(phase: float, weight: float) -> void:
	_player.seek(phase, true)
	if is_equal_approx(weight, 1.0):
		return
	for index: int in _rest:
		var still: Quaternion = _rest[index]
		_skeleton.set_bone_pose_rotation(index, still.slerp(_skeleton.get_bone_pose_rotation(index), weight))
	if _rig != null:
		_rig.position = _rig_rest.lerp(_rig.position, weight)


## Head, ears and tail on top of pose(): the head leads a turn, the tail drags behind it
## and ears flop a beat after each step. `turn`: -1..1, left +; `walking`, `idling`: 0..1;
## `clock`: seconds, for the small moves of a standing animal.
func follow(turn: float, phase: float, walking: float, idling: float, clock: float) -> void:
	if _bones.has(&"head") and absf(turn) > 0.01:
		_sway(&"head", turn * HEAD_TURN, 0.0)
	if _bones.has(&"tail"):
		_sway(&"tail", turn * TAIL_TURN + sin(TAU * phase - 0.8) * TAIL_SWAY * walking \
				+ sin(clock * 2.6) * TAIL_IDLE * idling, 0.0)
	if _bones.has(&"ear.L"):
		var flop: float = (EAR_DRAG + sin(TAU * 2.0 * phase - 1.1) * EAR_FLOP) * walking
		# Standing, one ear flicks now and then, never both together.
		var beat: float = fposmod(clock, 3.7)
		_sway(&"ear.L", 0.0, flop + _flick(beat) * idling)
		_sway(&"ear.R", 0.0, flop + _flick(beat - 1.9) * idling)


static func _flick(beat: float) -> float:
	return sin(beat / 0.22 * PI) * EAR_FLICK if beat > 0.0 and beat < 0.22 else 0.0


## Turns `bone` in the body's frame by `yaw` (left +) and `pitch` (nose up +), degrees.
func _sway(bone: StringName, yaw: float, pitch: float) -> void:
	var frame: Quaternion = _frames[bone]
	var turn := Quaternion(Vector3.UP, deg_to_rad(yaw)) * Quaternion(Vector3.BACK, deg_to_rad(pitch))
	var index: int = _bones[bone]
	_skeleton.set_bone_pose_rotation(index, frame.inverse() * turn * frame * _skeleton.get_bone_pose_rotation(index))


func _measure_swing() -> float:
	var feet: Array[int] = []
	for index: int in _skeleton.get_bone_count():
		for prefix: String in FOOT_PREFIXES:
			if _skeleton.get_bone_name(index).begins_with(prefix):
				feet.append(index)
	var swing: float = 0.0
	for foot: int in feet:
		var low: float = INF
		var high: float = -INF
		for k: int in KEYS:
			_player.seek(float(k) / KEYS, true)
			var x: float = _skeleton.get_bone_global_pose(foot).origin.x
			low = minf(low, x)
			high = maxf(high, x)
		swing += (high - low) / feet.size()
	return swing


## `walk` as a smooth loop over 0..1, with the standing pose in its metadata.
static func _bake(player: AnimationPlayer, skeleton: Skeleton3D, walk: Animation) -> Animation:
	var out := Animation.new()
	out.length = 1.0
	var rest: Dictionary = {}
	var skeleton_path: NodePath = player.get_node(player.root_node).get_path_to(skeleton)
	for track: int in walk.get_track_count():
		var path: NodePath = walk.track_get_path(track)
		var type: int = walk.track_get_type(track)
		if type == Animation.TYPE_ROTATION_3D:
			var bone: int = skeleton.find_bone(path.get_concatenated_subnames())
			if bone >= 0:
				rest[bone] = walk.rotation_track_interpolate(track, REST_TIME)
			var poses: Array[Vector4] = []
			for k: int in 4:
				var q: Quaternion = walk.rotation_track_interpolate(track, LOOP_START + k * POSE_STEP)
				var v := Vector4(q.x, q.y, q.z, q.w)
				# q and -q are the same turn; keep to one side so the sum makes sense.
				poses.append(-v if not poses.is_empty() and v.dot(poses[0]) < 0.0 else v)
			var into: int = _add_track(out, type, path)
			for k: int in KEYS + 1:
				var v: Vector4 = _wave(poses, TAU * k / KEYS).normalized()
				out.rotation_track_insert_key(into, float(k) / KEYS, Quaternion(v.x, v.y, v.z, v.w))
		elif type == Animation.TYPE_POSITION_3D:
			var spots: Array[Vector4] = []
			for k: int in 4:
				var p: Vector3 = walk.position_track_interpolate(track, LOOP_START + k * POSE_STEP)
				spots.append(Vector4(p.x, p.y, p.z, 0.0))
			var into: int = _add_track(out, type, path)
			for k: int in KEYS + 1:
				var p: Vector4 = _wave(spots, TAU * k / KEYS)
				out.position_track_insert_key(into, float(k) / KEYS, Vector3(p.x, p.y, p.z))
			if path.get_subname_count() == 0:
				out.set_meta(&"rig", path)
				out.set_meta(&"rig_rest", walk.position_track_interpolate(track, REST_TIME))
	# follow() turns these on top of the pose, so every seek has to put them back.
	for name: StringName in FOLLOW_BONES:
		var bone: int = skeleton.find_bone(name)
		if bone >= 0 and not rest.has(bone):
			rest[bone] = skeleton.get_bone_pose_rotation(bone)
			var into: int = _add_track(out, Animation.TYPE_ROTATION_3D, NodePath("%s:%s" % [skeleton_path, name]))
			out.rotation_track_insert_key(into, 0.0, rest[bone])
	out.set_meta(&"rest", rest)
	return out


static func _add_track(animation: Animation, type: int, path: NodePath) -> int:
	var track: int = animation.add_track(type)
	animation.track_set_path(track, path)
	return track


## The smoothest curve through four evenly spaced samples of a loop, at `angle`.
static func _wave(samples: Array[Vector4], angle: float) -> Vector4:
	var mean: Vector4 = (samples[0] + samples[1] + samples[2] + samples[3]) * 0.25
	return mean + (samples[0] - samples[2]) * 0.5 * cos(angle) + (samples[1] - samples[3]) * 0.5 * sin(angle) \
			+ (samples[0] - samples[1] + samples[2] - samples[3]) * 0.25 * cos(2.0 * angle)

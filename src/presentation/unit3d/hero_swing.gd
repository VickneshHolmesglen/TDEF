class_name HeroSwing
extends RefCounted

## The hero's three basic attack swings (three-hit combo, 2026-12-23, GDD
## hero.md Rule 6a), posed straight onto the rig's bones over the walk cycle:
## 0 a forehand sweep, 1 the backhand return, 2 a two-handed overhead slam.
## UnitModel3D owns one and calls apply() after each walk pose.
##
## Example:
##   var swing := HeroSwing.new(skeleton)
##   swing.start(2, HeroSwing.windup_seconds(2))  # the blow lands in 0.3 s
##   swing.apply(delta)  # every frame, after the walk pose

## Columns of a key: seconds from the blow, then degrees: torso turn (left +),
## torso lean (forward +), right arm raise (0 hanging, 90 forward, 180 up) and
## sweep (left +), left arm raise and sweep, elbow bend, wrist (weapons are
## modelled pointing up out of a hanging fist, so -150 puts one in line with the
## arm); last, hop (m).
enum { TIME, TURN, LEAN, ARM, SWEEP, OFF_ARM, OFF_SWEEP, ELBOW, WRIST, HOP }

const KEYS: Array[Array] = [
	[  # forehand: from the right hip across to the left
		[-0.18, 0.0, 0.0, 20.0, 0.0, 0.0, 0.0, 10.0, -20.0, 0.0],
		[-0.06, -48.0, 4.0, 78.0, -75.0, 35.0, 10.0, 25.0, -75.0, 0.0],
		[0.0, 22.0, 12.0, 82.0, 5.0, 10.0, 25.0, 0.0, -150.0, 0.0],
		[0.05, 40.0, 12.0, 76.0, 32.0, -15.0, 30.0, 5.0, -165.0, 0.0],
		[0.14, 45.0, 9.0, 70.0, 38.0, -18.0, 30.0, 15.0, -150.0, 0.0],
		[0.34, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	[  # backhand: from over the left shoulder down to the right
		[-0.18, 0.0, 0.0, 20.0, 0.0, 0.0, 0.0, 10.0, -20.0, 0.0],
		[-0.06, 55.0, -2.0, 118.0, 70.0, -20.0, 20.0, 45.0, -80.0, 0.0],
		[0.0, -15.0, 10.0, 88.0, 0.0, 30.0, 0.0, 0.0, -150.0, 0.0],
		[0.05, -34.0, 12.0, 74.0, -32.0, 50.0, -10.0, 0.0, -165.0, 0.0],
		[0.14, -40.0, 9.0, 68.0, -38.0, 50.0, -10.0, 10.0, -150.0, 0.0],
		[0.34, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	[  # slam: both hands overhead with a hop, then down onto the ground
		[-0.3, 0.0, 0.0, 20.0, 0.0, 20.0, 0.0, 10.0, -30.0, 0.0],
		[-0.08, -8.0, -20.0, 195.0, 14.0, 190.0, -18.0, 30.0, -80.0, 0.24],
		[0.0, 4.0, 40.0, 62.0, 18.0, 62.0, -22.0, 0.0, -140.0, 0.0],
		[0.18, 4.0, 44.0, 54.0, 18.0, 54.0, -22.0, 5.0, -145.0, 0.0],
		[0.5, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	[  # level-up cheer, no blow: a crouch, then a leap with both fists raised
		[-0.25, 0.0, 0.0, 10.0, 0.0, 10.0, 0.0, 10.0, -20.0, 0.0],
		[-0.12, 0.0, 22.0, 35.0, -20.0, 35.0, 20.0, 60.0, -60.0, 0.0],
		[0.0, 0.0, -14.0, 168.0, -12.0, 160.0, 14.0, 8.0, -140.0, 0.34],
		[0.16, 0.0, -10.0, 165.0, -12.0, 155.0, 14.0, 20.0, -140.0, 0.0],
		[0.95, 0.0, -12.0, 170.0, -12.0, 160.0, 14.0, 5.0, -145.0, 0.0],
		[1.25, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	# Crossbow (Longshot stance): arm + elbow + wrist - lean is about -90 while
	# aiming, which levels a weapon that points up out of a hanging fist.
	[  # bolt: levels the crossbow, shoots, a small kick
		[-0.22, 0.0, 0.0, 20.0, 0.0, 0.0, 0.0, 10.0, -20.0, 0.0],
		[-0.08, -16.0, 4.0, 52.0, 14.0, 50.0, -38.0, 38.0, -176.0, 0.0],
		[0.0, -16.0, 4.0, 52.0, 14.0, 50.0, -38.0, 38.0, -176.0, 0.0],
		[0.04, -22.0, -5.0, 60.0, 12.0, 56.0, -34.0, 46.0, -172.0, 0.0],
		[0.2, -16.0, 3.0, 52.0, 14.0, 50.0, -38.0, 38.0, -176.0, 0.0],
		[0.42, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	[  # piercing bolt: a braced, longer aim and a kick that lifts the heels
		[-0.34, 0.0, 0.0, 20.0, 0.0, 0.0, 0.0, 10.0, -20.0, 0.0],
		[-0.16, -18.0, 14.0, 58.0, 14.0, 56.0, -38.0, 38.0, -172.0, 0.0],
		[0.0, -18.0, 16.0, 60.0, 14.0, 58.0, -38.0, 38.0, -172.0, 0.0],
		[0.05, -30.0, -18.0, 78.0, 10.0, 70.0, -30.0, 52.0, -165.0, 0.07],
		[0.26, -18.0, 0.0, 52.0, 14.0, 50.0, -38.0, 38.0, -178.0, 0.0],
		[0.55, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	[  # repair: a short overhead tap on the tower in front, the off hand bracing
		[-0.26, 0.0, 6.0, 30.0, 0.0, 40.0, 0.0, 20.0, -40.0, 0.0],
		[-0.1, -14.0, -8.0, 158.0, -6.0, 62.0, 6.0, 55.0, -70.0, 0.0],
		[0.0, 14.0, 20.0, 84.0, 8.0, 66.0, -4.0, 4.0, -140.0, 0.0],
		[0.06, 10.0, 14.0, 98.0, 6.0, 64.0, -2.0, 14.0, -122.0, 0.0],
		[0.32, 0.0, 6.0, 30.0, 0.0, 40.0, 0.0, 10.0, -30.0, 0.0],
	],
	[  # taunt, no blow: hunches up, then throws both arms wide, chest out
		[-0.2, 0.0, 0.0, 20.0, 0.0, 10.0, 0.0, 10.0, -20.0, 0.0],
		[-0.08, 0.0, 24.0, 45.0, 25.0, 45.0, -25.0, 75.0, -60.0, 0.0],
		[0.0, 0.0, -18.0, 112.0, -72.0, 112.0, 72.0, 12.0, -130.0, 0.1],
		[0.12, 0.0, -14.0, 106.0, -70.0, 106.0, 70.0, 22.0, -130.0, 0.0],
		[0.55, 0.0, -18.0, 112.0, -74.0, 112.0, 74.0, 12.0, -130.0, 0.0],
		[0.8, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
]
## The step that is the level-up cheer instead of a blow.
const CHEER: int = 3
## The Longshot stance's crossbow shots; the blow is the bolt leaving.
const BOLT: int = 4
const HEAVY_BOLT: int = 5
## A hammer blow on a tower under repair.
const HAMMER: int = 6
## The Taunt's roar instead of a blow.
const TAUNT: int = 7
## How long the swing pose takes to blend in from, and back to, the walk.
const BLEND_IN_SECONDS: float = 0.08
const BLEND_OUT_SECONDS: float = 0.18

var _skeleton: Skeleton3D
var _step: int = -1
var _time: float = 0.0
var _starts: int = 0


func _init(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton


## Seconds from the start of swing `step` to its blow.
static func windup_seconds(step: int) -> float:
	return -(KEYS[step][0][TIME] as float)


## Starts swing `step` so that its blow lands in `lead` seconds (0 = now).
func start(step: int, lead: float) -> void:
	_step = clampi(step, 0, KEYS.size() - 1)
	_time = -minf(lead, windup_seconds(_step))
	_starts += 1


## True from the wind-up to the end of the follow-through.
func is_active() -> bool:
	return _step >= 0


## The swing being played (0-2, or CHEER), -1 between swings.
func get_step() -> int:
	return _step


## Swings started so far (for tests).
func get_start_count() -> int:
	return _starts


## Advances the swing and poses the bones over the current walk pose. Returns
## the hop height (metres) the body should be drawn at.
func apply(delta: float) -> float:
	if _step < 0 or _skeleton == null:
		return 0.0
	var keys: Array = KEYS[_step]
	_time += delta
	var end: float = keys[-1][TIME]
	if _time >= end:
		_step = -1
		_reset_hand()
		return 0.0
	var i: int = 0
	while i < keys.size() - 2 and _time >= (keys[i + 1][TIME] as float):
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var t: float = clampf(inverse_lerp(a[TIME], b[TIME], _time), 0.0, 1.0)
	# The strike itself accelerates into the blow; every other beat eases.
	t = t * t if is_zero_approx(b[TIME]) else smoothstep(0.0, 1.0, t)
	var weight: float = minf(
			smoothstep(0.0, BLEND_IN_SECONDS, _time - (keys[0][TIME] as float)),
			smoothstep(0.0, BLEND_OUT_SECONDS, end - _time))
	_turn(&"spine", lerpf(a[TURN], b[TURN], t), -lerpf(a[LEAN], b[LEAN], t), weight)
	_turn(&"upper_arm.R", lerpf(a[SWEEP], b[SWEEP], t), lerpf(a[ARM], b[ARM], t), weight)
	_turn(&"upper_arm.L", lerpf(a[OFF_SWEEP], b[OFF_SWEEP], t), lerpf(a[OFF_ARM], b[OFF_ARM], t), weight)
	var elbow: float = lerpf(a[ELBOW], b[ELBOW], t)
	_turn(&"forearm.R", 0.0, elbow, weight)
	_turn(&"forearm.L", 0.0, elbow, weight)
	_turn(&"hand.R", 0.0, lerpf(a[WRIST], b[WRIST], t), weight)
	return lerpf(a[HOP], b[HOP], t) * weight


## Turns `bone` from its rest pose by `pitch` (about the body's side axis, a
## hanging arm swings forward) and then `yaw` (about the vertical, left +), in
## the frame of its parent's rest, blended over the pose it has now.
func _turn(bone: StringName, yaw: float, pitch: float, weight: float) -> void:
	var index: int = _skeleton.find_bone(bone)
	if index < 0:
		return
	var parent: int = _skeleton.get_bone_parent(index)
	var frame := Quaternion.IDENTITY
	if parent >= 0:
		frame = _skeleton.get_bone_global_rest(parent).basis.get_rotation_quaternion()
	var turn := Quaternion(Vector3.UP, deg_to_rad(yaw)) * Quaternion(Vector3.BACK, deg_to_rad(pitch))
	var rest: Quaternion = _skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
	var pose: Quaternion = frame.inverse() * turn * frame * rest
	_skeleton.set_bone_pose_rotation(index, _skeleton.get_bone_pose_rotation(index).slerp(pose, weight))


## The walk cycle never keys the hand, so it has to be put back by hand.
func _reset_hand() -> void:
	var index: int = _skeleton.find_bone(&"hand.R")
	if index >= 0:
		_skeleton.reset_bone_pose(index)

class_name CreatureMotions
extends RefCounted

## How Menagerie creatures move when they are cared for: beats for
## UnitModel3D.play_motion() (design/quick-specs/creature-care-2026-12-28.md).
## Hops stay low enough for the Menagerie's frame. Models face +X, so leaning forward is a negative turn about Z.
##
## Example:
##     model.play_motion(CreatureMotions.joy(&"duskfang_fox"))

## Seconds between two bites; creature_fed.wav bites in the same rhythm.
const BITE_S: float = 0.28
const BITES: int = 3


## Head down, bite, head up, once per bite.
static func nibble() -> Array[Dictionary]:
	var beats: Array[Dictionary] = []
	for i: int in BITES:
		beats.append(_beat({"rotation:z": deg_to_rad(-11.0), "scale": Vector3(1.03, 0.95, 1.03)}, BITE_S * 0.4))
		beats.append(_beat({"rotation:z": deg_to_rad(-3.0), "scale": Vector3.ONE}, BITE_S * 0.6))
	return beats


## Leans into the hand, away and back again.
static func nuzzle() -> Array[Dictionary]:
	return [
		_beat({"rotation:x": deg_to_rad(9.0), "scale": Vector3(1.04, 0.93, 1.04)}, 0.22),
		_beat({"rotation:x": deg_to_rad(-5.0), "scale": Vector3(0.99, 1.02, 0.99)}, 0.28),
		_beat({"rotation:x": 0.0, "scale": Vector3.ONE}, 0.2),
	]


## What this species does when it is delighted. Others hop on the spot.
static func joy(species: StringName) -> Array[Dictionary]:
	match species:
		&"glimmer_hare":  # binkies: springs up and turns right round in the air, twice
			return [
				_beat({"scale": Vector3(1.12, 0.8, 1.12)}, 0.1),
				_beat({"position:y": 0.1, "rotation:y": PI, "scale": Vector3(0.96, 1.06, 0.96)}, 0.17, Tween.EASE_OUT),
				_beat({"position:y": 0.0, "rotation:y": TAU, "scale": Vector3(1.12, 0.8, 1.12)}, 0.17, Tween.EASE_IN),
				_beat({"position:y": 0.1, "rotation:y": PI * 3.0, "scale": Vector3(0.96, 1.06, 0.96)}, 0.17, Tween.EASE_OUT),
				_beat({"position:y": 0.0, "rotation:y": TAU * 2.0, "scale": Vector3(1.1, 0.85, 1.1)}, 0.17, Tween.EASE_IN),
				_beat({"scale": Vector3.ONE}, 0.15),
			]
		&"mossback_toad":  # sinks down, leaps and lands flat
			return [
				_beat({"scale": Vector3(1.2, 0.62, 1.2)}, 0.3),
				_beat({"position:y": 0.12, "scale": Vector3(0.92, 1.1, 0.92)}, 0.2, Tween.EASE_OUT),
				_beat({"position:y": 0.0, "scale": Vector3(1.26, 0.6, 1.26)}, 0.18, Tween.EASE_IN),
				_beat({"scale": Vector3(0.95, 1.08, 0.95)}, 0.16),
				_beat({"scale": Vector3.ONE}, 0.14),
			]
		&"duskfang_fox":  # play bow, then chases its tail
			return [
				_beat({"rotation:z": deg_to_rad(-14.0), "scale": Vector3(1.05, 0.9, 1.05)}, 0.24),
				_beat({"rotation:z": 0.0, "rotation:y": TAU, "rotation:x": deg_to_rad(12.0)}, 0.5, Tween.EASE_IN),
				_beat({"rotation:y": TAU * 2.0, "rotation:x": 0.0, "scale": Vector3.ONE}, 0.5, Tween.EASE_OUT),
			]
		&"emberwing_moth":  # climbs in a slow turn and glides down
			return [
				_beat({"position:y": 0.05, "rotation:y": PI}, 0.5, Tween.EASE_OUT),
				_beat({"position:y": 0.0, "rotation:y": TAU}, 0.65),
			]
		&"aurora_stag":  # rears up, comes down and bows
			return [
				_beat({"rotation:z": deg_to_rad(17.0), "position:y": 0.08}, 0.34, Tween.EASE_OUT),
				_beat({"rotation:z": deg_to_rad(20.0)}, 0.14),
				_beat({"rotation:z": deg_to_rad(-12.0), "position:y": 0.0}, 0.24, Tween.EASE_IN),
				_beat({"rotation:z": deg_to_rad(-9.0)}, 0.3),
				_beat({"rotation:z": 0.0}, 0.3),
			]
	return [
		_beat({"position:y": UnitModel3D.HOP_JOY_M}, UnitModel3D.HOP_JOY_SECONDS, Tween.EASE_OUT),
		_beat({"position:y": 0.0}, UnitModel3D.HOP_JOY_SECONDS, Tween.EASE_IN),
	]


static func _beat(to: Dictionary, seconds: float, ease_type: Tween.EaseType = Tween.EASE_IN_OUT) -> Dictionary:
	return {"to": to, "s": seconds, "ease": ease_type}

class_name RiftStrike
extends RefCounted

## One blow of a Rift Obelisk (boss-blueprints spec 2026-12-27): a rift opens over a
## monster anywhere on the map, follows it, and drops a stone blade on it.
## TowerSystem moves it and deals the damage; RiftStrikeVisual only reads it.
## Example: RiftStrike.new(4, 17, Vector2(320, 200), false)

## From the rift opening to the blade landing.
const FALL_SECONDS: float = 0.45

var tower_id: int = -1
var target_id: int = -1
## Where it comes down (map position of the monster it follows).
var at: Vector2 = Vector2.ZERO
var is_crit: bool = false
var age: float = 0.0
## The blade is down, or the rift closed because its tower is gone.
var done: bool = false
var landed: bool = false


func _init(tower: int, target: int, spot: Vector2, crit: bool) -> void:
	tower_id = tower
	target_id = target
	at = spot
	is_crit = crit

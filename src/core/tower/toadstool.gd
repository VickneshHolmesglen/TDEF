class_name Toadstool
extends RefCounted

## A toadstool that grew where a monster with a Sporecap's spores fell
## (boss-blueprints spec 2026-12-27). It stays, between waves too, until a monster
## on the ground comes near, then bursts. TowerSystem keeps it and deals the
## damage; ToadstoolVisual only reads it.
## Example: Toadstool.new(4, Vector2(320, 200))

const GROW_SECONDS: float = 0.5
## A monster this close to it sets it off.
const TRIGGER_PX: float = 34.0

var tower_id: int = -1
var at: Vector2 = Vector2.ZERO
var age: float = 0.0
## It has burst, or withered with its tower or to make room for a newer one.
var gone: bool = false
var burst: bool = false


func _init(tower: int, spot: Vector2) -> void:
	tower_id = tower
	at = spot


func is_ripe() -> bool:
	return age >= GROW_SECONDS and not gone

class_name TowerHatchling
extends RefCounted

## One hatchling of a Brood Nest (boss-blueprints spec 2026-12-27). It runs
## straight at its prey, bites once and is gone; with nothing left to bite it runs
## home and curls up in its egg again. TowerSystem moves it and deals the bite;
## TowerHatchlingVisual only reads it, so what is seen is what bites.
## Example:
##   var hatchling := TowerHatchling.new(4, tower_position)
##   if hatchling.run_to(monster_position, 0.016): bite()

const SPEED: float = 300.0  ## world px per second
const ARRIVED_PX: float = 14.0

var tower_id: int = -1
var nest: Vector2 = Vector2.ZERO
var at: Vector2 = Vector2.ZERO
## Entity id of the monster it is after, or -1 on the way home.
var target_id: int = -1
## It has bitten, is home again, or its tower is gone.
var gone: bool = false


func _init(tower: int, home: Vector2) -> void:
	tower_id = tower
	nest = home
	at = home


## Runs toward `spot`. True once it is there.
func run_to(spot: Vector2, delta: float) -> bool:
	at = at.move_toward(spot, SPEED * delta)
	return at.distance_to(spot) <= ARRIVED_PX

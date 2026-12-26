class_name TowerMoth
extends RefCounted

## One ember moth of an Emberwing Roost (boss-blueprints spec 2026-12-27). It
## leaves the roost when a monster is in reach, bites, and flits on to the next;
## with nothing to hunt it flies home. TowerSystem moves it and deals the bites;
## TowerMothVisual only reads it, so what is seen is what bites.
## Example:
##   var moth := TowerMoth.new(4, tower_position)
##   if moth.fly_to(monster_position, 0.016): bite()

const SPEED: float = 330.0  ## world px per second
## From one bite to the next, however close the next monster is (s).
const BITE_GAP: float = 0.35
## How far from its prey it circles while that is the only one around (px).
const CIRCLE_PX: float = 42.0
const CIRCLE_SPEED: float = 7.0  ## radians per second
const ARRIVED_PX: float = 8.0

var tower_id: int = -1
var roost: Vector2 = Vector2.ZERO
var at: Vector2 = Vector2.ZERO
## Entity id of the monster it is after, or -1.
var target_id: int = -1
## The monster it bit last, or -1: it looks for another one first.
var last_bitten: int = -1
var since_bite: float = BITE_GAP
## Its prey flies, so the bite lands higher up.
var hunts_flyer: bool = false
## Its tower is gone.
var gone: bool = false
var _circle: float = 0.0


func _init(tower: int, home: Vector2) -> void:
	tower_id = tower
	roost = home
	at = home


## Flies toward `spot`; `haste` multiplies its speed. True once it is there.
func fly_to(spot: Vector2, delta: float, haste: float = 1.0) -> bool:
	at = at.move_toward(spot, SPEED * haste * delta)
	return at.distance_to(spot) <= ARRIVED_PX


## Keeps flying round `spot`, for prey it has just bitten.
func circle(spot: Vector2, delta: float, haste: float = 1.0) -> void:
	_circle += CIRCLE_SPEED * haste * delta
	fly_to(spot + Vector2.from_angle(_circle) * CIRCLE_PX, delta, haste)


## Gives up the hunt and flies back to the roost.
func go_home(delta: float) -> void:
	target_id = -1
	last_bitten = -1
	at = at.move_toward(roost, SPEED * delta)


func is_home() -> bool:
	return target_id == -1 and at == roost

class_name TowerBoulder
extends RefCounted

## One stone sent off by a Rockslide Ramp (boss-blueprints spec 2026-12-27). It
## hangs in the air for `air_seconds`, lands on the first of `points` and then
## rolls along them. TowerSystem moves it and deals the hits; TowerBoulderVisual
## only reads it, so what is seen is what hits.
## Example:
##   var boulder := TowerBoulder.new(4, PackedVector2Array([Vector2.ZERO, Vector2(320, 0)]))
##   boulder.advance(0.5)  # just landed

const AIR_SECONDS: float = 0.5
const SPEED: float = 280.0  ## world px per second

var tower_id: int = -1
var points: PackedVector2Array = PackedVector2Array()
var is_crit: bool = false
## Monsters it has hit already, by entity id. Each takes one hit.
var struck: Dictionary[int, bool] = {}
var age: float = 0.0
var _length: float = 0.0
var _stopped: bool = false


func _init(tower: int, route: PackedVector2Array, crit: bool = false) -> void:
	tower_id = tower
	points = route
	is_crit = crit
	for i: int in range(1, points.size()):
		_length += points[i - 1].distance_to(points[i])


func advance(delta: float) -> void:
	age += delta


## Ends the roll early (its tower is gone).
func stop() -> void:
	_stopped = true


func is_rolling() -> bool:
	return age >= AIR_SECONDS and not is_done()


func is_done() -> bool:
	return _stopped or (age - AIR_SECONDS) * SPEED >= _length


## Where it is on the ground; the landing spot while it is still in the air.
func position() -> Vector2:
	var left: float = maxf(age - AIR_SECONDS, 0.0) * SPEED
	for i: int in range(1, points.size()):
		var stretch: float = points[i - 1].distance_to(points[i])
		if left <= stretch:
			return points[i - 1].move_toward(points[i], left)
		left -= stretch
	return points[-1]

class_name RoadWall
extends RefCounted

## The wall a Warden's Wall raises across the road (boss-blueprints spec
## 2026-12-27). MonsterManager keeps it and stops monsters at it; TowerSystem
## strikes the ones in `pressed`; RoadWallVisual only reads it.
## Example: RoadWall.new(tower_id, Vector2(400, 200), Vector2.RIGHT, 3.0)

## Monsters stop this far from its middle.
const STANDOFF_PX: float = 26.0
## A monster closer than this was standing on the spot as it rose, and walks on.
const UNDERFOOT_PX: float = 8.0
## Half its width: roads beside this one are not blocked.
const HALF_WIDTH_PX: float = 40.0

var tower_id: int = -1
var at: Vector2 = Vector2.ZERO
## The way the monsters it was raised against walk.
var heading: Vector2 = Vector2.RIGHT
## How long it stands, and the longest it holds one monster.
var seconds: float = 0.0
var remaining: float = 0.0
var down: bool = false
## A boss broke through it, and which one (-1: none).
var smashed: bool = false
var smashed_by: int = -1
## Entity ids of the monsters it is holding back this frame.
var pressed: Array[int] = []
## Blows its spikes have struck so far.
var blows: int = 0


func _init(tower: int, middle: Vector2, way: Vector2, stands: float) -> void:
	tower_id = tower
	at = middle
	heading = way
	seconds = stands
	remaining = stands


## Distance (px) to its middle for something at `from` walking along `way`, or -1
## when it isn't ahead on that stretch of road.
## Example: a wall 60 px ahead on a straight lane -> 60.0
func gap_before(from: Vector2, way: Vector2) -> float:
	var to_wall: Vector2 = at - from
	var ahead: float = to_wall.dot(way)
	return ahead if ahead > UNDERFOOT_PX and absf(to_wall.cross(way)) < HALF_WIDTH_PX else -1.0


func advance(delta: float) -> void:
	remaining -= delta
	if remaining <= 0.0:
		lower()


## `boss_id`: the boss that broke it, or -1 when its time is up.
func lower(boss_id: int = -1) -> void:
	if not down:
		down = true
		smashed = boss_id != -1
		smashed_by = boss_id
		pressed.clear()

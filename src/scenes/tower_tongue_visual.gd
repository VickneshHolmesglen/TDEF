class_name TowerTongueVisual
extends Node2D

## The tongue of a Mire Maw (boss-blueprints spec 2026-12-27): it shoots out of
## the mouth, sticks to a monster and snaps back, with the monster on it if the
## maw swallows it (MonsterInstance.play_swallowed keeps the same time). Placed by
## MissionScene at the mouth; frees itself.
## Reduce Motion: a still tongue that fades.
## Example: fx.setup(monster_on_screen - mouth)

const PINK: Color = Color(0.93, 0.36, 0.38)
const SHINE: Color = Color(1.0, 0.66, 0.64)
const EDGE: Color = Color(0.4, 0.08, 0.12)
const WIDTH: float = 9.0
const TIP: float = 9.5
const POINTS: int = 12
const SAG_PX: float = 14.0

var _reach: Vector2 = Vector2.ZERO
var _age: float = 0.0
var _still: bool = false


## `reach`: from the mouth to the monster, in this node's space.
func setup(reach: Vector2) -> void:
	_reach = reach
	_still = ReduceMotion.enabled()
	z_index = 4


static func lifetime() -> float:
	return MonsterInstance.GULP_DELAY + MonsterInstance.GULP_SECONDS


## How far out it is, 0..1.
func out_share() -> float:
	if _still:
		return 1.0
	if _age < MonsterInstance.GULP_DELAY:
		return ease(_age / MonsterInstance.GULP_DELAY, 0.4)
	var back: float = clampf((_age - MonsterInstance.GULP_DELAY) / MonsterInstance.GULP_SECONDS, 0.0, 1.0)
	return 1.0 - back * back


func _process(delta: float) -> void:
	_age += delta
	if _age >= lifetime():
		queue_free()
		return
	if _still:
		modulate.a = 1.0 - _age / lifetime()
	queue_redraw()


func _draw() -> void:
	var tip: Vector2 = _reach * out_share()
	var line := PackedVector2Array()
	for i: int in POINTS + 1:
		var t: float = float(i) / POINTS
		line.append(tip * t + Vector2(0.0, sin(PI * t) * SAG_PX * (1.0 - out_share())))
	draw_polyline(line, EDGE, WIDTH + 4.0, true)
	draw_circle(tip, TIP + 2.0, EDGE)
	draw_polyline(line, PINK, WIDTH, true)
	draw_circle(tip, TIP, PINK)
	draw_circle(tip - Vector2(2.5, 3.0), TIP * 0.35, SHINE)

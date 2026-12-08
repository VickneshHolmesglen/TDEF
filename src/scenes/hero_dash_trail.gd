class_name HeroDashTrail
extends Node2D

## Dash Strike (2026-12-08): the afterimage of a hero dash. Placed by
## MissionScene at the dash's end point on GEventBus.hero_dashed; frees itself
## after LIFE_SECONDS. A tapered streak runs back along the dash, speed lines
## trail beside it, and a white slash flashes where the hero lands.
## Reduce Motion: no speed lines, just the fading streak and flash.

const LIFE_SECONDS: float = 0.3
const STREAK_COLOR: Color = Color(1.0, 0.86, 0.45)
const LINE_COLOR: Color = Color(1.0, 0.55, 0.15)
const STREAK_WIDTH: float = 16.0

var _time: float = 0.0
var _from_local: Vector2 = Vector2.ZERO
var _still: bool = false


## Starts the trail. from_local is the dash's start relative to this node
## (the dash end).
## Example: fx.setup(dash_start - dash_end)
func setup(from_local: Vector2) -> void:
	_from_local = from_local
	_still = ReduceMotion.enabled()
	z_index = 4
	queue_redraw()


## Seconds since the dash.
func get_elapsed() -> float:
	return _time


func _process(delta: float) -> void:
	_time += delta
	if _time >= LIFE_SECONDS:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var fade: float = 1.0 - clampf(_time / LIFE_SECONDS, 0.0, 1.0)
	var length: float = _from_local.length()
	if length > 1.0 and fade > 0.05:
		var back: Vector2 = _from_local / length
		var side: Vector2 = back.orthogonal()
		var tail: Vector2 = _from_local * (0.3 + 0.7 * fade)
		var half: float = STREAK_WIDTH * 0.5 * fade
		draw_colored_polygon(PackedVector2Array([side * half, tail, -side * half]),
				Color(STREAK_COLOR, 0.7 * fade))
		if not _still:
			for i: int in 3:
				var offset: Vector2 = side * (float(i) - 1.0) * STREAK_WIDTH * 0.9
				var start: Vector2 = offset + back * (8.0 + 10.0 * float(i % 2))
				draw_line(start, start + back * length * 0.5 * fade, Color(LINE_COLOR, 0.8 * fade), 2.0)
	var flash: float = clampf(1.0 - _time / (LIFE_SECONDS * 0.6), 0.0, 1.0)
	if flash > 0.0:
		var slash: Vector2 = Vector2(14.0, -14.0) * (1.0 + (1.0 - flash) * 0.6)
		draw_line(-slash, slash, Color(1.0, 1.0, 1.0, flash), 4.0 * flash + 1.0)
		draw_circle(Vector2.ZERO, 10.0 * flash, Color(1.0, 0.95, 0.75, 0.6 * flash))

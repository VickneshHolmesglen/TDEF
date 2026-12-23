class_name HeroStanceRing
extends Node2D

## The reach of the stance the hero just took, as a ring that sweeps out from
## (Longshot) or draws in to (Close) its edge, holds and fades (GDD hero.md
## Rule 6b). Follows the hero and frees itself. Reduce Motion: no sweep.

const SWEEP_SECONDS: float = 0.18
const HOLD_SECONDS: float = 0.45
const FADE_SECONDS: float = 0.35
const SEGMENTS: int = 72

var _color: Color = StanceLine.CLOSE_COLOR
var _reach: float = 0.0
var _start: float = 0.0
var _feet: Callable = Callable()
var _time: float = 0.0


## longshot: the stance just taken. reach: its reach in world units. feet:
## returns the hero's position on screen, read every frame.
## Example: fx.setup(true, 352.0, _hero_feet_on_screen)
func setup(longshot: bool, reach: float, feet: Callable) -> void:
	_color = StanceLine.LONGSHOT_COLOR if longshot else StanceLine.CLOSE_COLOR
	_reach = reach
	_start = 0.2 if longshot else 1.4
	_feet = feet
	z_index = 2
	global_position = _feet.call()


## Seconds until it frees itself.
func lifetime() -> float:
	return SWEEP_SECONDS + HOLD_SECONDS + FADE_SECONDS


func _process(delta: float) -> void:
	_time += delta
	if _time >= lifetime() or not _feet.is_valid():
		queue_free()
		return
	global_position = _feet.call()
	queue_redraw()


func _draw() -> void:
	var sweep: float = 1.0 if ReduceMotion.enabled() else clampf(_time / SWEEP_SECONDS, 0.0, 1.0)
	var fade: float = 1.0 - clampf((_time - SWEEP_SECONDS - HOLD_SECONDS) / FADE_SECONDS, 0.0, 1.0)
	var radius: float = _reach * lerpf(_start, 1.0, 1.0 - pow(1.0 - sweep, 3.0))
	draw_circle(Vector2.ZERO, radius, Color(_color, 0.07 * fade))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, SEGMENTS, Color(0.1, 0.12, 0.2, 0.45 * fade), 6.0, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, SEGMENTS, Color(_color, 0.95 * fade), 3.0, true)

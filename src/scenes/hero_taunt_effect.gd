class_name HeroTauntEffect
extends Node2D

## The Taunt (GDD hero.md Rule 26e): shout lines burst off the hero, a red wave
## rolls out to the taunt's reach, and a broken ring turns slowly around the
## hero for as long as the monsters stay on them. Follows the hero and frees
## itself. Reduce Motion: no wave or turning, the ring just fades.

const WAVE_SECONDS: float = 0.45
const SHOUT_SECONDS: float = 0.4
const FADE_SECONDS: float = 0.5
const DASHES: int = 14
const TURN_SPEED: float = 0.35
const SHOUT_LINES: int = 12
## The shout leaves the hero's chest, not the feet.
const CHEST_PX: float = 34.0
const COLOR: Color = Color(1.0, 0.36, 0.2)
const HOT: Color = Color(1.0, 0.86, 0.6)
const DARK: Color = Color(0.25, 0.04, 0.02)

var _radius: float = 0.0
var _seconds: float = 0.0
var _feet: Callable = Callable()
var _time: float = 0.0
var _painted: bool = false


## radius: the taunt's reach in world units. seconds: how long monsters stay on
## the hero. feet: returns the hero's position on screen, read every frame.
## Example: fx.setup(224.0, 4.0, _hero_feet_on_screen)
func setup(radius: float, seconds: float, feet: Callable) -> void:
	_radius = radius
	_seconds = seconds
	_feet = feet
	z_index = 2
	global_position = _feet.call()
	_painted = PaintedVfx.play(self, &"Shout", Vector2.ZERO, radius, COLOR) != null


func _process(delta: float) -> void:
	_time += delta
	if _time >= _seconds or not _feet.is_valid():
		queue_free()
		return
	global_position = _feet.call()
	queue_redraw()


func _draw() -> void:
	var still: bool = ReduceMotion.enabled()
	var fade: float = clampf((_seconds - _time) / FADE_SECONDS, 0.0, 1.0)
	var wave: float = 1.0 if still else clampf(_time / WAVE_SECONDS, 0.0, 1.0)
	var reach: float = _radius * (1.0 - pow(1.0 - wave, 3.0))
	if wave < 1.0 and not _painted:
		draw_circle(Vector2.ZERO, reach, Color(COLOR, 0.2 * (1.0 - wave)))
		draw_arc(Vector2.ZERO, reach, 0.0, TAU, 64, Color(DARK, 0.5 * (1.0 - wave)), 16.0, true)
		draw_arc(Vector2.ZERO, reach, 0.0, TAU, 64, Color(HOT, 1.0 - wave), 8.0, true)
	var turn: float = 0.0 if still else _time * TURN_SPEED
	var slot: float = TAU / DASHES
	for i: int in DASHES:
		var from: float = turn + slot * i
		draw_arc(Vector2.ZERO, reach, from, from + slot * 0.6, 6, Color(DARK, 0.4 * fade), 6.0, true)
		draw_arc(Vector2.ZERO, reach, from, from + slot * 0.6, 6, Color(COLOR, 0.85 * fade), 3.0, true)
	if not still and not _painted and _time < SHOUT_SECONDS:
		_draw_shout(_time / SHOUT_SECONDS)


func _draw_shout(t: float) -> void:
	var chest := Vector2(0.0, -CHEST_PX)
	for i: int in SHOUT_LINES:
		var dir := Vector2.from_angle(TAU * (i + 0.5) / SHOUT_LINES)
		var near: float = lerpf(26.0, 74.0, t)
		var far: float = near + (30.0 if i % 2 == 0 else 18.0) * (1.0 - t)
		draw_line(chest + dir * near, chest + dir * far, Color(DARK, 0.6 * (1.0 - t)), 7.0, true)
		draw_line(chest + dir * near, chest + dir * far, Color(HOT, 1.0 - t), 4.0, true)

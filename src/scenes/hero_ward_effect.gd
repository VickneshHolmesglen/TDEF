class_name HeroWardEffect
extends Node2D

## Warding Stone (2026-12-08): what the player sees while a hero ward is
## planted. Placed by MissionScene at the ward on GEventBus.hero_ward_planted;
## frees itself when the ward ends. The ward's strikes themselves are resolved
## by Hero; this node only mirrors their timing.
##   1. Rise (RISE_SECONDS): the rune stone pops up out of the ground.
##   2. Planted: a faint ring marks the ward's reach, the rune glows, and on
##      placement and every pulse interval a bright ring sweeps out to the reach.
##   3. The last FADE_SECONDS fade everything out.
## Reduce Motion: no pop-up overshoot and the rune glow holds steady.

const RISE_SECONDS: float = 0.18
const FADE_SECONDS: float = 0.35
const PULSE_SECONDS: float = 0.45
## Reach of the dust the stone throws up as it breaks the ground.
const PLANT_DUST_PX: float = 34.0
const STONE_COLOR: Color = Color(0.58, 0.58, 0.55)
const STONE_SHADE: Color = Color(0.36, 0.37, 0.38)
const OUTLINE_COLOR: Color = Color(0.1, 0.07, 0.09)
const RUNE_COLOR: Color = Color(0.47, 0.9, 1.0)
const REACH_COLOR: Color = Color(0.47, 0.9, 1.0, 0.22)

var _time: float = 0.0
var _radius: float = 128.0
var _duration: float = 6.0
var _pulse_interval: float = 1.5
var _still: bool = false


## Starts the effect. radius is the ward's reach in world units; duration and
## pulse_interval match the ward's own (Hero pulses on placement, then every
## pulse_interval s).
## Example: fx.setup(128.0, 6.0, 1.5)
func setup(radius: float, duration: float, pulse_interval: float) -> void:
	_radius = maxf(radius, 1.0)
	_duration = maxf(duration, RISE_SECONDS + FADE_SECONDS)
	_pulse_interval = maxf(pulse_interval, 0.05)
	_still = ReduceMotion.enabled()
	z_index = 1
	PaintedVfx.play(self, &"Ground_Slam", Vector2.ZERO, PLANT_DUST_PX)
	queue_redraw()


## Seconds since the ward was planted.
func get_elapsed() -> float:
	return _time


## 0..1 progress of the newest pulse ring, or -1 when no ring is showing.
func get_pulse_progress() -> float:
	var since: float = fmod(_time, _pulse_interval)
	if _time > _duration + 0.001 or since >= PULSE_SECONDS:
		return -1.0
	return since / PULSE_SECONDS


func _process(delta: float) -> void:
	_time += delta
	if _time >= _duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var alpha: float = clampf((_duration - _time) / FADE_SECONDS, 0.0, 1.0)
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 48, Color(REACH_COLOR, REACH_COLOR.a * alpha), 2.0, true)
	var pulse: float = get_pulse_progress()
	if pulse >= 0.0:
		draw_arc(Vector2.ZERO, _radius * (0.15 + 0.85 * pulse), 0.0, TAU, 48,
				Color(RUNE_COLOR, (1.0 - pulse) * 0.85 * alpha), 4.0, true)
	_draw_stone(alpha)


func _draw_stone(alpha: float) -> void:
	var rise: float = clampf(_time / RISE_SECONDS, 0.0, 1.0)
	if not _still and rise >= 1.0:
		rise = 1.0 + 0.12 * maxf(0.0, 1.0 - (_time - RISE_SECONDS) / 0.15)
	var h: float = 26.0 * rise
	var w: float = 9.0
	draw_circle(Vector2(0.0, 1.0), 12.0, Color(0.0, 0.0, 0.0, 0.25 * alpha))
	if h < 6.0:
		return  # too low for the bevelled outline to form a valid polygon
	var body := PackedVector2Array([Vector2(-w, 0.0), Vector2(-w, -h + 5.0), Vector2(-w + 4.0, -h),
			Vector2(w - 4.0, -h), Vector2(w, -h + 5.0), Vector2(w, 0.0)])
	draw_colored_polygon(body, Color(STONE_COLOR, alpha))
	draw_rect(Rect2(2.0, -h + 3.0, w - 2.0, h - 3.0), Color(STONE_SHADE, alpha))
	body.append(body[0])
	draw_polyline(body, Color(OUTLINE_COLOR, alpha), 2.0)
	if rise < 0.6:
		return
	var glow: float = 1.0 if _still else 0.75 + 0.25 * sin(_time * 7.0)
	var rune := Color(RUNE_COLOR, alpha * glow)
	var top: float = -h + 8.0
	draw_line(Vector2(0.0, top), Vector2(0.0, -5.0), rune, 2.0)
	draw_line(Vector2(-4.0, top + 4.0), Vector2(0.0, top + 7.0), rune, 2.0)
	draw_line(Vector2(4.0, top + 4.0), Vector2(0.0, top + 7.0), rune, 2.0)
	draw_circle(Vector2(0.0, top + 7.0), 2.5, Color(1.0, 1.0, 1.0, alpha * glow))

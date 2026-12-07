class_name SabotageEffect
extends Node2D

## Saboteurs (2026-12-07, monster roles slice 2): what the player sees when a
## Goblin Saboteur jams a tower. Placed by MissionScene at the tower's position
## on GEventBus.tower_sabotaged; frees itself when the jam ends.
##   1. Flight (FLIGHT_SECONDS): a black jinx bomb with a fizzing fuse arcs
##      from the saboteur to the tower's crown.
##   2. Burst: a sickly green flash ring where it lands.
##   3. Jammed (the rest of the duration): grey-violet smoke wraps the crown,
##      green sparks crackle through it, and a cog with a red slash floats
##      above the tower, so a silent tower reads as "jammed", not "idle".
##   4. The last FADE_SECONDS fade everything out.
## Reduce Motion: the smoke holds still and the sparks stop flickering.

const FLIGHT_SECONDS: float = 0.4
const ARC_HEIGHT_PX: float = 60.0
const BURST_SECONDS: float = 0.25
const FADE_SECONDS: float = 0.3
## Height of the crown above the tower's ground point, in screen px.
const CROWN_Y: float = -40.0
const ICON_Y: float = CROWN_Y - 30.0
const BOMB_COLOR: Color = Color(0.12, 0.08, 0.16)
const FUSE_COLOR: Color = Color(1.0, 0.8, 0.3)
const JINX_COLOR: Color = Color(0.62, 1.0, 0.35)
const SMOKE_COLOR: Color = Color(0.36, 0.32, 0.42, 0.78)
const SLASH_COLOR: Color = Color(0.92, 0.2, 0.18)
const PUFF_COUNT: int = 7
const SPARK_COUNT: int = 3

var _time: float = 0.0
var _duration: float = 3.0
var _start: Vector2 = Vector2.ZERO
var _still: bool = false
var _spark_seed: int = 0
var _rng := RandomNumberGenerator.new()


## Starts the effect. start_local is the saboteur's position relative to this
## node (the tower); duration is how long the tower stays jammed.
## Example: fx.setup(monster_pos - tower_vis.position, 3.5)
func setup(start_local: Vector2, duration: float) -> void:
	_start = start_local
	_duration = maxf(duration, FLIGHT_SECONDS + FADE_SECONDS)
	_still = ReduceMotion.enabled()
	z_index = 5
	queue_redraw()


## Seconds since the throw.
func get_elapsed() -> float:
	return _time


## True once the bomb has landed and the tower shows as jammed.
func is_jammed_phase() -> bool:
	return _time >= FLIGHT_SECONDS


## Ends the effect at once (the tower was sold or destroyed).
func stop() -> void:
	queue_free()


func _process(delta: float) -> void:
	_time += delta
	if _time >= _duration:
		queue_free()
		return
	if not _still:
		_spark_seed = int(_time / 0.08)
	queue_redraw()


func _draw() -> void:
	var crown := Vector2(0.0, CROWN_Y)
	if _time < FLIGHT_SECONDS:
		var t: float = _time / FLIGHT_SECONDS
		var p: Vector2 = _start.lerp(crown, t) + Vector2(0.0, -ARC_HEIGHT_PX * 4.0 * t * (1.0 - t))
		draw_circle(p, 6.0, BOMB_COLOR)
		draw_circle(p + Vector2(-2.0, -2.0), 2.0, Color(0.5, 0.45, 0.6))
		draw_line(p + Vector2(3.0, -4.0), p + Vector2(6.0, -9.0), Color(0.55, 0.4, 0.25), 1.5)
		draw_circle(p + Vector2(6.0, -9.0), 2.5 + sin(_time * 60.0), FUSE_COLOR)
		return
	var alpha: float = clampf((_duration - _time) / FADE_SECONDS, 0.0, 1.0)
	var since: float = _time - FLIGHT_SECONDS
	if since < BURST_SECONDS:
		var b: float = since / BURST_SECONDS
		draw_arc(crown, 10.0 + 26.0 * b, 0.0, TAU, 28, Color(JINX_COLOR, (1.0 - b) * 0.9), 3.0, true)
		draw_circle(crown, 14.0 * (1.0 - b), Color(1.0, 1.0, 0.85, 1.0 - b))
	var grow: float = clampf(since / BURST_SECONDS, 0.0, 1.0)
	for i: int in PUFF_COUNT:
		var a: float = TAU * float(i) / float(PUFF_COUNT) + (0.0 if _still else since * 0.9)
		var r: float = 15.0 * grow
		var bob: float = 0.0 if _still else sin(since * 2.3 + float(i) * 1.3) * 3.0
		var c := crown + Vector2(cos(a) * r, sin(a) * r * 0.55 + bob)
		draw_circle(c, (8.0 + float(i % 3) * 2.0) * grow, Color(SMOKE_COLOR, SMOKE_COLOR.a * alpha))
	var rng: RandomNumberGenerator = _rng
	rng.seed = _spark_seed
	for s: int in SPARK_COUNT:
		var p0 := crown + Vector2(rng.randf_range(-16.0, 16.0), rng.randf_range(-10.0, 8.0))
		var pts := PackedVector2Array([p0])
		for k: int in 3:
			pts.append(pts[pts.size() - 1] + Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-7.0, 7.0)))
		draw_polyline(pts, Color(JINX_COLOR, alpha), 1.6, true)
	_draw_jam_icon(Vector2(0.0, ICON_Y), alpha * grow)


## A dark cog with a red slash: "this tower is jammed".
func _draw_jam_icon(at: Vector2, alpha: float) -> void:
	var pts := PackedVector2Array()
	var teeth: int = 8
	for i: int in teeth * 2:
		var a: float = TAU * float(i) / float(teeth * 2)
		var r: float = 9.0 if i % 2 == 0 else 6.5
		pts.append(at + Vector2(cos(a), sin(a)) * r)
	draw_circle(at, 11.5, Color(0.08, 0.06, 0.1, 0.7 * alpha))
	draw_colored_polygon(pts, Color(0.78, 0.76, 0.72, alpha))
	draw_circle(at, 2.6, Color(0.08, 0.06, 0.1, alpha))
	draw_line(at + Vector2(-8.0, 8.0), at + Vector2(8.0, -8.0), Color(SLASH_COLOR, alpha), 3.0, true)

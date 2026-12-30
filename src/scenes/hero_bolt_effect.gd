class_name HeroBoltEffect
extends Node2D

## A crossbow bolt of the Longshot stance (GDD hero.md Rule 6b): a muzzle flash,
## the bolt with a streak behind it and a spark where it stops. The piercing
## third bolt is a golden lance that leaves its whole line glowing. Origin at the
## hero's feet. The damage has already landed: this only shows it. Frees itself.
## Reduce Motion: the line appears in place and fades.

const FLIGHT_SECONDS: float = 0.09
const PIERCE_FLIGHT_SECONDS: float = 0.13
const FADE_SECONDS: float = 0.18
const PIERCE_FADE_SECONDS: float = 0.4
## Height above the feet that bolts fly at, and how far ahead they start.
const CHEST_PX: float = 24.0
const MUZZLE_PX: float = 30.0
## The crossbow sits this far to the right of the aim and above chest height.
const BOW_SIDE_PX: float = 18.0
const BOW_RAISE_PX: float = 9.0
const TRAIL_PX: float = 90.0
const BOLT_PX: float = 20.0
const BOLT_COLOR: Color = Color(1.0, 0.97, 0.86)
const STREAK_COLOR: Color = Color(0.55, 0.85, 1.0)
const PIERCE_COLOR: Color = Color(1.0, 0.7, 0.2)
const SPARK_RAYS: int = 6

var _from: Vector2 = Vector2.ZERO
var _to: Vector2 = Vector2.ZERO
var _pierce: bool = false
var _time: float = 0.0
var _painted: bool = false


## to: the ground point the bolt stops over, relative to this node.
## Example: fx.setup(target_feet - hero_feet, false)
func setup(to: Vector2, pierce: bool) -> void:
	var up := Vector2(0.0, -CHEST_PX)
	_pierce = pierce
	var heading: Vector2 = to.normalized()
	_from = up + heading * minf(MUZZLE_PX, to.length() * 0.5) \
			+ Vector2(-heading.y * BOW_SIDE_PX, heading.x * BOW_SIDE_PX * 0.5 - BOW_RAISE_PX)
	_to = to + up
	z_index = 2


## Seconds until it frees itself.
func lifetime() -> float:
	return _flight() + (PIERCE_FADE_SECONDS if _pierce else FADE_SECONDS)


func _flight() -> float:
	return PIERCE_FLIGHT_SECONDS if _pierce else FLIGHT_SECONDS


func _process(delta: float) -> void:
	if _time < _flight() and _time + delta >= _flight():
		_painted = PaintedVfx.play(get_parent(), &"Spark", position + _to, 44.0 if _pierce else 28.0,
				(PIERCE_COLOR if _pierce else STREAK_COLOR).lightened(0.3), 0.0, z_index) != null
	_time += delta
	if _time >= lifetime():
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var run: float = 1.0 if ReduceMotion.enabled() else clampf(_time / _flight(), 0.0, 1.0)
	var fade: float = 1.0 - clampf((_time - _flight()) / (lifetime() - _flight()), 0.0, 1.0)
	var heading: Vector2 = (_to - _from).normalized()
	var head: Vector2 = _from.lerp(_to, run)
	var color: Color = PIERCE_COLOR if _pierce else STREAK_COLOR
	var tail: Vector2 = _from if _pierce else head - heading * minf(TRAIL_PX, head.distance_to(_from))
	_draw_streak(tail, head, 13.0 if _pierce else 7.0, Color(color, 0.55 * fade))
	_draw_streak(tail, head, 5.0 if _pierce else 3.0, Color(BOLT_COLOR, 0.95 * fade))
	if run < 1.0:
		_draw_bolt(head, heading, color)
	elif not _painted:
		_draw_spark(1.0 - fade, fade, color)
	var flash: float = 1.0 - clampf(_time / 0.08, 0.0, 1.0)
	if flash > 0.0:
		draw_circle(_from, (16.0 if _pierce else 9.0) * flash, Color(color, 0.6))
		draw_circle(_from, (9.0 if _pierce else 5.0) * flash, BOLT_COLOR)


## A streak from nothing at `tail` to `width` at `head`.
func _draw_streak(tail: Vector2, head: Vector2, width: float, color: Color) -> void:
	if head.distance_squared_to(tail) < 4.0 or color.a <= 0.01:
		return
	var side: Vector2 = tail.direction_to(head).orthogonal() * width * 0.5
	draw_colored_polygon(PackedVector2Array([tail, head + side, head - side]), color)


func _draw_bolt(head: Vector2, heading: Vector2, color: Color) -> void:
	var size: float = 1.5 if _pierce else 1.0
	var side: Vector2 = heading.orthogonal() * 5.0 * size
	draw_line(head - heading * BOLT_PX * size, head, Color(0.25, 0.16, 0.1), 4.0 * size, true)
	draw_colored_polygon(PackedVector2Array(
			[head + heading * 11.0 * size, head + side, head - side]), color.lightened(0.4))


func _draw_spark(grown: float, fade: float, color: Color) -> void:
	for i: int in SPARK_RAYS:
		var ray := Vector2.from_angle(TAU * float(i) / SPARK_RAYS + 0.3)
		draw_line(_to + ray * (4.0 + 12.0 * grown), _to + ray * (12.0 + 20.0 * grown),
				Color(color.lightened(0.3), fade), 3.0 * fade + 0.5, true)

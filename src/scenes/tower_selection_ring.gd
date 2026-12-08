class_name TowerSelectionRing
extends Node2D

## Selected-tower highlight (2026-12-09): what the player sees under the tower
## picked by a click (the one the Sell / Target buttons act on). Added by
## TowerInstance.set_selected(true) at the tower's foot and freed by
## set_selected(false).
##   - A squashed gold ring on the ground around the tower's foot, over a soft
##     gold fill, springing in from 60 % size when the selection lands.
##   - Four bright corner ticks on the ring that turn slowly, so the selected
##     tower reads as "picked", not just "glowing", at the default zoom.
##   - A small gold chevron above the crown pointing down at the tower.
## Reduce Motion: no spring-in, the ticks hold still and the chevron doesn't bob.

const RING_RADIUS: float = 36.0
## Vertical squash so the ring lies flat on the tilted ground.
const RING_SQUASH: float = 0.5
const RING_WIDTH: float = 3.0
const TICK_COUNT: int = 4
## Each tick's length as a fraction of a full turn.
const TICK_SPAN: float = 0.08
const TICK_WIDTH: float = 5.0
## Tick rotation speed in turns per second.
const TICK_TURNS_PER_SECOND: float = 0.12
const SPRING_SECONDS: float = 0.22
const SPRING_FROM: float = 0.6
## The chevron floats this far above the crown.
const CHEVRON_RISE: float = 18.0
const CHEVRON_HALF_WIDTH: float = 9.0
const CHEVRON_BOB_PX: float = 3.0
const RING_COLOR: Color = Color(1.0, 0.84, 0.36)
const TICK_COLOR: Color = Color(1.0, 0.97, 0.82)
const OUTLINE_COLOR: Color = Color(0.16, 0.1, 0.02, 0.85)

## Height of the crown above the foot, in screen px (negative = up).
var crown_y: float = -64.0
var _age: float = 0.0
var _still: bool = false


func _ready() -> void:
	_still = ReduceMotion.enabled()
	if _still:
		_age = SPRING_SECONDS


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


## Ring scale for the spring-in: SPRING_FROM at 0 s, overshoots a little and
## settles at 1.0 by SPRING_SECONDS.
## Example: TowerSelectionRing.spring_scale(0.1)
static func spring_scale(age: float) -> float:
	var t: float = clampf(age / SPRING_SECONDS, 0.0, 1.0)
	var eased: float = 1.0 + 2.2 * pow(t - 1.0, 3.0) + 1.2 * pow(t - 1.0, 2.0)
	return lerpf(SPRING_FROM, 1.0, eased)


func _draw() -> void:
	var grow: float = spring_scale(_age)
	var radius: float = RING_RADIUS * grow
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, RING_SQUASH))
	draw_circle(Vector2.ZERO, radius, Color(RING_COLOR, 0.16))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, OUTLINE_COLOR, RING_WIDTH + 2.5, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, RING_COLOR, RING_WIDTH, true)
	var spin: float = 0.0 if _still else _age * TICK_TURNS_PER_SECOND * TAU
	for i: int in TICK_COUNT:
		var start: float = spin + TAU * float(i) / float(TICK_COUNT) - TICK_SPAN * PI
		var end: float = start + TICK_SPAN * TAU
		draw_arc(Vector2.ZERO, radius, start, end, 8, OUTLINE_COLOR, TICK_WIDTH + 2.5, true)
		draw_arc(Vector2.ZERO, radius, start, end, 8, TICK_COLOR, TICK_WIDTH, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var bob: float = 0.0 if _still else sin(_age * TAU * 0.8) * CHEVRON_BOB_PX
	var tip := Vector2(0.0, crown_y - CHEVRON_RISE + bob)
	var w: float = CHEVRON_HALF_WIDTH * grow
	var chevron := PackedVector2Array([tip + Vector2(-w, -w * 0.9), tip, tip + Vector2(w, -w * 0.9)])
	draw_polyline(chevron, OUTLINE_COLOR, 6.0, true)
	draw_polyline(chevron, RING_COLOR, 3.5, true)

class_name CompanionAbilityEffect
extends Node2D

## A companion used its ability: in the species' colour, a ground ring sweeps
## out to the reach while motes rise from it, or, for a single-target pounce,
## three claw marks rip across the victim. Frees itself.
## Reduce Motion: the ring shows at full size and fades, no motes.

const SECONDS: float = 0.7
const CLAW_SECONDS: float = 0.4
const GROUND_SQUASH: float = 0.6
const MOTES: int = 14
const MOTE_RISE_PX: float = 34.0
const CLAW_PX: float = 26.0
const CLAW_LIFT_PX: float = 16.0
const OUTLINE: Color = Color(0.07, 0.05, 0.09)

var _color: Color = Color.WHITE
var _radius: float = 0.0
var _time: float = 0.0
var _still: bool = false
var _painted: bool = false


## radius: the ability's reach in world units; 0 draws claw marks.
## Example: fx.setup(ability, 128.0)
func setup(ability: CompanionAbilityResource, radius: float) -> void:
	_color = ability.color
	_radius = radius
	_still = ReduceMotion.enabled()
	if radius > 0.0:
		_painted = PaintedVfx.play(self, &"Magic_Impact", Vector2.ZERO, radius * 0.75, _color) != null
	else:
		_painted = PaintedVfx.play(self, &"Spark", Vector2(0.0, -CLAW_LIFT_PX), CLAW_PX * 1.4, _color) != null


func _process(delta: float) -> void:
	_time += delta
	if _time >= (SECONDS if _radius > 0.0 else CLAW_SECONDS):
		queue_free()
	queue_redraw()


func _draw() -> void:
	if _radius <= 0.0:
		_draw_claws(clampf(_time / CLAW_SECONDS, 0.0, 1.0))
		return
	var k: float = clampf(_time / SECONDS, 0.0, 1.0)
	var out: float = 1.0 if _still else 1.0 - pow(1.0 - k, 3.0)
	var fade: float = 1.0 - k * k
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GROUND_SQUASH))
	draw_circle(Vector2.ZERO, _radius * out, Color(_color, 0.2 * fade))
	draw_arc(Vector2.ZERO, _radius * out, 0.0, TAU, 56, Color(OUTLINE, 0.45 * fade), 9.0, true)
	draw_arc(Vector2.ZERO, _radius * out, 0.0, TAU, 56, Color(_color, fade), 5.0, true)
	draw_arc(Vector2.ZERO, _radius * out * 0.7, 0.0, TAU, 48, Color(_color, 0.5 * fade), 2.5, true)
	draw_set_transform(Vector2.ZERO)
	if _still or _painted:
		return
	for i: int in MOTES:
		# Golden-angle spread: even cover without a random pattern per frame.
		var spot: Vector2 = Vector2.from_angle(float(i) * 2.39996) * _radius * out * sqrt((float(i) + 0.5) / MOTES)
		var at := Vector2(spot.x, spot.y * GROUND_SQUASH - MOTE_RISE_PX * k)
		draw_circle(at, 4.5 * fade + 1.0, Color(OUTLINE, 0.4 * fade))
		draw_circle(at, 4.5 * fade, _color.lerp(Color.WHITE, 0.35) * Color(1, 1, 1, fade))


func _draw_claws(k: float) -> void:
	var drawn: float = 1.0 if _still else minf(1.0, k * 3.5)
	var fade: float = 1.0 - k * k
	for i: int in range(-1, 2):
		var mid := Vector2(float(i) * 11.0, -CLAW_LIFT_PX)
		var from: Vector2 = mid + Vector2(CLAW_PX * 0.45, -CLAW_PX)
		var to: Vector2 = from.lerp(mid + Vector2(-CLAW_PX * 0.45, CLAW_PX * 0.8), drawn)
		draw_line(from, to, Color(OUTLINE, 0.7 * fade), 8.0, true)
		draw_line(from, to, _color.lerp(Color.WHITE, 0.5) * Color(1, 1, 1, fade), 4.0, true)

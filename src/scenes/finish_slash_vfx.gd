class_name FinishSlashVfx
extends Node2D

## The finishing blow of the Headsman's Axe (boss-blueprints spec 2026-12-27): a
## bright crescent cuts across the monster and a few red sparks fly along it.
## MissionScene places it on monster_finished; it frees itself.
## Example: var fx := FinishSlashVfx.new(); root.add_child(fx); fx.position = monster_position

const COLOR: Color = Color(1.0, 0.42, 0.34)
const LIFETIME: float = 0.34
const CUT_SECONDS: float = 0.1
const REACH: float = 46.0
const THICKNESS: float = 13.0
const POINTS: int = 14
const SPARKS: int = 6
const TILT: float = -0.6
## The monster's chest above its feet.
const RISE: float = 18.0

var _age: float = 0.0
var _painted: bool = false


func _ready() -> void:
	z_index = 3
	_painted = PaintedVfx.play(self, &"Slash", Vector2(0.0, -RISE), REACH, COLOR, TILT) != null


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
	queue_redraw()


func _draw() -> void:
	if _painted:
		return
	draw_set_transform(Vector2(0.0, -RISE), TILT)
	var cut: float = clampf(_age / CUT_SECONDS, 0.0, 1.0)
	var fade: float = 1.0 - clampf((_age - CUT_SECONDS) / (LIFETIME - CUT_SECONDS), 0.0, 1.0)
	_draw_crescent(cut, THICKNESS * fade, Color(COLOR, 0.8 * fade))
	_draw_crescent(cut, THICKNESS * 0.5 * fade, Color(1.0, 0.98, 0.92, fade))
	for i: int in SPARKS:
		var along: float = lerpf(-0.8, 0.8, float(i) / (SPARKS - 1)) * REACH
		var from := Vector2(along, -8.0 if i % 2 == 0 else 8.0)
		var fly: Vector2 = Vector2(along * 0.5, from.y * 3.0) * (1.0 - fade)
		draw_circle(from + fly, 2.6 * fade, Color(COLOR, fade))


## A thin moon from left to right, drawn up to `cut` of its length.
func _draw_crescent(cut: float, thickness: float, color: Color) -> void:
	if cut <= 0.05 or thickness <= 0.5:
		return
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i: int in POINTS + 1:
		var u: float = float(i) / POINTS * cut
		var bow: float = sin(PI * float(i) / POINTS)
		var middle := Vector2(lerpf(-REACH, REACH, u), -9.0 * sin(PI * u))
		upper.append(middle - Vector2(0.0, thickness * 0.5 * bow + 0.3))
		lower.append(middle + Vector2(0.0, thickness * 0.5 * bow + 0.3))
	lower.reverse()
	upper.append_array(lower)
	draw_colored_polygon(upper, color)

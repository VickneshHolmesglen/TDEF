class_name WaterSplash
extends Node2D

## Drops thrown up where something hits the water (2027-01-02): a shot, a bomb or
## the hero's roll. The ring on the surface is WadingRipples'. Frees itself.
## Reduce Motion: none at all (setup() frees it), the ring is enough.
## Example: var fx := WaterSplash.new(); root.add_child(fx); fx.global_position = at; fx.setup(20.0)

const SECONDS: float = 0.5
const DROPS: int = 9
const GRAVITY: float = 620.0
const WATER: Color = Color(0.86, 0.95, 1.0)
const EDGE: Color = Color(0.24, 0.45, 0.6)

## Per drop: velocity (x, y) and z = radius.
var _drops: Array[Vector3] = []
var _age: float = 0.0


## `reach`: how far the drops spread, in px.
func setup(reach: float) -> void:
	if ReduceMotion.enabled():
		queue_free()
		return
	z_index = 2
	for i: int in DROPS:
		var side: float = (float(i) + randf()) / float(DROPS) * 2.0 - 1.0
		_drops.append(Vector3(side * reach / SECONDS, -randf_range(0.55, 1.0) * GRAVITY * SECONDS * 0.5,
				randf_range(1.6, 3.2)))
	queue_redraw()


func get_drop_count() -> int:
	return _drops.size()


func _process(delta: float) -> void:
	_age += delta
	if _age >= SECONDS:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var fade: float = 1.0 - pow(_age / SECONDS, 3.0)
	for drop: Vector3 in _drops:
		var at := Vector2(drop.x * _age, drop.y * _age + 0.5 * GRAVITY * _age * _age)
		if at.y > 2.0:
			continue
		draw_circle(at, drop.z + 1.0, Color(EDGE, 0.7 * fade))
		draw_circle(at, drop.z, Color(WATER, fade))

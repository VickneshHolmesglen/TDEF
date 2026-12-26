class_name TowerQuakeEffect
extends Node2D

## The Ogre's Maul striking the ground (boss-blueprints spec 2026-12-27): cracks
## and stone chips at the tower's foot (SiegeSlamEffect) and a shockwave that runs
## out to the edge of the tower's range, so its reach shows. MissionScene places
## it at the tower's foot; it frees itself.
## Reduce Motion: the ring stands at full size and only fades.
## Example: var fx := TowerQuakeEffect.new(); root.add_child(fx); fx.position = foot; fx.setup(128.0)

const LIFETIME: float = 0.42
const RING_COLOR: Color = Color(0.93, 0.85, 0.68)
const RING_WIDTH: float = 13.0
const CRACK_SCALE: float = 1.7

var _radius: float = 0.0
var _age: float = 0.0
var _still: bool = false


## `radius`: the tower's range in world px.
func setup(radius: float) -> void:
	_radius = radius
	_still = ReduceMotion.enabled()
	var cracks := SiegeSlamEffect.new()
	cracks.scale = Vector2.ONE * CRACK_SCALE
	add_child(cracks)
	cracks.setup(Vector2.ZERO)


func _process(delta: float) -> void:
	_age += delta
	if _age >= SiegeSlamEffect.LIFETIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t: float = _age / LIFETIME
	if t >= 1.0:
		return
	var reach: float = 1.0 if _still else ease(t, 0.45)
	var alpha: float = 1.0 - t
	draw_circle(Vector2.ZERO, _radius * reach, Color(RING_COLOR, 0.12 * alpha))
	draw_arc(Vector2.ZERO, _radius * reach, 0.0, TAU, 64, Color(RING_COLOR, 0.75 * alpha), RING_WIDTH * alpha + 1.0, true)
	draw_arc(Vector2.ZERO, _radius * reach * 0.8, 0.0, TAU, 64, Color(RING_COLOR, 0.35 * alpha), RING_WIDTH * 0.5 * alpha + 0.5, true)

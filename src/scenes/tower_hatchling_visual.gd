class_name TowerHatchlingVisual
extends Node2D

## One hatchling of a Brood Nest (boss-blueprints spec 2026-12-27): a small amber
## skitterling that hops out of the nest and scurries to its prey, a glow under it
## so it can't be taken for an enemy. It only reads its TowerHatchling, which
## TowerSystem moves. MissionScene places it at the root's origin; it frees itself.
## Without Hd2dScenery it is a flat amber bug.
## Reduce Motion: no hop.
## Example: fx.setup(hatchling, 58.0, _terrain_lift, scenery)

const BODY: StringName = &"spore_skitterling"
const BODY_SIZE: float = 0.62
const AMBER: Color = Color(1.0, 0.72, 0.3)
const TINT: Color = Color(1.0, 0.58, 0.14, 0.78)
const DARK: Color = Color(0.42, 0.16, 0.24)
const HOP_SECONDS: float = 0.32
const HOP_PX: float = 26.0
const GLOW_RADIUS: float = 17.0

var _hatchling: TowerHatchling = null
var _perch: float = 0.0
var _lift_source: Callable
var _scenery: Hd2dScenery = null
var _model: UnitModel3D = null
var _last: Vector2 = Vector2.ZERO
var _age: float = 0.0


## `perch`: how high over the tower's foot the nest is (world units).
## `lift_source` returns how far the terrain raises a map point on screen.
func setup(hatchling: TowerHatchling, perch: float, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_hatchling = hatchling
	_perch = perch
	_lift_source = lift_source
	_scenery = scenery
	_last = hatchling.at
	if ReduceMotion.enabled():
		_age = HOP_SECONDS
	if _scenery != null:
		_model = UnitModel3D.new()
		_model.name = "TowerHatchlingModel"
		_scenery.get_dynamic_root().add_child(_model)
		_model.build(BODY, BODY_SIZE)
		_model.set_base_tint(TINT)


## The 3D body, or null without scenery.
func get_model() -> UnitModel3D:
	return _model


## The model lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null


func _process(delta: float) -> void:
	if _hatchling == null or _hatchling.gone:
		queue_free()
		return
	_age += delta
	var at: Vector2 = _hatchling.at
	if is_instance_valid(_model):
		_model.advance(_scenery.to_world(at, _scenery.ground_height(at) + _height()), at - _last, delta, _scenery.get_z_stretch())
	_last = at
	queue_redraw()


## How high over the ground it still is, on its hop out of the nest.
func _height() -> float:
	var t: float = clampf(_age / HOP_SECONDS, 0.0, 1.0)
	return _perch * (1.0 - t * t) + HOP_PX * sin(PI * t)


func _draw() -> void:
	if _hatchling == null:
		return
	var foot: Vector2 = _hatchling.at - Vector2(0.0, _lift_source.call(_hatchling.at) if _lift_source.is_valid() else 0.0)
	var landed: float = clampf(_age / HOP_SECONDS, 0.0, 1.0)
	draw_set_transform(foot, 0.0, Vector2(1.0, 0.6))
	draw_circle(Vector2.ZERO, GLOW_RADIUS, Color(AMBER, 0.22 * landed))
	draw_arc(Vector2.ZERO, GLOW_RADIUS, 0.0, TAU, 20, Color(AMBER, 0.8 * landed), 2.0, true)
	draw_set_transform(Vector2.ZERO)
	if _model == null:
		draw_circle(foot - Vector2(0.0, 6.0 + _height()), 8.0, DARK)
		draw_circle(foot - Vector2(0.0, 7.0 + _height()), 6.0, AMBER)

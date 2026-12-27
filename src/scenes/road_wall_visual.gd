class_name RoadWallVisual
extends Node2D

## The wall of a Warden's Wall (boss-blueprints spec 2026-12-27): it bursts out of
## the road, thrusts its spikes at the monsters on every blow, and sinks away
## again; one a boss broke through topples over instead. It only reads its
## RoadWall, which MonsterManager keeps. MissionScene places it at the root's
## origin; it frees itself.
## Without Hd2dScenery it is a flat bar across the road.
## Reduce Motion: it stands still between rising and sinking.
## Example: fx.setup(wall, _terrain_lift, scenery)

const MODEL_PATH: String = "res://assets/art/towers3d/road_wall.gltf"
const MODEL_SCALE: float = 64.0
const TALL_PX: float = 62.0  ## how deep it starts under the road
const RISE_SECONDS: float = 0.28
const SINK_SECONDS: float = 0.35
const THRUST_SECONDS: float = 0.26
const THRUST_PX: float = 15.0
const WOOD: Color = Color(0.42, 0.26, 0.15)
const IRON: Color = Color(0.2, 0.21, 0.25)

var _wall: RoadWall = null
var _lift_source: Callable
var _scenery: Hd2dScenery = null
var _model: Node3D = null
var _age: float = 0.0
var _seen_blows: int = 0
## Seconds left of the spikes' thrust, and since the wall came down (-1: stands).
var _thrust: float = 0.0
var _sinking: float = -1.0
var _still: bool = false


## `lift_source` returns how far the terrain raises a map point on screen.
func setup(wall: RoadWall, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_wall = wall
	_lift_source = lift_source
	_scenery = scenery
	_still = ReduceMotion.enabled()
	if _scenery != null:
		_model = (load(MODEL_PATH) as PackedScene).instantiate() as Node3D
		_model.name = "RoadWallModel"
		_scenery.get_dynamic_root().add_child(_model)
		for mesh: Node in _model.find_children("*", "VisualInstance3D", true, false):
			(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
		if _scenery.profile != null and _scenery.profile.art_style == "painted":
			TowerModel3D.repaint(_model)
	_burst(1.2)
	_pose()


## The 3D wall, or null without scenery.
func get_model() -> Node3D:
	return _model


## The model lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null


func _process(delta: float) -> void:
	if _wall == null or _sinking >= SINK_SECONDS:
		queue_free()
		return
	_age += delta
	_thrust = maxf(0.0, _thrust - delta)
	if _wall.blows != _seen_blows:
		_seen_blows = _wall.blows
		_thrust = THRUST_SECONDS
	if _sinking >= 0.0:
		_sinking += delta
	elif _wall.down:
		_sinking = 0.0
		if _wall.smashed:
			_burst(1.8)
	_pose()
	queue_redraw()


## How much of it is out of the ground, 0..1 (a little over as it shoots up).
func risen() -> float:
	if _sinking >= 0.0 and not _wall.smashed:
		var gone: float = clampf(_sinking / SINK_SECONDS, 0.0, 1.0)
		return 1.0 - gone * gone
	var t: float = clampf(_age / RISE_SECONDS, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * t * t * t + 1.7 * t * t


func _pose() -> void:
	if not is_instance_valid(_model):
		return
	var push: float = 0.0 if _still else sin(PI * _thrust / THRUST_SECONDS) * THRUST_PX
	var at: Vector2 = _wall.at - _wall.heading * push
	_model.position = _scenery.to_world(at, _scenery.ground_height(_wall.at) - TALL_PX * (1.0 - risen()))
	# The spikes are on its +Z side and point at whoever it was raised against.
	var turn := Basis(Vector3.UP, atan2(-_wall.heading.x, -_wall.heading.y))
	if _wall.smashed and _sinking >= 0.0:
		turn = turn * Basis(Vector3.RIGHT, -PI * 0.5 * minf(1.0, _sinking / SINK_SECONDS * 1.3))
	_model.basis = turn.scaled(Vector3.ONE * MODEL_SCALE)


func _burst(size: float) -> void:
	var fx := AttackBurstVfx.new()
	fx.name = "RoadWallDust"
	get_parent().add_child(fx)
	fx.position = _on_screen(_wall.at)
	fx.setup(AttackStyle.WALL, AttackBurstVfx.Kind.IMPACT, Color.WHITE, Vector2.UP)
	fx.scale = Vector2.ONE * size


## Flat map point -> where the terrain draws it.
func _on_screen(p: Vector2) -> Vector2:
	return p - Vector2(0.0, _lift_source.call(p) if _lift_source.is_valid() else 0.0)


func _draw() -> void:
	if _wall == null or _model != null:
		return
	var side: Vector2 = _wall.heading.orthogonal() * RoadWall.HALF_WIDTH_PX
	var middle: Vector2 = _on_screen(_wall.at)
	var shown: float = clampf(risen(), 0.0, 1.0)
	draw_line(middle - side, middle + side, Color(IRON, shown), 18.0)
	draw_line(middle - side * 0.92, middle + side * 0.92, Color(WOOD, shown), 10.0)

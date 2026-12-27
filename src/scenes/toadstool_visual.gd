class_name ToadstoolVisual
extends Node2D

## A toadstool of a Sporecap (boss-blueprints spec 2026-12-27): it pops up where an
## infected monster fell, breathes on its glowing patch, and bursts into a cloud
## of spores; one that withers just shrinks. It only reads its Toadstool, which
## TowerSystem keeps. MissionScene places it at the root's origin; it frees itself.
## Without Hd2dScenery it is a flat cap.
## Reduce Motion: it doesn't breathe, and the cloud only fades.
## Example: fx.setup(toadstool, _terrain_lift, scenery)

const MODEL_PATH: String = "res://assets/art/towers3d/toadstool.gltf"
const MODEL_SCALE: float = 40.0
const SPORE: Color = Color(0.8, 0.98, 0.4)
const SPORE_DARK: Color = Color(0.32, 0.42, 0.12)
const CAP: Color = Color(0.8, 0.36, 0.18)
const PATCH_RADIUS: float = 25.0
const CLOUD_SECONDS: float = 0.75
const WITHER_SECONDS: float = 0.3
const PUFFS: int = 11

var _toadstool: Toadstool = null
var _reach: float = 0.0
var _lift_source: Callable
var _scenery: Hd2dScenery = null
var _model: Node3D = null
var _breath: float = 0.0
## Seconds since it burst or withered, -1 while it stands.
var _ending: float = -1.0
var _still: bool = false


## `reach`: how far its burst hits (px). `lift_source` returns how far the terrain
## raises a map point on screen.
func setup(toadstool: Toadstool, reach: float, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_toadstool = toadstool
	_reach = reach
	_lift_source = lift_source
	_scenery = scenery
	_still = ReduceMotion.enabled()
	_breath = randf() * TAU
	if _scenery != null:
		_model = (load(MODEL_PATH) as PackedScene).instantiate() as Node3D
		_model.name = "ToadstoolModel"
		_scenery.get_dynamic_root().add_child(_model)
		for mesh: Node in _model.find_children("*", "VisualInstance3D", true, false):
			(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
		if _scenery.profile != null and _scenery.profile.art_style == "painted":
			TowerModel3D.repaint(_model)
	_pose()


## The 3D toadstool, or null without scenery and once it burst.
func get_model() -> Node3D:
	return _model


## The model lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	_drop_model()


func _process(delta: float) -> void:
	if _toadstool == null or _ending >= (CLOUD_SECONDS if _toadstool.burst else WITHER_SECONDS):
		queue_free()
		return
	_breath += delta * 3.2
	if _ending >= 0.0:
		_ending += delta
	elif _toadstool.gone:
		_ending = 0.0
		if _toadstool.burst:
			_drop_model()
			z_index = 3  # the cloud hangs over the monsters
	_pose()
	queue_redraw()


## Its size, 0..1 (a little over as it pops up).
func grown() -> float:
	if _ending >= 0.0:
		return clampf(1.0 - _ending / WITHER_SECONDS, 0.0, 1.0)
	var t: float = clampf(_toadstool.age / Toadstool.GROW_SECONDS, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * t * t * t + 1.7 * t * t


func _pose() -> void:
	if not is_instance_valid(_model):
		return
	_model.position = _scenery.to_world(_toadstool.at, _scenery.ground_height(_toadstool.at))
	var swell: float = 0.0 if _still else sin(_breath) * 0.06
	var size: float = MODEL_SCALE * maxf(grown(), 0.02)
	_model.scale = Vector3(size * (1.0 + swell), size * (1.0 - swell), size * (1.0 + swell))


func _drop_model() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null


func _draw() -> void:
	if _toadstool == null:
		return
	var at: Vector2 = _toadstool.at - Vector2(0.0, _lift_source.call(_toadstool.at) if _lift_source.is_valid() else 0.0)
	if _toadstool.burst:
		_draw_cloud(at)
		return
	var shown: float = clampf(grown(), 0.0, 1.0)
	var glow: float = 0.5 if _still else 0.5 + 0.2 * sin(_breath)
	draw_set_transform(at, 0.0, Vector2(1.0, 0.62))
	draw_circle(Vector2.ZERO, PATCH_RADIUS * shown, Color(SPORE_DARK, 0.45))
	draw_arc(Vector2.ZERO, PATCH_RADIUS * shown, 0.0, TAU, 28, Color(SPORE, glow + 0.2), 2.5, true)
	draw_set_transform(Vector2.ZERO)
	if _model == null:
		draw_line(at, at - Vector2(0.0, 14.0 * shown), Color(0.92, 0.86, 0.66), 7.0)
		draw_circle(at - Vector2(0.0, 18.0 * shown), 13.0 * shown, CAP)


func _draw_cloud(at: Vector2) -> void:
	var t: float = clampf(_ending / CLOUD_SECONDS, 0.0, 1.0)
	var spread: float = 1.0 if _still else 1.0 - pow(1.0 - t, 3.0)
	var fade: float = 1.0 - t * t
	draw_set_transform(at, 0.0, Vector2(1.0, 0.62))
	draw_circle(Vector2.ZERO, _reach * spread, Color(SPORE, 0.16 * fade))
	draw_arc(Vector2.ZERO, _reach * spread, 0.0, TAU, 40, Color(SPORE, 0.9 * fade), 4.0 * fade + 1.0, true)
	draw_set_transform(Vector2.ZERO)
	for i: int in PUFFS:
		var out: Vector2 = Vector2.from_angle(i * 2.4) * _reach * sqrt((i + 0.5) / PUFFS) * 0.85 * spread
		var puff: Vector2 = at + Vector2(out.x, out.y * 0.62 - 16.0 - 22.0 * spread * (1.0 - float(i) / PUFFS))
		var size: float = (9.0 + 5.0 * (i % 3)) * (0.6 + 0.7 * spread)
		draw_circle(puff, size, Color(SPORE_DARK.lerp(SPORE, 0.45), 0.42 * fade))
		draw_circle(puff - Vector2(2.0, 3.0), size * 0.6, Color(SPORE, 0.55 * fade))
	for i: int in PUFFS:
		var fleck: Vector2 = Vector2.from_angle(i * 1.7 + 0.4) * _reach * spread * (0.5 + 0.05 * (i % 9))
		draw_circle(at + Vector2(fleck.x, fleck.y * 0.62 - 24.0 * spread), 2.4 * fade + 0.4, Color(1.0, 1.0, 0.8, fade))

class_name TowerMothVisual
extends Node2D

## The ember moth of an Emberwing Roost (boss-blueprints spec 2026-12-27): it
## sits on its perch fanning its wings, flies after monsters just over their heads
## with a trail of embers behind it, and flies home. It only reads its TowerMoth,
## which TowerSystem moves. MissionScene places it at the root's origin; it frees
## itself once the moth is gone.
## Without Hd2dScenery the moth is drawn flat.
## Reduce Motion: slow wings and no trail.
## Example: fx.setup(moth, 70.0, _terrain_lift, scenery)

const MODEL_PATH: String = "res://assets/art/towers3d/ember_moth.gltf"
const MODEL_SCALE: float = 1.25
const GLOW: Color = Color(1.0, 0.56, 0.16)
const HOT: Color = Color(1.0, 0.92, 0.6)
const DARK: Color = Color(0.5, 0.1, 0.07)
## How high it flies over the road, and after a flyer (world units).
const HUNT_HEIGHT: float = 50.0
const FLYER_HEIGHT: float = 62.0
## It climbs and sinks between its perch and the road over this distance (px).
const CLIMB_PX: float = 90.0
const FLAP_HZ: float = 6.0
const PERCHED_HZ: float = 0.5
const TURN_SPEED: float = 14.0
const TRAIL_SECONDS: float = 0.5
const TRAIL_GAP_PX: float = 7.0
const HATCH_SECONDS: float = 0.45

var _moth: TowerMoth = null
var _perch: float = 0.0
var _lift_source: Callable
var _scenery: Hd2dScenery = null
var _model: Node3D = null
var _wings: Array[Node3D] = []
var _yaw: float = 0.0
var _height: float = 0.0
var _flap: float = 0.0
var _age: float = 0.0
var _last: Vector2 = Vector2.ZERO
var _still: bool = false
## Embers behind it: {"at": Vector2 (screen), "age": float, "size": float}
var _embers: Array[Dictionary] = []


## `perch`: how high over the tower's foot it sits (world units).
## `lift_source` returns how far the terrain raises a map point on screen.
func setup(moth: TowerMoth, perch: float, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_moth = moth
	_perch = perch
	_height = perch
	_lift_source = lift_source
	_scenery = scenery
	_last = moth.at
	_still = ReduceMotion.enabled()
	z_index = 4
	if _scenery != null:
		_model = (load(MODEL_PATH) as PackedScene).instantiate() as Node3D
		_model.name = "TowerMothModel"
		_scenery.get_dynamic_root().add_child(_model)
		for mesh: Node in _model.find_children("*", "VisualInstance3D", true, false):
			(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
		if _scenery.profile != null and _scenery.profile.art_style == "painted":
			TowerModel3D.repaint(_model)
		for wing: String in ["WingL", "WingR"]:
			_wings.append(_model.find_child(wing, true, false) as Node3D)
	_pose(0.0)


## The 3D moth, or null without scenery.
func get_model() -> Node3D:
	return _model


## The model lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null


func _process(delta: float) -> void:
	if _moth == null or _moth.gone:
		queue_free()
		return
	_age += delta
	_pose(delta)
	for i: int in range(_embers.size() - 1, -1, -1):
		_embers[i]["age"] += delta
		if _embers[i]["age"] >= TRAIL_SECONDS:
			_embers.remove_at(i)
	queue_redraw()


func _pose(delta: float) -> void:
	var home: bool = _moth.is_home()
	var moved: Vector2 = _moth.at - _last
	var hunt_height: float = FLYER_HEIGHT if _moth.hunts_flyer else HUNT_HEIGHT
	var wanted: float = lerpf(_perch, hunt_height, smoothstep(0.0, CLIMB_PX, _moth.at.distance_to(_moth.roost)))
	_height = lerpf(_height, wanted, minf(1.0, 10.0 * delta))
	if home:
		_yaw = lerp_angle(_yaw, 0.0, minf(1.0, 5.0 * delta))
	elif moved.length() > 0.2:
		var stretch: float = _scenery.get_z_stretch() if _scenery != null else 1.0
		_yaw = lerp_angle(_yaw, atan2(moved.x, moved.y * stretch), minf(1.0, TURN_SPEED * delta))
		if not _still and _last.distance_to(_moth.at) > 0.0:
			_shed(moved)
	_last = _moth.at
	_flap = fposmod(_flap + TAU * (PERCHED_HZ if home or _still else FLAP_HZ) * delta, TAU)
	if not is_instance_valid(_model):
		return
	_model.position = _scenery.to_world(_moth.at, _scenery.ground_height(_moth.at) + _height)
	var size: float = TowerModel3D.PX_PER_UNIT * MODEL_SCALE * (1.0 if _still else ease(clampf(_age / HATCH_SECONDS, 0.02, 1.0), 0.4))
	_model.basis = Basis(Vector3.UP, _yaw).scaled(Vector3.ONE * size)
	var beat: float = 0.35 + 0.3 * sin(_flap) if home or _still else 0.15 + 0.75 * sin(_flap)
	for i: int in _wings.size():
		if _wings[i] != null:
			_wings[i].rotation.z = beat * (-1.0 if i == 0 else 1.0)


func _shed(moved: Vector2) -> void:
	var here: Vector2 = _on_screen()
	if not _embers.is_empty() and (_embers[-1]["at"] as Vector2).distance_to(here) < TRAIL_GAP_PX:
		return
	_embers.append({"at": here - moved.normalized() * 6.0 + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0)),
			"age": 0.0, "size": randf_range(4.0, 7.0)})


## Where the moth is drawn on the map.
func _on_screen() -> Vector2:
	var up: float = cos(deg_to_rad(_scenery.profile.camera_pitch_deg)) if _scenery != null and _scenery.profile != null else 1.0
	return _moth.at - Vector2(0.0, _height * up + (_lift_source.call(_moth.at) if _lift_source.is_valid() else 0.0))


func _draw() -> void:
	for ember: Dictionary in _embers:
		var t: float = ember["age"] / TRAIL_SECONDS
		var at: Vector2 = ember["at"] - Vector2(0.0, 8.0 * t)
		draw_circle(at, ember["size"] * (1.7 - t), Color(GLOW, 0.3 * (1.0 - t)))
		draw_circle(at, ember["size"] * (1.0 - t), Color(HOT.lerp(GLOW, t), 0.95 * (1.0 - t)))
	if _moth != null and _model == null:
		var middle: Vector2 = _on_screen()
		var spread: float = 13.0 * (0.7 + 0.3 * cos(_flap))
		for side: float in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([middle, middle + Vector2(side * spread, -9.0),
					middle + Vector2(side * spread * 0.9, 7.0)]), GLOW)
		draw_circle(middle, 4.0, DARK)

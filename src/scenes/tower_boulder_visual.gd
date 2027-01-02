class_name TowerBoulderVisual
extends Node2D

## The stone came down on the lane at `at` (map position).
signal landed(at: Vector2)

## The stone of a Rockslide Ramp (boss-blueprints spec 2026-12-27): it flies off
## the tower, lands on the road and rolls back along it, throwing up dust, and
## breaks up at the end. It only reads its TowerBoulder, which TowerSystem moves.
## MissionScene places it at the root's origin; it frees itself.
## Without Hd2dScenery the stone is a flat grey ball.
## Reduce Motion: no dust.
## Example: fx.setup(boulder, tower_position, 80.0, _terrain_lift, scenery)

const RADIUS_PX: float = 23.0
const ARC_PX: float = 46.0
const DUST_GAP_PX: float = 16.0
const DUST_SECONDS: float = 0.5

var _boulder: TowerBoulder = null
## The tower's foot on the map, and how high over it the stone leaves (px).
var _foot: Vector2 = Vector2.ZERO
var _drop: float = 0.0
var _lift_source: Callable
var _scenery: Hd2dScenery = null
var _model: Node3D = null
## Unscaled turn of the model so far.
var _turn: Basis = Basis.IDENTITY
var _at: Vector2 = Vector2.ZERO
var _since_dust: float = 0.0
var _landed: bool = false
## Puffs: {"at": Vector2 (screen), "age": float, "size": float}
var _puffs: Array[Dictionary] = []


## `foot`: the tower's spot on the map; the stone leaves `drop` px above it.
## `lift_source` returns how far the terrain raises a map point on screen.
func setup(boulder: TowerBoulder, foot: Vector2, drop: float, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_boulder = boulder
	_foot = foot
	_drop = drop
	_lift_source = lift_source
	_scenery = scenery
	_at = boulder.position()
	z_index = 1
	if _scenery != null:
		_model = (load(RollingBoulderVisual.MODEL_PATH) as PackedScene).instantiate() as Node3D
		_model.name = "TowerBoulderModel"
		_scenery.get_dynamic_root().add_child(_model)
		for mesh: Node in _model.find_children("*", "VisualInstance3D", true, false):
			(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
		if _scenery.profile != null and _scenery.profile.art_style == "painted":
			TowerModel3D.repaint(_model)
	_pose()


## The 3D stone, or null without scenery and after it broke up.
func get_model() -> Node3D:
	return _model


## The model lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	_drop_model()


func _process(delta: float) -> void:
	for i: int in range(_puffs.size() - 1, -1, -1):
		_puffs[i]["age"] += delta
		if _puffs[i]["age"] >= DUST_SECONDS:
			_puffs.remove_at(i)
	queue_redraw()
	if _boulder == null:
		if _puffs.is_empty():
			queue_free()
		return
	if not _landed and _boulder.age >= TowerBoulder.AIR_SECONDS:
		_landed = true
		landed.emit(_boulder.position())
		_burst(0.8)
	var now: Vector2 = _boulder.position()
	var moved: Vector2 = now - _at
	_at = now
	if moved != Vector2.ZERO:
		# Rolling along +Z turns the top toward +Z, a positive turn about +X.
		var way: Vector2 = moved.normalized()
		_turn = Basis(Vector3(way.y, 0.0, -way.x), moved.length() / RADIUS_PX) * _turn
		_since_dust += moved.length()
		if _since_dust >= DUST_GAP_PX and not ReduceMotion.enabled():
			_since_dust = 0.0
			_puffs.append({"at": _on_screen(_at - way * 14.0 + way.orthogonal() * randf_range(-12.0, 12.0)),
					"age": 0.0, "size": randf_range(7.0, 12.0)})
	if _boulder.is_done():
		_burst(1.0)
		_drop_model()
		_boulder = null
		return
	_pose()


## Share of the flight still to go: 1 at the tower, 0 once it landed.
func _air() -> float:
	return clampf(1.0 - _boulder.age / TowerBoulder.AIR_SECONDS, 0.0, 1.0)


## The map point under it.
func _under() -> Vector2:
	return _at.lerp(_foot, _air())


## How high over the ground its middle is, in screen px.
func _height() -> float:
	return lerpf(RADIUS_PX * 0.86, _drop, _air()) + sin(PI * _air()) * ARC_PX


func _pose() -> void:
	if not is_instance_valid(_model):
		return
	_model.position = _scenery.to_world(_under(), _scenery.ground_height(_under()) + _height())
	_model.basis = _turn.scaled(Vector3.ONE * RADIUS_PX)


func _drop_model() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null


func _burst(size: float) -> void:
	var fx := AttackBurstVfx.new()
	fx.name = "BoulderBurst"
	get_parent().add_child(fx)
	fx.position = _on_screen(_at)
	fx.setup(AttackStyle.ROLL, AttackBurstVfx.Kind.IMPACT, Color.WHITE, Vector2.UP)
	fx.scale = Vector2.ONE * size


## Flat map point -> where the terrain draws it.
func _on_screen(p: Vector2) -> Vector2:
	return p - Vector2(0.0, _lift_source.call(p) if _lift_source.is_valid() else 0.0)


func _draw() -> void:
	for puff: Dictionary in _puffs:
		var age: float = puff["age"] / DUST_SECONDS
		draw_circle(puff["at"] - Vector2(0.0, 10.0 * age), puff["size"] * (0.6 + 0.9 * age),
				Color(RollingBoulderVisual.DUST, 0.5 * (1.0 - age)))
	if _boulder != null and _model == null:
		var middle: Vector2 = _on_screen(_under()) - Vector2(0.0, _height())
		draw_circle(middle, RADIUS_PX, RollingBoulderVisual.ROCK)
		draw_arc(middle, RADIUS_PX, 0.0, TAU, 24, RollingBoulderVisual.ROCK_DARK, 2.5, true)

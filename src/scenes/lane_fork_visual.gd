class_name LaneForkVisual
extends Node2D

## The forked lane on the map (lane-switch spec 2026-12-25): a signpost beside
## the fork whose arrow points down the open lane, a barrier of stakes across
## the closed one, and brambles on the lanes that rested.
## MissionScene creates one on GEventBus.lane_fork_placed.
##
## The models lie in Hd2dScenery; the key hint (a countdown while the switch
## is not ready) is a label here. Without scenery everything is a flat shape.
## Reduce Motion: things change place at once.
##
## Example:
##   fork.setup(GGrid, lane_switch.get_cooldown_left, _terrain_lift, scenery)
##   fork.show_open(1)

const SIGNPOST_PATH: String = "res://assets/art/props3d/lane_signpost.gltf"
const BARRIER_PATH: String = "res://assets/art/props3d/lane_barrier.gltf"
const BRAMBLE_PATH: String = "res://assets/art/props3d/lane_bramble.gltf"
## The models are one unit wide; world px per unit.
const SIGNPOST_PX: float = 74.0
const BARRIER_PX: float = 60.0
const BRAMBLE_PX: float = 58.0
## Signpost beside the lane, barrier into its lane, both in cells.
const SIGNPOST_OFFSET: float = 0.6
const BARRIER_OFFSET: float = 0.8
const SWITCH_SECONDS: float = 0.45
const GROW_SECONDS: float = 0.6
const NOTE_RISE: float = 92.0
const HINT_DROP: float = 8.0
const SIDES: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const BRAMBLE_COLOR: Color = Color(0.27, 0.42, 0.16)
const WOOD_COLOR: Color = Color(0.42, 0.27, 0.15)
const ARROW_COLOR: Color = Color(0.86, 0.24, 0.18)

var _grid: Grid = null
var _scenery: Hd2dScenery = null
var _lift: Callable
var _cooldown: Callable
var _still: bool = false
var _signpost_at: Vector2 = Vector2.ZERO
var _signpost: Node3D = null
var _barrier: Node3D = null
var _brambles: Array[Node3D] = []
var _overgrown: Array[Vector2i] = []
var _open: int = 0
var _hint: Label = null


## Raises the signpost and the barrier of `grid`'s fork. `cooldown_source`
## returns the seconds until the switch is ready; `lift_source` tells how far
## the terrain raises a point on screen.
func setup(grid: Grid, cooldown_source: Callable, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_grid = grid
	_cooldown = cooldown_source
	_lift = lift_source
	_scenery = scenery
	_still = ReduceMotion.enabled()
	z_index = 1
	_signpost_at = _grid.cell_to_world(_grid.get_fork_cell()) \
			+ Vector2(_free_side()) * SIGNPOST_OFFSET * _grid.get_cell_size()
	if _scenery != null:
		_signpost = _add_model(SIGNPOST_PATH, _signpost_at, SIGNPOST_PX)
		_barrier = _add_model(BARRIER_PATH, _barrier_spot(), BARRIER_PX)
	_build_hint()
	_open = _grid.get_open_lane()
	_place(1.0, _arrow_yaw())


## The arrow swings to lane `index` and the barrier moves to the other one.
func show_open(index: int) -> void:
	var from_yaw: float = _signpost.rotation.y if is_instance_valid(_signpost) else 0.0
	_open = index
	if _still or _scenery == null:
		_place(1.0, _arrow_yaw())
		return
	var tween: Tween = create_tween()
	tween.tween_method(_place.bind(from_yaw + angle_difference(from_yaw, _arrow_yaw()), from_yaw), 0.0, 1.0, SWITCH_SECONDS)


## Shows brambles on `cells` and nowhere else.
func show_brambles(cells: Array[Vector2i]) -> void:
	_overgrown = cells.duplicate()
	for model: Node3D in _brambles:
		if is_instance_valid(model):
			model.queue_free()
	_brambles.clear()
	queue_redraw()
	if _scenery == null:
		return
	for cell: Vector2i in cells:
		var model: Node3D = _add_model(BRAMBLE_PATH, _grid.cell_to_world(cell), BRAMBLE_PX)
		model.rotation.y = float(hash(cell) % 360) * PI / 180.0
		_brambles.append(model)
		if not _still:
			model.scale = Vector3.ONE * BRAMBLE_PX * 0.05
			model.create_tween().tween_property(model, "scale", Vector3.ONE * BRAMBLE_PX, GROW_SECONDS) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Where a note over the signpost starts.
func get_note_spot() -> Vector2:
	return _on_screen(_signpost_at) - Vector2(0.0, NOTE_RISE)


## The text under the signpost now (tests).
func get_hint_text() -> String:
	return _hint.text


## The models live under Hd2dScenery, so they have to go with this node.
func _exit_tree() -> void:
	var models: Array[Node3D] = _brambles.duplicate()
	models.append_array([_signpost, _barrier])
	for model: Node3D in models:
		if is_instance_valid(model):
			model.queue_free()


func _process(_delta: float) -> void:
	var left: int = ceili(_cooldown.call())
	var text: String = tr("OVERCHARGE_NOTE_COOLING") % left if left > 0 else tr("LANE_SWITCH_HINT")
	if text == _hint.text:
		return
	_hint.text = text
	_hint.modulate.a = 0.75 if left > 0 else 1.0
	_hint.size = _hint.get_minimum_size()
	_hint.position = _on_screen(_signpost_at) + Vector2(-_hint.size.x * 0.5, HINT_DROP)


## Pose `done` (0..1) of the way through a switch.
func _place(done: float, to_yaw: float, from_yaw: float = 0.0) -> void:
	queue_redraw()
	if not is_instance_valid(_signpost):
		return
	_signpost.rotation.y = lerpf(from_yaw, to_yaw, ease(done, -2.0))
	# The barrier drops into its new place out of the air.
	var spot: Vector2 = _barrier_spot()
	var drop: float = (1.0 - done * done) * BARRIER_PX
	_barrier.position = _scenery.to_world(spot, _scenery.ground_height(spot) + drop)
	_barrier.rotation.y = _yaw_of(_way(1 - _open))


## The direction in which lane `index` leaves the fork.
func _way(index: int) -> Vector2:
	return Vector2(_grid.get_fork_lane(index)[0] - _grid.get_fork_cell())


func _barrier_spot() -> Vector2:
	return _grid.cell_to_world(_grid.get_fork_cell()) + _way(1 - _open) * BARRIER_OFFSET * _grid.get_cell_size()


## The one side of the fork cell without a lane.
func _free_side() -> Vector2i:
	for side: Vector2i in SIDES:
		if _grid.get_cell_type(_grid.get_fork_cell() + side) in [Grid.CellType.PLACEABLE, Grid.CellType.BLOCKED]:
			return side
	return Vector2i.UP


func _arrow_yaw() -> float:
	return _yaw_of(_way(_open))


## Turn about the 3D up axis that points a model's +X along 2D `direction`.
static func _yaw_of(direction: Vector2) -> float:
	return -direction.angle()


func _on_screen(point: Vector2) -> Vector2:
	return point - Vector2(0.0, _lift.call(point) if _lift.is_valid() else 0.0)


func _add_model(path: String, at: Vector2, px: float) -> Node3D:
	var model := (load(path) as PackedScene).instantiate() as Node3D
	_scenery.get_dynamic_root().add_child(model)
	for mesh: Node in model.find_children("*", "VisualInstance3D", true, false):
		(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
	if _scenery.profile != null and _scenery.profile.art_style == "painted":
		TowerModel3D.repaint(model)
	model.position = _scenery.to_world(at, _scenery.ground_height(at))
	model.scale = Vector3.ONE * px
	return model


func _build_hint() -> void:
	_hint = Label.new()
	_hint.name = "LaneSwitchHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_color", TowerHealthBar.HINT_COLOR)
	_hint.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02, 0.95))
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.z_index = 5
	add_child(_hint)


## Flat shapes for missions without scenery.
func _draw() -> void:
	if _scenery != null or _grid == null:
		return
	var cell: float = _grid.get_cell_size()
	for at: Vector2i in _overgrown:
		for i: int in 4:
			draw_circle(_grid.cell_to_world(at) + Vector2.from_angle(TAU * i / 4.0 + 0.4) * cell * 0.25, cell * 0.12, BRAMBLE_COLOR)
	var across: Vector2 = _way(1 - _open).orthogonal() * cell * 0.45
	draw_line(_barrier_spot() - across, _barrier_spot() + across, WOOD_COLOR, 9.0)
	var tip: Vector2 = _signpost_at + _way(_open) * 26.0
	draw_line(_signpost_at, tip, ARROW_COLOR, 7.0)
	draw_circle(tip, 8.0, ARROW_COLOR)
	draw_circle(_signpost_at, 7.0, WOOD_COLOR)

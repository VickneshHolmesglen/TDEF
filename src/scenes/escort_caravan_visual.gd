class_name EscortCaravanVisual
extends Node2D

## The caravan of an escort mission (escort-mission spec 2026-12-25): a covered
## wagon drawn by an Aurora Stag, and the dotted way to its next camp.
##   1. It follows EscortCaravan every frame: the stag walks ahead on the lane,
##      the wagon points at it and its wheels turn with the distance.
##   2. show_strength(): a blow jolts it and splinters fly; the bar over it shows
##      how much it can still take. With the hero beside it the key hint shows.
##   3. wreck(): it topples in a burst of splinters and the stag runs off.
## The models live in Hd2dScenery; way, bar and splinters are drawn here.
## Without scenery wagon and stag are flat shapes. Reduce Motion: no jolt,
## fewer splinters.
##
## Example:
##   visual.setup(escort_caravan, _terrain_lift, scenery)

const WAGON_PATH: String = "res://assets/art/props3d/caravan.gltf"
const STAG_ID: StringName = &"aurora_stag"
const STAG_SIZE: float = 0.95
## The wagon model is about one unit long; world px per unit, wheel radius in units.
const WAGON_PX: float = 66.0
const WHEEL_RADIUS: float = 0.19
## The stag walks this far ahead of the wagon's middle.
const STAG_AHEAD_PX: float = 62.0
const JOLT_SECONDS: float = 0.22
const TOPPLE_SECONDS: float = 0.45
const TOPPLE_DEGREES: float = 78.0
const FLEE_SECONDS: float = 1.3
const FLEE_PX_PER_S: float = 260.0
const FLEE_SWERVE: float = 0.6
const CHIP_SECONDS: float = 0.8
const GRAVITY: float = 620.0
const BAR_RISE: float = 74.0
const DOT_SPACING: float = 18.0
const WAY_COLOR: Color = Color(1.0, 0.87, 0.5, 0.9)
const WAY_DARK: Color = Color(0.2, 0.11, 0.04, 0.85)
const FLAG_COLOR: Color = Color(0.82, 0.2, 0.15)
const WOOD: Color = Color(0.55, 0.36, 0.2)
const WOOD_DARK: Color = Color(0.22, 0.13, 0.07)

var _caravan: EscortCaravan = null
var _lift_source: Callable
var _scenery: Hd2dScenery = null
var _wagon: Node3D = null
var _wheels: Array[Node3D] = []
var _stag: UnitModel3D = null
var _bar: TowerHealthBar = null
var _still: bool = false
var _wrecked: bool = false
var _at: Vector2 = Vector2.ZERO
var _stag_at: Vector2 = Vector2.ZERO
var _jolt: float = 0.0
var _wreck_time: float = 0.0
## Which way the stag runs off.
var _flee: Vector2 = Vector2.ZERO
## Splinters: {"at", "velocity": Vector2, "ground", "size", "spin", "age": float}
var _chips: Array[Dictionary] = []


## Puts the wagon where `caravan` stands. `lift_source` tells how far the
## terrain raises a point on screen.
func setup(caravan: EscortCaravan, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_caravan = caravan
	_lift_source = lift_source
	_scenery = scenery
	_still = ReduceMotion.enabled()
	z_index = 1
	_at = caravan.get_position()
	_stag_at = caravan.get_point_ahead(STAG_AHEAD_PX)
	if _scenery != null:
		_build_models()
	_place(0.0, 0.0)


## The caravan has `strength` of `max_strength` left; `change` < 0 is a blow.
func show_strength(strength: int, max_strength: int, change: int) -> void:
	if not is_instance_valid(_bar):
		if strength >= max_strength:
			return
		_bar = TowerHealthBar.new()
		add_child(_bar)
		_bar.position.y = -BAR_RISE
	_bar.set_health(strength, max_strength)
	if change < 0:
		_jolt = 0.0 if _still else JOLT_SECONDS
		_scatter(2 if _still else 5, 0.6)


## Shows or hides the repair key hint under the wagon.
func show_hint(shown: bool) -> void:
	if is_instance_valid(_bar):
		_bar.show_hint(shown)


## The wagon topples and the stag runs back to the gate.
func wreck() -> void:
	_wrecked = true
	if is_instance_valid(_bar):
		_bar.queue_free()
	_flee = (_at - _stag_at).normalized().rotated(FLEE_SWERVE)  # back past the wagon
	_scatter(8 if _still else 26, 1.0)


## The 3D wagon, or null without scenery.
func get_wagon() -> Node3D:
	return _wagon


## The models live under Hd2dScenery, so they have to go with this node.
func _exit_tree() -> void:
	for model: Node3D in [_wagon, _stag]:
		if is_instance_valid(model):
			model.queue_free()


func _build_models() -> void:
	_wagon = (load(WAGON_PATH) as PackedScene).instantiate() as Node3D
	_scenery.get_dynamic_root().add_child(_wagon)
	for mesh: Node in _wagon.find_children("*", "VisualInstance3D", true, false):
		(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
	for wheel: Node in _wagon.find_children("wheel_*", "Node3D", true, false):
		_wheels.append(wheel as Node3D)
	if _scenery.profile != null and _scenery.profile.art_style == "painted":
		TowerModel3D.repaint(_wagon)
	_wagon.scale = Vector3.ONE * WAGON_PX
	if UnitModel3D.has_model(STAG_ID):
		_stag = UnitModel3D.new()
		_stag.name = "CaravanStag"
		_scenery.get_dynamic_root().add_child(_stag)
		_stag.build(STAG_ID, STAG_SIZE)


func _process(delta: float) -> void:
	_jolt = maxf(0.0, _jolt - delta)
	_age_chips(delta)
	if _wrecked:
		_fall(delta)
	elif _caravan.is_active():
		var next: Vector2 = _caravan.get_position()
		var moved: float = next.distance_to(_at)
		_at = next
		_place(moved, delta)
	queue_redraw()


func _place(moved: float, delta: float) -> void:
	position = _at - Vector2(0.0, _lift_source.call(_at) if _lift_source.is_valid() else 0.0)
	var ahead: Vector2 = _caravan.get_point_ahead(STAG_AHEAD_PX)
	var stag_moved: Vector2 = ahead - _stag_at
	if delta <= 0.0:
		stag_moved = (ahead - _at) * 0.01  # just enough to face the right way
	_stag_at = ahead
	if _scenery == null:
		return
	if _stag != null:
		_stag.advance(_scenery.to_world(ahead, _scenery.ground_height(ahead)), stag_moved, delta, _scenery.get_z_stretch())
	var from: Vector3 = _scenery.to_world(_at, _scenery.ground_height(_at))
	var heading: Vector3 = _scenery.to_world(ahead, _scenery.ground_height(ahead)) - from
	_wagon.position = from
	_wagon.rotation = Vector3(0.0, atan2(-heading.z, heading.x), atan2(heading.y, Vector2(heading.x, heading.z).length()))
	_wagon.rotation.x = 0.13 * sin(TAU * 2.0 * _jolt / JOLT_SECONDS)
	for wheel: Node3D in _wheels:
		wheel.rotation.z -= moved / (WHEEL_RADIUS * WAGON_PX)


func _fall(delta: float) -> void:
	_wreck_time += delta
	if _wagon != null:
		var t: float = 1.0 if _still else clampf(_wreck_time / TOPPLE_SECONDS, 0.0, 1.0)
		_wagon.rotation.x = deg_to_rad(TOPPLE_DEGREES) * t * t
	if not is_instance_valid(_stag):
		return
	if _still or _wreck_time >= FLEE_SECONDS:
		_stag.queue_free()
		_stag = null
		return
	var step: Vector2 = _flee * FLEE_PX_PER_S * delta
	_stag_at += step
	_stag.advance(_scenery.to_world(_stag_at, _scenery.ground_height(_stag_at)), step, delta, _scenery.get_z_stretch())


func _scatter(count: int, strength: float) -> void:
	for i: int in count:
		var out := Vector2.from_angle(TAU * (i + randf()) / count)
		_chips.append({
			"at": out * 14.0 - Vector2(0.0, 26.0),
			"velocity": (out * randf_range(60.0, 170.0) - Vector2(0.0, randf_range(110.0, 260.0))) * strength,
			"ground": out.y * 26.0 + 6.0,
			"size": randf_range(6.0, 13.0) * maxf(strength, 0.8),
			"spin": randf_range(-11.0, 11.0),
			"age": 0.0,
		})


func _age_chips(delta: float) -> void:
	for i: int in range(_chips.size() - 1, -1, -1):
		var chip: Dictionary = _chips[i]
		chip["age"] += delta
		chip["velocity"].y += GRAVITY * delta
		chip["at"] += chip["velocity"] * delta
		if chip["at"].y > chip["ground"] and chip["velocity"].y > 0.0:
			chip["at"].y = chip["ground"]
			chip["velocity"] *= Vector2(0.5, -0.35)
		if chip["age"] >= CHIP_SECONDS:
			_chips.remove_at(i)


func _draw() -> void:
	if not _wrecked:
		_draw_way()
	if _scenery == null:
		_draw_flat()
	for chip: Dictionary in _chips:
		var along: Vector2 = Vector2.from_angle(chip["spin"] * chip["age"]) * chip["size"]
		var fade: float = clampf((CHIP_SECONDS - chip["age"]) / 0.25, 0.0, 1.0)
		draw_line(chip["at"] - along, chip["at"] + along, Color(WOOD_DARK, fade), 6.0)
		draw_line(chip["at"] - along * 0.85, chip["at"] + along * 0.85, Color(WOOD, fade), 3.5)


## Dots along the lane to the next camp, and a flag on it.
func _draw_way() -> void:
	var way: PackedVector2Array = _caravan.get_way_to_next_camp()
	if way.is_empty():
		return
	var until_dot: float = STAG_AHEAD_PX + DOT_SPACING * 1.4  # clear of wagon and stag
	for i: int in range(1, way.size()):
		var step: float = way[i - 1].distance_to(way[i])
		while until_dot <= step:
			var dot: Vector2 = _local(way[i - 1].move_toward(way[i], until_dot))
			draw_circle(dot, 5.0, WAY_DARK)
			draw_circle(dot, 3.4, WAY_COLOR)
			until_dot += DOT_SPACING
		until_dot -= step
	var camp: Vector2 = _local(way[way.size() - 1])
	draw_arc(camp, 17.0, 0.0, TAU, 28, WAY_DARK, 6.0, true)
	draw_arc(camp, 17.0, 0.0, TAU, 28, WAY_COLOR, 3.0, true)
	draw_line(camp, camp - Vector2(0.0, 44.0), WOOD_DARK, 5.0)
	draw_line(camp, camp - Vector2(0.0, 44.0), WOOD, 2.5)
	var flag := PackedVector2Array([camp + Vector2(2.0, -44.0), camp + Vector2(26.0, -36.0), camp + Vector2(2.0, -27.0)])
	draw_colored_polygon(flag, FLAG_COLOR)
	flag.append(flag[0])
	draw_polyline(flag, WOOD_DARK, 2.0, true)


func _draw_flat() -> void:
	draw_circle(_local(_stag_at), 11.0, Color(0.6, 0.75, 0.85))
	draw_rect(Rect2(-24.0, -17.0, 48.0, 34.0), WOOD)
	draw_rect(Rect2(-20.0, -14.0, 40.0, 28.0), Color(0.86, 0.78, 0.6))


## A flat map point as seen on screen, relative to this node.
func _local(point: Vector2) -> Vector2:
	return point - Vector2(0.0, _lift_source.call(point) if _lift_source.is_valid() else 0.0) - position

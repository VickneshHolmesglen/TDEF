class_name GateVisual
extends Node2D

## The gatehouse a mission defends (two-gates spec 2026-12-26; on every map since 2026-12-29).
##   1. A blow shakes it, splinters fly and cracks spread over its stone; a badly
##      hit gate's door hangs in its hinges. show_strength() is for gates that can
##      fall and adds a bar with what is left; take_leak() for those that cannot.
##   2. show_marked(): the sign over the gate the next main attack goes for.
##   3. fall(): the doors are thrown down and the gatehouse sinks into rubble.
## The model lives in Hd2dScenery; bar, sign and splinters are drawn here.
## Without scenery the gate is a flat shape. Reduce Motion: no shaking or
## bobbing, fewer splinters. The cracks are drawn by painted_tower.gdshader.
##
## Example:
##   visual.setup(gate, false, GGrid, _terrain_lift, scenery)

const MODEL_PATH: String = "res://assets/art/props3d/gatehouse.gltf"
## World px per model unit; the gatehouse is about 1.7 units wide.
const MODEL_PX: float = 74.0
const SHAKE_SECONDS: float = 0.45
## Tilt of the gatehouse at the first swing (radians), and what each point of a
## blow adds to it: a boss (10 points) shakes it twice as hard.
const SHAKE_TILT: float = 0.07
const SHAKE_TILT_PER_POINT: float = 0.007
const FALL_SECONDS: float = 0.7
const DOOR_FALL_DEGREES: float = 86.0
const HANGING_DEGREES: float = 24.0
## From this much damage (0 whole, 1 broken) one door hangs loose.
const HANGING_DAMAGE: float = 0.6
const BAR_RISE: float = 104.0
const SIGN_RISE: float = 134.0
## A gate this close to the top edge (world px) carries sign and bar below it.
const TOP_ROOM: float = 175.0
const BAR_DROP: float = 66.0
const SIGN_DROP: float = 78.0
const SIGN_COLOR: Color = Color(0.93, 0.25, 0.16)
const SIGN_DARK: Color = Color(0.2, 0.06, 0.04, 0.95)
const FLAT_COLOR: Color = Color(0.55, 0.51, 0.45)

var _scenery: Hd2dScenery = null
var _model: Node3D = null
var _leaves: Array[Node3D] = []
var _splinters: Splinters = null
var _bar: TowerHealthBar = null
var _sign: Label = null
var _still: bool = false
var _marked: bool = false
var _sign_below: bool = false
## The gatehouse's own copies of its stone and wood materials, which crack.
var _cracking: Array[ShaderMaterial] = []
var _damage: float = 0.0
var _leaked: int = 0
var _fallen: bool = false
var _shake: float = 0.0
var _shake_tilt: float = 0.0
var _fall_time: float = 0.0
var _time: float = 0.0
var _base_y: float = 0.0


## Raises the gatehouse on `gate`; `second` gives it the blue cloth and roofs.
## `lift_source` tells how far the terrain raises a point on screen.
func setup(gate: Vector2i, second: bool, grid: Grid, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_scenery = scenery
	_still = ReduceMotion.enabled()
	z_index = 1
	var at: Vector2 = grid.cell_to_world(gate)
	position = at - Vector2(0.0, lift_source.call(at) if lift_source.is_valid() else 0.0)
	_splinters = Splinters.new()
	add_child(_splinters)
	_sign = Label.new()
	_sign.text = tr("GATE_MARK")
	_sign.add_theme_font_size_override("font_size", 20)
	_sign.add_theme_color_override("font_color", Color(1.0, 0.9, 0.82))
	_sign.add_theme_color_override("font_outline_color", SIGN_DARK)
	_sign.add_theme_constant_override("outline_size", 7)
	_sign.visible = false
	add_child(_sign)
	_sign.size = _sign.get_minimum_size()
	# Kept on the map: a gate stands on its very edge.
	var half: float = _sign.size.x * 0.5
	var width: float = grid.get_world_rect().size.x
	_sign_below = position.y < TOP_ROOM
	_sign.position = Vector2(clampf(at.x, half, width - half) - at.x - half,
			SIGN_DROP + 30.0 if _sign_below else -SIGN_RISE - 26.0)
	if _scenery != null:
		_build_model(at, gate, second, grid)


## The gate has `strength` of `max_strength` left; `change` < 0 is a blow.
func show_strength(strength: int, max_strength: int, change: int) -> void:
	if not is_instance_valid(_bar):
		if strength >= max_strength:
			return
		_bar = TowerHealthBar.new()
		add_child(_bar)
		_bar.position.y = BAR_DROP if _sign_below else -BAR_RISE
	_bar.set_health(strength, max_strength)
	_set_damage(1.0 - float(strength) / float(max_strength))
	if change < 0:
		_strike(-change)


## A monster worth `points` got through a gate that cannot fall; it looks its
## worst once `worst` points did. Example: visual.take_leak(1, 25)
func take_leak(points: int, worst: int) -> void:
	_leaked = mini(_leaked + points, worst)
	_set_damage(float(_leaked) / float(worst))
	_strike(points)


## How battered the gate looks, 0 (whole) to 1.
func get_damage() -> float:
	return _damage


func _set_damage(damage: float) -> void:
	_damage = clampf(damage, 0.0, 1.0)
	for material: ShaderMaterial in _cracking:
		# The root makes the very first blow leave a mark.
		material.set_shader_parameter(&"cracks", sqrt(_damage))
	_pose()


func _strike(points: int) -> void:
	_shake = 0.0 if _still else SHAKE_SECONDS
	_shake_tilt = SHAKE_TILT + SHAKE_TILT_PER_POINT * points
	_splinters.scatter(3 if _still else 7 + points, 0.7)


## Shows or hides the sign of the main attack.
func show_marked(marked: bool) -> void:
	_marked = marked
	_sign.visible = marked
	queue_redraw()


func is_marked() -> bool:
	return _marked


## The gate is lost.
func fall() -> void:
	_fallen = true
	show_marked(false)
	if is_instance_valid(_bar):
		_bar.queue_free()
	_splinters.scatter(10 if _still else 34, 1.2)


## The 3D gatehouse, or null without scenery.
func get_model() -> Node3D:
	return _model


## The model lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	if is_instance_valid(_model):
		_model.queue_free()


func _build_model(at: Vector2, gate: Vector2i, second: bool, grid: Grid) -> void:
	_model = (load(MODEL_PATH) as PackedScene).instantiate() as Node3D
	_scenery.get_dynamic_root().add_child(_model)
	for mesh: Node in _model.find_children("*", "VisualInstance3D", true, false):
		(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
	for leaf: Node in _model.find_children("leaf_*", "Node3D", true, false):
		_leaves.append(leaf as Node3D)
	(_model.find_child("banner_blue" if not second else "banner_red", true, false) as Node3D).hide()
	if _scenery.profile != null and _scenery.profile.art_style == "painted":
		TowerModel3D.repaint(_model)
		_own_cracking_materials()
	_model.scale = Vector3.ONE * MODEL_PX
	# The model's road runs along +X, out of the map.
	if gate.y == 0:
		# Half a cell into the map, or the screen's edge would cut its towers off.
		at.y += grid.get_cell_size() * 0.5
		_model.rotation.y = PI * 0.5
	elif gate.y == grid.get_grid_rows() - 1:
		_model.rotation.y = -PI * 0.5
	_model.position = _scenery.to_world(at, _scenery.ground_height(at))
	_base_y = _model.position.y


## Towers share the repainted materials, so the gate cracks copies of its own.
func _own_cracking_materials() -> void:
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i: int in mi.mesh.get_surface_count():
			if TowerModel3D.surface_for(mi.mesh.surface_get_material(i) as BaseMaterial3D) not in ["rock", "wood"]:
				continue
			var own: ShaderMaterial = mi.get_surface_override_material(i).duplicate() as ShaderMaterial
			mi.set_surface_override_material(i, own)
			_cracking.append(own)


func _process(delta: float) -> void:
	_time += delta
	if _marked and not _still:
		queue_redraw()
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		_pose()
	if _fallen and _fall_time < FALL_SECONDS:
		_fall_time = FALL_SECONDS if _still else _fall_time + delta
		_pose()


func _pose() -> void:
	if _model == null:
		return
	var fallen: float = clampf(_fall_time / FALL_SECONDS, 0.0, 1.0)
	var jolt: float = _shake_tilt * sin(TAU * 4.0 * _shake / SHAKE_SECONDS) * _shake / SHAKE_SECONDS
	var hanging: bool = _damage >= HANGING_DAMAGE
	_model.rotation.z = jolt - 0.1 * fallen
	_model.position.y = _base_y - 0.42 * MODEL_PX * fallen * fallen
	for i: int in _leaves.size():
		var swing: float = (1.0 if _leaves[i].name.ends_with("_l") else -1.0)
		_leaves[i].rotation = Vector3(
				deg_to_rad(10.0) * swing if hanging and i == 0 else 0.0,
				deg_to_rad(HANGING_DEGREES) * swing if hanging and i == 0 else 0.0,
				-deg_to_rad(DOOR_FALL_DEGREES) * fallen * fallen)


func _draw() -> void:
	if _scenery == null:
		draw_rect(Rect2(-30.0, -30.0, 60.0, 60.0), FLAT_COLOR.darkened(0.5 if _fallen else 0.0))
	if not _marked:
		return
	# A bold arrow pointing at the gate.
	var bob: float = 0.0 if _still else 5.0 * sin(_time * 4.5)
	var tip := Vector2(0.0, (SIGN_DROP if _sign_below else -SIGN_RISE + 26.0) + bob)
	var back: float = 1.0 if _sign_below else -1.0
	var arrow := PackedVector2Array([tip])
	for corner: Vector2 in [Vector2(-17.0, 17.0), Vector2(-7.0, 17.0), Vector2(-7.0, 29.0), Vector2(7.0, 29.0),
			Vector2(7.0, 17.0), Vector2(17.0, 17.0)]:
		arrow.append(tip + corner * Vector2(1.0, back))
	draw_colored_polygon(arrow, SIGN_COLOR)
	arrow.append(arrow[0])
	draw_polyline(arrow, SIGN_DARK, 3.0, true)

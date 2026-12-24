class_name RubblePileVisual
extends Node2D

## One rubble pile and the old foundation under it (rubble-piles spec
## 2026-12-25). MissionScene places one per cell on GEventBus.rubble_placed and
## drives it from the struck / cleared / target events.
##   1. The pile stands on its cell; with the hero beside it a bar and the key
##      hint show.
##   2. strike(): the pile jolts and sinks, chips fly.
##   3. clear(): it bursts into rubble and dust, and the foundation lies open
##      for the rest of the mission (a tower's base covers it).
## The models lie in Hd2dScenery; bar, chips and dust are drawn here. Without
## scenery pile and foundation are flat shapes. Reduce Motion: no jolt, fewer
## chips and no dust.
##
## Example:
##   pile.setup(GGrid.cell_to_world(cell), _terrain_lift, scenery)
##   pile.strike(7, 10)

const PILE_PATH: String = "res://assets/art/props3d/rubble_pile.gltf"
const FOUNDATION_PATH: String = "res://assets/art/props3d/old_foundation.gltf"
## The models are one unit wide; world px per unit.
const PILE_PX: float = 60.0
const FOUNDATION_PX: float = 60.0
## Height share of the pile just before the last blow.
const WORN_HEIGHT: float = 0.5
const JOLT_SECONDS: float = 0.18
const BIT_SECONDS: float = 0.8
const GRAVITY: float = 620.0
const STRIKE_CHIPS: int = 6
const CLEAR_CHIPS: int = 20
const CLEAR_PUFFS: int = 10
const BAR_SIZE: Vector2 = Vector2(50.0, 8.0)
const BAR_RISE: float = 58.0
const HINT_DROP: float = 28.0
const DUST: Color = Color(0.80, 0.74, 0.62)
const ROCK: Color = Color(0.62, 0.57, 0.50)
const ROCK_DARK: Color = Color(0.27, 0.24, 0.22)

var _scenery: Hd2dScenery = null
var _center: Vector2 = Vector2.ZERO
var _pile: Node3D = null
var _foundation: Node3D = null
var _hint: Label = null
var _share: float = 1.0
var _cleared: bool = false
var _still: bool = false
var _jolt: float = 0.0
## Chips: {"at", "velocity": Vector2, "ground", "size", "spin", "age": float}
var _chips: Array[Dictionary] = []
## Dust: {"at": Vector2, "age": float, "size": float}
var _puffs: Array[Dictionary] = []


## Lays the pile at `center` (world units). `lift_source` tells how far the
## terrain raises a point on screen.
func setup(center: Vector2, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_center = center
	_scenery = scenery
	_still = ReduceMotion.enabled()
	position = center - Vector2(0.0, lift_source.call(center) if lift_source.is_valid() else 0.0)
	z_index = 1
	if _scenery != null:
		_pile = _add_model(PILE_PATH, PILE_PX)
		_pile.rotation.y = float(hash(center) % 360) * PI / 180.0
	set_process(false)
	queue_redraw()


## Shows or hides the bar and the key hint.
func show_hint(shown: bool) -> void:
	shown = shown and not _cleared
	if _hint == null and shown:
		_hint = _build_hint()
	if _hint != null:
		_hint.visible = shown
	queue_redraw()


## True while the key hint is up.
func is_hint_shown() -> bool:
	return _hint != null and _hint.visible


## A blow landed; `blows_left` of `blows_total` remain.
func strike(blows_left: int, blows_total: int) -> void:
	_share = clampf(float(blows_left) / maxi(blows_total, 1), 0.0, 1.0)
	_jolt = 0.0 if _still else JOLT_SECONDS
	_scatter(2 if _still else STRIKE_CHIPS, 0.7)
	_pose()
	set_process(true)


## The pile bursts and the old foundation shows.
func clear() -> void:
	_cleared = true
	show_hint(false)
	if is_instance_valid(_pile):
		_pile.queue_free()
	_pile = null
	if _scenery != null:
		_foundation = _add_model(FOUNDATION_PATH, FOUNDATION_PX)
	_scatter(6 if _still else CLEAR_CHIPS, 1.0)
	if not _still:
		for i: int in CLEAR_PUFFS:
			_puffs.append({"at": Vector2.from_angle(TAU * i / CLEAR_PUFFS) * Vector2(27.0, 15.0) - Vector2(0.0, 8.0),
				"age": 0.0, "size": randf_range(15.0, 24.0)})
	set_process(true)


## The 3D model standing here now (pile, then foundation), or null without scenery.
func get_model() -> Node3D:
	return _foundation if _cleared else _pile


## The models live under Hd2dScenery, so they have to go with this node.
func _exit_tree() -> void:
	for model: Node3D in [_pile, _foundation]:
		if is_instance_valid(model):
			model.queue_free()


func _add_model(path: String, px: float) -> Node3D:
	var model := (load(path) as PackedScene).instantiate() as Node3D
	_scenery.get_dynamic_root().add_child(model)
	for mesh: Node in model.find_children("*", "VisualInstance3D", true, false):
		(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
	if _scenery.profile != null and _scenery.profile.art_style == "painted":
		TowerModel3D.repaint(model)
	model.position = _scenery.to_world(_center, _scenery.ground_height(_center))
	model.scale = Vector3.ONE * px
	return model


func _build_hint() -> Label:
	var label := Label.new()
	label.name = "RubbleHint"
	label.text = tr("RUBBLE_HINT")
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", TowerHealthBar.HINT_COLOR)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 5
	add_child(label)
	label.size = label.get_minimum_size()
	label.position = Vector2(-label.size.x * 0.5, HINT_DROP)
	return label


func _process(delta: float) -> void:
	_jolt = maxf(0.0, _jolt - delta)
	_pose()
	for i: int in range(_puffs.size() - 1, -1, -1):
		_puffs[i]["age"] += delta
		if _puffs[i]["age"] >= BIT_SECONDS:
			_puffs.remove_at(i)
	for i: int in range(_chips.size() - 1, -1, -1):
		var chip: Dictionary = _chips[i]
		chip["age"] += delta
		chip["velocity"].y += GRAVITY * delta
		chip["at"] += chip["velocity"] * delta
		if chip["at"].y > chip["ground"] and chip["velocity"].y > 0.0:
			chip["at"].y = chip["ground"]
			chip["velocity"] *= Vector2(0.5, -0.35)
		if chip["age"] >= BIT_SECONDS:
			_chips.remove_at(i)
	if _jolt <= 0.0 and _chips.is_empty() and _puffs.is_empty():
		set_process(false)
	queue_redraw()


## The pile sinks as it is worked down and squashes under each blow.
func _pose() -> void:
	if not is_instance_valid(_pile):
		return
	var squash: float = 0.18 * sin(PI * _jolt / JOLT_SECONDS)
	var height: float = lerpf(WORN_HEIGHT, 1.0, _share) * (1.0 - squash)
	_pile.scale = Vector3(1.0 + squash * 0.5, height, 1.0 + squash * 0.5) * PILE_PX


func _scatter(count: int, strength: float) -> void:
	for i: int in count:
		var out := Vector2.from_angle(TAU * (i + randf()) / count)
		_chips.append({
			"at": out * 12.0 - Vector2(0.0, 16.0),
			"velocity": (out * randf_range(50.0, 150.0) - Vector2(0.0, randf_range(110.0, 240.0))) * strength,
			"ground": out.y * 24.0 + 6.0,
			"size": randf_range(3.5, 8.0) * strength,
			"spin": randf_range(-9.0, 9.0),
			"age": 0.0,
		})


func _draw() -> void:
	if _scenery == null:
		_draw_flat()
	for puff: Dictionary in _puffs:
		var t: float = puff["age"] / BIT_SECONDS
		draw_circle(puff["at"] * (1.0 + 0.7 * t) - Vector2(0.0, 14.0 * t), puff["size"] * (0.7 + 0.8 * t),
				Color(DUST, 0.6 * (1.0 - t)))
	for chip: Dictionary in _chips:
		var fade: float = clampf((BIT_SECONDS - chip["age"]) / 0.25, 0.0, 1.0)
		var points := PackedVector2Array()
		for corner: int in 4:
			points.append(chip["at"] + Vector2.from_angle(chip["spin"] * chip["age"] + TAU * corner / 4.0)
					* chip["size"] * (1.0 if corner % 2 == 0 else 0.75))
		draw_colored_polygon(points, Color(ROCK, fade))
		points.append(points[0])
		draw_polyline(points, Color(ROCK_DARK, fade), 1.5, true)
	if is_hint_shown() or (_share < 1.0 and not _cleared):
		var at := Vector2(-BAR_SIZE.x * 0.5, -BAR_RISE)
		draw_rect(Rect2(at - Vector2(2.0, 2.0), BAR_SIZE + Vector2(4.0, 4.0)), TowerHealthBar.BACK_COLOR)
		draw_rect(Rect2(at, Vector2(BAR_SIZE.x * _share, BAR_SIZE.y)), ROCK.lightened(0.25))


func _draw_flat() -> void:
	if _cleared:
		draw_rect(Rect2(-28.0, -28.0, 56.0, 56.0), ROCK)
		draw_rect(Rect2(-28.0, -28.0, 56.0, 56.0), ROCK_DARK, false, 3.0)
		return
	for i: int in 7:
		var at: Vector2 = Vector2.ZERO if i == 6 else Vector2.from_angle(TAU * i / 6.0) * 18.0
		draw_circle(at, 12.0, ROCK_DARK)
		draw_circle(at, 10.0, ROCK)

class_name RisingWaterVisual
extends Node2D

## One flood of the rising water hazard (map-hazards spec 2026-12-25).
## MissionScene makes one per warning and drives it from the flood events.
##   1. warn(): a dashed line shows how far the water will reach, and the river
##      creeps toward it.
##   2. rise(): the last stretch goes under with a surge.
##   3. recede(): the water withdraws into the river and the node frees itself.
## puff() blows steam off a monster whose fire goes out.
##
## The water is a sheet in Hd2dScenery (rising_water.gdshader), so it laps round
## the feet of the 3D units; without scenery the flooded cells are tinted.
## Reduce Motion: the water keeps still and the steam stays put.
##
## Example:
##   flood.setup(cells, GGrid, _terrain_lift, scenery)
##   flood.warn(3.0)

const SHADER_PATH: String = "res://src/shaders/rising_water.gdshader"
## Samples of the distance field per cell, and the farthest distance it holds.
const TEXELS_PER_CELL: int = 4
const FAR_CELLS: float = 2.0
## How square the water's outer corners are (2 = round).
const CORNER_POWER: float = 3.0
## Above the ground (px), so the sheet doesn't flicker into it.
const SHEET_HEIGHT: float = 1.5
## How far toward the marked line the warning brings the water.
const CREEP_LEVEL: float = 0.72
const SURGE_SECONDS: float = 0.35
const RECEDE_SECONDS: float = 1.6
const STEAM_SECONDS: float = 0.9
const STEAM_PUFFS: int = 7
const STEAM: Color = Color(0.93, 0.96, 0.95)
const FLAT_WATER: Color = Color(0.30, 0.56, 0.62, 0.5)

enum State { WARNING, STANDING, RECEDING }

var _cells: Array[Vector2i] = []
var _cell_size: float = 64.0
var _lift_source: Callable
var _still: bool = false
var _state: State = State.WARNING
var _warning_seconds: float = 1.0
var _level: float = 0.0
var _mark: float = 0.0
var _sheet: MeshInstance3D = null
var _material: ShaderMaterial = null
## {"at": Vector2, "drift": Vector2, "size": float, "age": float}
var _steam: Array[Dictionary] = []


## Prepares the flood over `cells` of `grid`. `lift_source` tells how far the
## terrain raises a point on screen.
func setup(cells: Array[Vector2i], grid: Grid, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_cells = cells
	_cell_size = grid.get_cell_size()
	_lift_source = lift_source
	_still = ReduceMotion.enabled()
	z_index = 1
	if scenery != null and not cells.is_empty():
		_build_sheet(grid, scenery)
	_apply()


## The water starts to creep; it reaches the line in `seconds`.
func warn(seconds: float) -> void:
	_warning_seconds = maxf(seconds, 0.1)
	_state = State.WARNING


## The marked cells go under.
func rise() -> void:
	_state = State.STANDING


## The water withdraws and the node frees itself once dry.
func recede() -> void:
	_state = State.RECEDING


## Steam off a fire that went out at `world_position`.
func puff(world_position: Vector2) -> void:
	var lift: float = _lift_source.call(world_position) if _lift_source.is_valid() else 0.0
	for i: int in STEAM_PUFFS:
		_steam.append({
			"at": world_position + Vector2(randf_range(-16.0, 16.0), randf_range(-30.0, -6.0) - lift),
			"drift": Vector2.ZERO if _still else Vector2(randf_range(-10.0, 10.0), randf_range(-60.0, -32.0)),
			"size": randf_range(6.0, 12.0), "age": 0.0,
		})
	queue_redraw()


## How far the water has spread (0 = in the river, 1 = at the line).
func get_level() -> float:
	return _level


## The water sheet in the scenery, or null without one.
func get_sheet() -> MeshInstance3D:
	return _sheet


## Distance (cells) from the nearest river cell, one texel per
## 1/TEXELS_PER_CELL cell over `area` (cells), halved to fit 0 to 1. River cells
## are 0 and the cells beside them reach 1 cell at their far edge.
static func spread_image(rivers: Array[Vector2i], area: Rect2i) -> Image:
	var image := Image.create(area.size.x * TEXELS_PER_CELL, area.size.y * TEXELS_PER_CELL, false, Image.FORMAT_RF)
	image.fill(Color(1.0, 0.0, 0.0))
	var reach: int = int(FAR_CELLS * TEXELS_PER_CELL)
	for river: Vector2i in rivers:
		var corner: Vector2i = (river - area.position) * TEXELS_PER_CELL
		for y: int in range(maxi(0, corner.y - reach), mini(image.get_height(), corner.y + TEXELS_PER_CELL + reach)):
			for x: int in range(maxi(0, corner.x - reach), mini(image.get_width(), corner.x + TEXELS_PER_CELL + reach)):
				var at: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) / TEXELS_PER_CELL + Vector2(area.position)
				var out: Vector2 = (at - Vector2(river) - Vector2(0.5, 0.5)).abs() - Vector2(0.5, 0.5)
				out = out.max(Vector2.ZERO)
				var far: float = minf(pow(pow(out.x, CORNER_POWER) + pow(out.y, CORNER_POWER), 1.0 / CORNER_POWER) / FAR_CELLS, 1.0)
				if far < image.get_pixel(x, y).r:
					image.set_pixel(x, y, Color(far, 0.0, 0.0))
	return image


## The sheet lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	if is_instance_valid(_sheet):
		_sheet.queue_free()
	_sheet = null


func _build_sheet(grid: Grid, scenery: Hd2dScenery) -> void:
	var area := Rect2i(_cells[0], Vector2i.ONE)
	var rivers: Array[Vector2i] = []
	for cell: Vector2i in _cells:
		area = area.expand(cell).expand(cell + Vector2i.ONE)
		if grid.is_water(cell):
			rivers.append(cell)
	area = area.grow(1)  # room for the line and the foam
	var origin: Vector2 = Vector2(area.position) * _cell_size
	var size: Vector2 = Vector2(area.size) * _cell_size
	_material = ShaderMaterial.new()
	_material.shader = load(SHADER_PATH) as Shader
	_material.render_priority = 1  # over the river's own surface
	_material.set_shader_parameter(&"spread", ImageTexture.create_from_image(spread_image(rivers, area)))
	_material.set_shader_parameter(&"water_color", scenery.profile.painted_water)
	_material.set_shader_parameter(&"area_origin", origin)
	_material.set_shader_parameter(&"area_size", size)
	_material.set_shader_parameter(&"z_stretch", scenery.get_z_stretch())
	_material.set_shader_parameter(&"motion", 0.0 if _still else 1.0)
	scenery.bind_reflection(_material)
	var plane := PlaneMesh.new()
	plane.size = Vector2(size.x, size.y * scenery.get_z_stretch())
	plane.subdivide_width = area.size.x * TEXELS_PER_CELL - 1
	plane.subdivide_depth = area.size.y * TEXELS_PER_CELL - 1
	_sheet = MeshInstance3D.new()
	_sheet.name = "RisingWaterSheet"
	_sheet.mesh = plane
	_sheet.material_override = _material
	_sheet.layers = Hd2dScenery.RENDER_LAYER
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scenery.get_dynamic_root().add_child(_sheet)
	_sheet.position = scenery.to_world(origin + size * 0.5, SHEET_HEIGHT)


func _process(delta: float) -> void:
	match _state:
		State.WARNING:
			_level = move_toward(_level, CREEP_LEVEL, delta * CREEP_LEVEL / _warning_seconds)
			_mark = move_toward(_mark, 1.0, delta / 0.3)
		State.STANDING:
			# A touch past 1: the ragged edge keeps short of the line.
			_level = move_toward(_level, 1.03, delta / SURGE_SECONDS)
			_mark = move_toward(_mark, 0.0, delta / SURGE_SECONDS)
		State.RECEDING:
			_level = move_toward(_level, 0.0, delta / RECEDE_SECONDS)
			_mark = move_toward(_mark, 0.0, delta / 0.3)
			if _level <= 0.0 and _steam.is_empty():
				queue_free()
	for i: int in range(_steam.size() - 1, -1, -1):
		var steam: Dictionary = _steam[i]
		steam["age"] += delta
		steam["at"] += steam["drift"] * delta
		if steam["age"] >= STEAM_SECONDS:
			_steam.remove_at(i)
	_apply()


func _apply() -> void:
	if _material != null:
		_material.set_shader_parameter(&"level", _level)
		_material.set_shader_parameter(&"mark", _mark)
	queue_redraw()


func _draw() -> void:
	if _sheet == null:
		for cell: Vector2i in _cells:
			draw_rect(Rect2(Vector2(cell) * _cell_size, Vector2.ONE * _cell_size), Color(FLAT_WATER, FLAT_WATER.a * minf(_level, 1.0)))
	for steam: Dictionary in _steam:
		var grown: float = steam["age"] / STEAM_SECONDS
		draw_circle(steam["at"], steam["size"] * (1.0 + 1.2 * grown), Color(STEAM, 0.6 * (1.0 - grown)))

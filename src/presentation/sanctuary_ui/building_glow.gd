class_name BuildingGlow
extends RefCounted

## The lit windows, lanterns and fires of a town building's model, read from the mesh
## itself, so town_building.gdshader can let their light fall on the walls around them.

## Pattern numbers in the vertex alpha (tools/asset-pipeline/town_kit.py).
const WINDOW: int = 8
const MAGIC: int = 9
const FIRE: int = 11
## GLOW_LIMIT of town_building.gdshader. The biggest ones are kept.
const LIMIT: int = 32
## Panes this close together are one light (town px)...
const SAME_LAMP_PX: float = 4.0
## ...and so are the pieces of one window, which all face the same way.
const SAME_WINDOW_PX: float = 12.0
## A window's light hangs this far in front of its pane.
const STEP_OUT_PX: float = 5.0
const REACH_PX: float = 12.0
const REACH_PER_SIZE: float = 2.2
## Lanterns and fires shine all around, farther than a pane in a wall.
const OPEN_REACH: float = 1.9
const MAX_REACH_PX: float = 62.0
## Crystals and blue lanterns shine softly, or they would dye the stone around them.
const MAGIC_SHARE: float = 0.3

## xyz where the light hangs in the model, w how far it reaches.
var spots: PackedVector4Array = PackedVector4Array()
## rgb its colour (linear), w how much it flickers.
var colors: PackedVector4Array = PackedVector4Array()

static var _by_mesh: Dictionary[Mesh, BuildingGlow] = {}


## The lights of `mesh`; found once per mesh.
static func of(mesh: Mesh) -> BuildingGlow:
	if not _by_mesh.has(mesh):
		_by_mesh[mesh] = _find(mesh)
	return _by_mesh[mesh]


## Hands the lights to a material with town_building.gdshader.
func apply_to(paint: ShaderMaterial) -> void:
	var at: PackedVector4Array = spots.duplicate()
	var paints: PackedVector4Array = colors.duplicate()
	at.resize(LIMIT)
	paints.resize(LIMIT)
	paint.set_shader_parameter(&"glow_count", spots.size())
	paint.set_shader_parameter(&"glow_at", at)
	paint.set_shader_parameter(&"glow_color", paints)


static func _find(mesh: Mesh) -> BuildingGlow:
	var lamps: Array[Lamp] = []
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var paints: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		if paints.is_empty():
			continue
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
		for i: int in range(0, index.size(), 3):
			var a: int = index[i]
			var kind: int = int(paints[a].a * 16.0)
			if kind != WINDOW and kind != MAGIC and kind != FIRE:
				continue
			var area: float = (points[index[i + 1]] - points[a]).cross(points[index[i + 2]] - points[a]).length() * 0.5
			var center: Vector3 = (points[a] + points[index[i + 1]] + points[index[i + 2]]) / 3.0
			_add(lamps, kind, center, normals[a], area, paints[a])
	lamps.sort_custom(func(a: Lamp, b: Lamp) -> bool: return a.area > b.area)
	var glow := BuildingGlow.new()
	for lamp: Lamp in lamps.slice(0, LIMIT):
		if lamp.area <= 0.0:
			continue
		var facing: Vector3 = lamp.normal / lamp.area
		var open: bool = lamp.kind == FIRE or facing.length() < 0.6
		var at: Vector3 = lamp.moment / lamp.area + facing * STEP_OUT_PX
		var reach: float = (REACH_PX + REACH_PER_SIZE * sqrt(lamp.area)) * (OPEN_REACH if open else 1.0)
		glow.spots.append(Vector4(at.x, at.y, at.z, minf(reach, MAX_REACH_PX)))
		var paint: Color = lamp.paint.srgb_to_linear() * (MAGIC_SHARE if lamp.kind == MAGIC else 1.0)
		glow.colors.append(Vector4(paint.r, paint.g, paint.b, 1.0 if lamp.kind == FIRE else 0.0))
	return glow


static func _add(lamps: Array[Lamp], kind: int, center: Vector3, normal: Vector3, area: float, paint: Color) -> void:
	for lamp: Lamp in lamps:
		if lamp.kind != kind:
			continue
		var away: float = lamp.first.distance_to(center)
		if away < SAME_LAMP_PX or (away < SAME_WINDOW_PX and lamp.normal.dot(normal) > 0.5 * lamp.area):
			lamp.take(center, normal, area)
			return
	var fresh := Lamp.new()
	fresh.kind = kind
	fresh.first = center
	fresh.paint = paint
	fresh.take(center, normal, area)
	lamps.append(fresh)


class Lamp:
	extends RefCounted
	var kind: int = 0
	var first: Vector3 = Vector3.ZERO
	var paint: Color = Color.WHITE
	var area: float = 0.0
	## Sums weighted by area.
	var moment: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.ZERO

	func take(center: Vector3, facing: Vector3, size: float) -> void:
		area += size
		moment += center * size
		normal += facing * size

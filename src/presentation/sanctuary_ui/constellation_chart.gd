class_name ConstellationChart
extends Control

## One constellation as a star chart (2027-01-02): a star for each tower and the lines
## between them on a night sky. A shape of mixed signs has a colour for each star; one not
## formed yet is pale.
##
## Example:
##   var chart := ConstellationChart.new()
##   chart.show_shape("l_corner", true)

const SKY: Color = Color(0.07, 0.1, 0.24)
const MIXED: Array[Color] = [Color(1.0, 0.6, 0.35), Color(0.5, 0.85, 1.0), Color(0.65, 0.95, 0.5)]
const CELL_PX: float = 52.0
const STAR_PX: float = 15.0
const DUST: int = 36

var _shape: String = ""
var _found: bool = false


func _init() -> void:
	name = "ConstellationChart"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows one of Constellation.SHAPE_N.
func show_shape(shape_id: String, found: bool) -> void:
	_shape = shape_id
	_found = found
	queue_redraw()


## Where the towers of a shape stand in a picture of `area` pixels, centred.
static func stars(shape_id: String, area: Vector2) -> PackedVector2Array:
	var cells: Array = Constellation._get_catalogue()[shape_id][0]
	var box := Rect2(Vector2(cells[0]), Vector2.ZERO)
	for cell: Vector2i in cells:
		box = box.expand(Vector2(cell))
	var points := PackedVector2Array()
	for cell: Vector2i in cells:
		points.append(area * 0.5 + (Vector2(cell) - box.get_center()) * CELL_PX)
	return points


func _draw() -> void:
	if _shape == "":
		return
	var batch := ShapeBatch.new()
	batch.polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]), SKY)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_shape)
	for i: int in DUST:
		var at := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		ConstellationOverlay._add_star(batch, at, rng.randf_range(1.2, 3.0), Color(1.0, 1.0, 1.0, rng.randf_range(0.2, 0.6)))
	var points: PackedVector2Array = stars(_shape, size)
	var strength: float = 1.0 if _found else 0.55
	for link: Array in Constellation.SHAPE_LINKS[_shape]:
		batch.line(points[link[0]], points[link[1]], Color(ConstellationOverlay.GLOW, 0.5 * strength), 9.0)
		batch.line(points[link[0]], points[link[1]], Color(ConstellationOverlay.THREAD, strength), 2.5)
	for i: int in points.size():
		var color: Color = MIXED[i % MIXED.size()] if Constellation.MIXED_SHAPES.has(_shape) else ConstellationOverlay.THREAD
		ConstellationOverlay._add_star(batch, points[i], STAR_PX, Color(color, strength))
	batch.flush(self)

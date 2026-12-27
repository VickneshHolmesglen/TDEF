class_name BondHearts
extends Control

## A creature's bond as a row of hearts: one per rank, the next one filling up
## from the bottom (design/quick-specs/creature-care-2026-12-28.md).
##
## Example:
##     var hearts := BondHearts.new()
##     hearts.custom_minimum_size = Vector2(66, 20)
##     hearts.bond = creature.bond

const FULL: Color = Color(0.93, 0.32, 0.4)
const EMPTY: Color = Color(0.05, 0.05, 0.08, 0.75)
const RIM: Color = Color(0.93, 0.87, 0.73, 0.8)

var bond: int = 0:
	set(value):
		bond = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var marks: PackedInt32Array = Menagerie.CARE.rank_marks
	for i: int in marks.size():
		var share: float = fill(i, bond)
		var centre := Vector2(size.y * (0.55 + 1.12 * i), size.y * 0.5)
		var shape: PackedVector2Array = heart(centre, size.y * 0.9)
		draw_colored_polygon(shape, EMPTY)
		if share > 0.0:
			var top: float = lerpf(size.y, 0.0, share)
			var level := PackedVector2Array([Vector2(centre.x - size.y, top), Vector2(centre.x + size.y, top),
					Vector2(centre.x + size.y, size.y * 2.0), Vector2(centre.x - size.y, size.y * 2.0)])
			for part: PackedVector2Array in Geometry2D.intersect_polygons(shape, level):
				draw_colored_polygon(part, FULL)
		shape.append(shape[0])
		draw_polyline(shape, RIM, 1.0, true)


## How full heart `index` is (0..1) at `bond_points`.
static func fill(index: int, bond_points: int) -> float:
	var marks: PackedInt32Array = Menagerie.CARE.rank_marks
	var from: int = marks[index - 1] if index > 0 else 0
	return clampf(float(bond_points - from) / float(marks[index] - from), 0.0, 1.0)


## A small red heart with a dark rim, `height` px tall, drawn on `canvas`. The rim
## is a larger heart behind it: a line would spike into the notch and make it
## look broken.
static func paint(canvas: CanvasItem, centre: Vector2, height: float, alpha: float = 1.0) -> void:
	canvas.draw_colored_polygon(heart(centre, height + 3.0), Color(TreatIcon.INK, alpha))
	canvas.draw_colored_polygon(heart(centre, height), Color(FULL, alpha))


## A heart's outline, `height` px tall, around `centre`.
static func heart(centre: Vector2, height: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in 24:
		var a: float = TAU * i / 24.0
		points.append(centre + Vector2(16.0 * pow(sin(a), 3.0),
				-(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a)) - 2.5) * (height / 29.0))
	return points

class_name TreatIcon
extends Control

## A treat for a Menagerie creature, drawn as flat shapes one unit high:
## berries, a honeycomb or a glowcap. CreatureCareView draws the same picture
## when the treat flies to the creature and gets eaten.
##
## Example:
##     var icon := TreatIcon.new()
##     icon.treat = &"honeycomb"
##     TreatIcon.paint(self, &"berries", centre, 30.0)   # from any _draw()

const INK: Color = Color(0.13, 0.08, 0.1)
## Crumb colour per treat.
const CRUMBS: Dictionary[StringName, Color] = {
	&"berries": Color(0.86, 0.2, 0.32),
	&"honeycomb": Color(1.0, 0.75, 0.25),
	&"glowcap": Color(0.45, 0.88, 0.85),
}

var treat: StringName = &"berries":
	set(value):
		treat = value
		queue_redraw()
## True draws a small heart in the corner: this creature's favourite.
var loved: bool = false:
	set(value):
		loved = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	paint(self, treat, size / 2.0, size.y * 0.8)
	if loved:
		var heart: PackedVector2Array = BondHearts.heart(Vector2(size.x - 7.0, 7.0), 13.0)
		draw_colored_polygon(heart, BondHearts.FULL)
		draw_polyline(_closed(heart), INK, 1.5, true)


## Draws `treat_id` around `centre`, `height` px tall. An unknown id draws berries.
static func paint(canvas: CanvasItem, treat_id: StringName, centre: Vector2, height: float) -> void:
	var to := Transform2D(0.0, Vector2.ONE * height, 0.0, centre)  # not draw_set_transform: it would blur smooth edges
	match treat_id:
		&"honeycomb":
			_paint_honeycomb(canvas, to)
		&"glowcap":
			_paint_glowcap(canvas, to)
		_:
			_paint_berries(canvas, to)


static func _paint_berries(canvas: CanvasItem, to: Transform2D) -> void:
	var leaf := PackedVector2Array([Vector2(0.0, -0.22), Vector2(0.12, -0.46), Vector2(0.42, -0.46), Vector2(0.26, -0.24)])
	var leaf_left := PackedVector2Array([Vector2(0.0, -0.22), Vector2(-0.3, -0.24), Vector2(-0.4, -0.44), Vector2(-0.12, -0.42)])
	_shape(canvas, to, leaf, Color(0.42, 0.62, 0.24))
	_shape(canvas, to, leaf_left, Color(0.33, 0.53, 0.22))
	for berry: Vector2 in [Vector2(-0.22, -0.02), Vector2(0.22, 0.0), Vector2(0.0, 0.24)]:
		_dot(canvas, to, berry, 0.265, INK)
		_dot(canvas, to, berry, 0.225, Color(0.78, 0.14, 0.27))
		_dot(canvas, to, berry + Vector2(-0.07, -0.08), 0.075, Color(1.0, 0.62, 0.6))


static func _paint_honeycomb(canvas: CanvasItem, to: Transform2D) -> void:
	for cell: Vector2 in [Vector2(0.0, -0.24), Vector2(-0.225, 0.14), Vector2(0.225, 0.14)]:
		_shape(canvas, to, _hexagon(cell, 0.26), Color(0.86, 0.5, 0.12))
		canvas.draw_colored_polygon(to * _hexagon(cell, 0.165), Color(1.0, 0.77, 0.26))
		_dot(canvas, to, cell + Vector2(-0.05, -0.06), 0.045, Color(1.0, 0.95, 0.72))
	_dot(canvas, to, Vector2(0.225, 0.42), 0.085, INK)
	_dot(canvas, to, Vector2(0.225, 0.42), 0.055, Color(1.0, 0.77, 0.26))


static func _paint_glowcap(canvas: CanvasItem, to: Transform2D) -> void:
	_shape(canvas, to, PackedVector2Array([Vector2(-0.13, 0.0), Vector2(0.13, 0.0), Vector2(0.17, 0.46), Vector2(-0.17, 0.46)]),
			Color(0.93, 0.88, 0.76))
	var cap := PackedVector2Array()
	for i: int in 13:
		cap.append(Vector2(0.0, 0.08) + Vector2.from_angle(PI + PI * i / 12.0) * Vector2(0.47, 0.54))
	_shape(canvas, to, cap, Color(0.17, 0.55, 0.66))
	for spot: Vector3 in [Vector3(-0.22, -0.1, 0.065), Vector3(0.04, -0.27, 0.085), Vector3(0.24, -0.07, 0.06)]:
		_dot(canvas, to, Vector2(spot.x, spot.y), spot.z, Color(0.68, 1.0, 0.92))


static func _hexagon(centre: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in 6:
		points.append(centre + Vector2.from_angle(PI / 6.0 + TAU * i / 6.0) * radius)
	return points


static func _dot(canvas: CanvasItem, to: Transform2D, at: Vector2, radius: float, color: Color) -> void:
	canvas.draw_circle(to * at, radius * to.get_scale().x, color, true, -1.0, true)


static func _shape(canvas: CanvasItem, to: Transform2D, points: PackedVector2Array, color: Color) -> void:
	canvas.draw_colored_polygon(to * points, color)
	canvas.draw_polyline(_closed(to * points), INK, maxf(1.0, 0.05 * to.get_scale().x), true)


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var line: PackedVector2Array = points.duplicate()
	line.append(points[0])
	return line

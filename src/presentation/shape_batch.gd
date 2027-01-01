class_name ShapeBatch
extends RefCounted

## Collects many small filled shapes and draws them as one triangle list, so a flock of
## birds costs one draw call instead of a hundred (ADR-0050). Every shape has a soft
## edge of its own, since 2D has no anti-aliasing. Shapes cover each other in the order
## they are added.
##
## Example (in a CanvasItem):
##     func _draw() -> void:
##         var batch := ShapeBatch.new()
##         batch.ellipse(Vector2.ZERO, Vector2(9, 6), Color.BROWN)
##         batch.flush(self)

## Width of the soft edge, px.
const SOFT_PX: float = 0.9
const ROUND_STEPS: int = 16

## Applied to every point as it is added: poses a whole body (squash, tilt).
var pose: Transform2D = Transform2D.IDENTITY

var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


## `steps`: corners around the edge; raise it for shapes wider than about 20 px.
func ellipse(center: Vector2, radii: Vector2, color: Color, steps: int = ROUND_STEPS) -> void:
	var points := PackedVector2Array()
	for i: int in steps:
		var a: float = TAU * float(i) / steps
		points.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	polygon(points, color)


func circle(center: Vector2, radius: float, color: Color) -> void:
	ellipse(center, Vector2(radius, radius), color)


## A straight bar with square ends.
func line(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	var side: Vector2 = (to - from).normalized().orthogonal() * width * 0.5
	polygon(PackedVector2Array([from - side, to - side, to + side, from + side]), color)


## A line through `points`, back to the first one if `closed`. Seamless, so a
## see-through colour stays even.
func polyline(points: PackedVector2Array, color: Color, width: float, closed: bool = false) -> void:
	var path: PackedVector2Array = pose * points
	var n: int = path.size()
	if n < 2:
		return
	var half: float = width * 0.5 * pose.get_scale().x
	var clear := Color(color, 0.0)
	var first: int = _points.size()
	for i: int in n:
		var before: Vector2 = path[i] - path[(i + n - 1) % n] if closed or i > 0 else path[1] - path[0]
		var after: Vector2 = path[(i + 1) % n] - path[i] if closed or i < n - 1 else before
		var side: Vector2 = before.normalized().orthogonal()
		var middle: Vector2 = (side + after.normalized().orthogonal()).normalized()
		if middle == Vector2.ZERO:
			middle = side
		middle /= maxf(middle.dot(side), 0.34)
		_points.append_array([path[i] + middle * (half + SOFT_PX), path[i] + middle * half,
				path[i] - middle * half, path[i] - middle * (half + SOFT_PX)])
		_colors.append_array([clear, color, color, clear])
	for i: int in (n if closed else n - 1):
		var a: int = first + i * 4
		var b: int = first + ((i + 1) % n) * 4
		for k: int in 3:
			_indices.append_array([a + k, b + k, a + k + 1, b + k, b + k + 1, a + k + 1])


## Part of an ellipse's edge, from angle `from` to `to` (radians).
func arc(center: Vector2, radii: Vector2, from: float, to: float, steps: int, color: Color, width: float) -> void:
	var closed: bool = absf(to - from) >= TAU
	var points := PackedVector2Array()
	for i: int in (steps if closed else steps + 1):
		var a: float = lerpf(from, to, float(i) / steps)
		points.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	polyline(points, color, width, closed)


## A filled polygon, dented or not, with an outline of `border` px around it if asked.
func polygon(points: PackedVector2Array, color: Color, border: float = 0.0, border_color: Color = Color.BLACK) -> void:
	if border > 0.0:
		polygon(_grown(points, border), border_color)
	var shape: PackedVector2Array = pose * points
	var inner: PackedInt32Array = Geometry2D.triangulate_polygon(shape)
	if inner.is_empty():
		return  # flat to the eye: no area left to fill
	var outer: PackedVector2Array = _grown(shape, SOFT_PX)
	var first: int = _points.size()
	var n: int = shape.size()
	var clear := Color(color, 0.0)
	for i: int in n:
		_points.append(shape[i])
		_colors.append(color)
	for i: int in n:
		_points.append(outer[i])
		_colors.append(clear)
	for i: int in inner:
		_indices.append(first + i)
	for i: int in n:
		var j: int = (i + 1) % n
		_indices.append_array([first + i, first + j, first + n + i, first + j, first + n + j, first + n + i])


## Draws everything collected on `item`, from inside its _draw(), and starts over.
func flush(item: CanvasItem) -> void:
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), _indices, _points, _colors)
	_points.clear()
	_colors.clear()
	_indices.clear()


func triangle_count() -> int:
	return _indices.size() / 3


## `points` pushed out by `by` px. Sharp tips move at most three times that.
static func _grown(points: PackedVector2Array, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n: int = points.size()
	var area: float = 0.0
	for i: int in n:
		area += points[i].cross(points[(i + 1) % n])
	var way: float = -by if area > 0.0 else by
	for i: int in n:
		var before: Vector2 = (points[i] - points[(i + n - 1) % n]).normalized().orthogonal()
		var after: Vector2 = (points[(i + 1) % n] - points[i]).normalized().orthogonal()
		var middle: Vector2 = (before + after).normalized()
		out.append(points[i] - middle * way / maxf(middle.dot(after), 0.34) if middle != Vector2.ZERO else points[i])
	return out

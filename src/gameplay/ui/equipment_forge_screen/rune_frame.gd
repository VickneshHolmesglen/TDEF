class_name RuneFrame
extends Control

## A rune as an object, framed by where it came from (equipment-forge.md, "Rune
## iconography"): a chipped stone tablet for Constellation, a card on a stand
## for Tarot, a round medallion for Menagerie. The three differ by outline, so
## the source reads without colour.
##
## A frame is a list of flat polygons one unit high around its centre. The same
## list cut into wedges is what flies apart when the rune is used, so paint()
## and paint_broken() always match.
##
## Example:
##     var icon := RuneFrame.new()
##     icon.source = "tarot"
##     RuneFrame.paint(self, "tarot", centre, 64.0)   # from any _draw()

const CONSTELLATION: String = "constellation"
const TAROT: String = "tarot"
const MENAGERIE: String = "menagerie"

const INK: Color = Color(0.06, 0.05, 0.08)
const AMBER: Color = Color(0.96, 0.62, 0.16)
const LIT: Color = Color(1.0, 0.90, 0.62)
## What comes out of a broken rune, by source.
const ESSENCE: Dictionary[String, Color] = {
	CONSTELLATION: Color(1.0, 0.78, 0.36),
	TAROT: Color(0.70, 0.52, 1.0),
	MENAGERIE: Color(0.66, 0.80, 0.66),
}
## Where the cracks run, in shares of a full turn; uneven on purpose.
const CRACKS: PackedFloat32Array = [0.03, 0.17, 0.29, 0.46, 0.58, 0.74, 0.88]
## Smaller slivers are dropped: they can't be triangulated and aren't seen.
const MIN_SHARD_AREA: float = 0.0006

static var _layers_by_source: Dictionary[String, Array] = {}
static var _shards_by_source: Dictionary[String, Array] = {}

## "constellation", "tarot" or "menagerie"; anything else draws the tablet.
var source: String = CONSTELLATION:
	set(value):
		source = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	paint(self, source, size / 2.0, size.y)


## The colour of the essence a rune of `rune_source` holds.
static func essence_color(rune_source: String) -> Color:
	return ESSENCE.get(rune_source, ESSENCE[CONSTELLATION])


## Draws a whole rune, `height` px tall, leaning by `turn` radians.
static func paint(canvas: CanvasItem, rune_source: String, centre: Vector2, height: float, turn: float = 0.0, alpha: float = 1.0) -> void:
	var place := Transform2D(turn, Vector2(height, height), 0.0, centre)
	for layer: Dictionary in _layers(rune_source):
		_paint_layer(canvas, layer, place, alpha)


## Draws the rune in pieces; `progress` runs from 0 (whole) to 1 (gone).
static func paint_broken(canvas: CanvasItem, rune_source: String, centre: Vector2, height: float, progress: float) -> void:
	var out: float = 1.0 - pow(1.0 - progress, 2.5)
	for shard: Dictionary in _shards(rune_source):
		var heading: Vector2 = shard["heading"]
		var pivot: Vector2 = heading * 0.25
		var shrink: float = height * (1.0 - 0.55 * progress)
		var at: Vector2 = centre + (pivot + heading * out * 1.35 + Vector2(0.0, 1.5 * progress * progress)) * height
		var place := Transform2D(float(shard["spin"]) * out, Vector2(shrink, shrink), 0.0, at).translated_local(-pivot)
		for layer: Dictionary in shard["layers"]:
			_paint_layer(canvas, layer, place, 1.0 - smoothstep(0.55, 1.0, progress))


static func _paint_layer(canvas: CanvasItem, layer: Dictionary, place: Transform2D, alpha: float) -> void:
	var points: PackedVector2Array = place * (layer["points"] as PackedVector2Array)
	var color: Color = layer["color"]
	color.a *= alpha
	canvas.draw_colored_polygon(points, color)
	points.append(points[0])
	canvas.draw_polyline(points, color, 1.0, true)


static func _layers(rune_source: String) -> Array:
	if not _layers_by_source.has(rune_source):
		match rune_source:
			TAROT:
				_layers_by_source[rune_source] = _card()
			MENAGERIE:
				_layers_by_source[rune_source] = _medallion()
			_:
				_layers_by_source[rune_source] = _tablet()
	return _layers_by_source[rune_source]


## The frame cut along CRACKS: {heading, spin, layers} per piece.
static func _shards(rune_source: String) -> Array:
	if _shards_by_source.has(rune_source):
		return _shards_by_source[rune_source]
	var shards: Array[Dictionary] = []
	for i: int in CRACKS.size():
		var from: float = CRACKS[i] * TAU
		var to: float = (CRACKS[(i + 1) % CRACKS.size()] + (1.0 if i == CRACKS.size() - 1 else 0.0)) * TAU
		var wedge := PackedVector2Array([Vector2.ZERO, Vector2.from_angle(from) * 2.0, Vector2.from_angle(to) * 2.0])
		var pieces: Array[Dictionary] = []
		for layer: Dictionary in _layers(rune_source):
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(layer["points"], wedge):
				if _area(piece) >= MIN_SHARD_AREA:
					pieces.append({"points": piece, "color": layer["color"]})
		shards.append({"heading": Vector2.from_angle((from + to) / 2.0), "spin": 2.6 if i % 2 == 0 else -3.4, "layers": pieces})
	_shards_by_source[rune_source] = shards
	return shards


static func _area(points: PackedVector2Array) -> float:
	var sum: float = 0.0
	for i: int in points.size():
		sum += points[i].cross(points[(i + 1) % points.size()])
	return absf(sum) / 2.0


# --- The three frames ----------------------------------------------------------

static func _tablet() -> Array[Dictionary]:
	var edge := PackedVector2Array([Vector2(-0.30, -0.40), Vector2(-0.05, -0.50), Vector2(0.22, -0.42),
			Vector2(0.35, -0.18), Vector2(0.28, 0.08), Vector2(0.35, 0.32), Vector2(0.12, 0.50),
			Vector2(-0.18, 0.45), Vector2(-0.36, 0.22), Vector2(-0.29, -0.02)])
	var stone: PackedVector2Array = Transform2D(0.0, Vector2(0.86, 0.90), 0.0, Vector2.ZERO) * edge
	var out: Array[Dictionary] = [
		{"points": edge, "color": INK},
		{"points": stone, "color": Color(0.50, 0.47, 0.47)},
		{"points": PackedVector2Array([stone[0], stone[1], stone[2], Vector2(0.02, -0.26), Vector2(-0.14, -0.04), stone[9]]), "color": Color(0.67, 0.64, 0.61)},
		{"points": PackedVector2Array([stone[4], stone[5], stone[6], stone[7], Vector2(0.06, 0.28)]), "color": Color(0.34, 0.32, 0.35)},
	]
	var stars := PackedVector2Array([Vector2(-0.14, -0.27), Vector2(0.13, -0.11), Vector2(-0.10, 0.09), Vector2(0.12, 0.28)])
	_stroke(out, stars, 0.13, Color(0.17, 0.11, 0.09))
	_stroke(out, stars, 0.055, AMBER)
	for star: Vector2 in stars:
		out.append({"points": _diamond(star, Vector2(0.068, 0.068)), "color": LIT})
	return out


static func _card() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"points": _quad(-0.29, -0.50, 0.29, 0.42), "color": INK},
		{"points": _quad(-0.25, -0.465, 0.25, 0.40), "color": Color(0.91, 0.85, 0.71)},
		{"points": PackedVector2Array([Vector2(0.25, -0.465), Vector2(0.25, 0.40), Vector2(0.13, 0.40)]), "color": Color(0.77, 0.68, 0.53)},
		{"points": _quad(-0.18, -0.39, 0.18, 0.28), "color": Color(0.27, 0.17, 0.44)},
		{"points": PackedVector2Array([Vector2(-0.18, -0.39), Vector2(0.18, -0.39), Vector2(-0.18, 0.06)]), "color": Color(0.38, 0.26, 0.60)},
	]
	var star := PackedVector2Array()
	for i: int in 8:
		star.append(Vector2(0.0, -0.055) + Vector2.from_angle(TAU * float(i) / 8.0 - PI / 2.0) * (0.17 if i % 2 == 0 else 0.06))
	out.append({"points": star, "color": Color(0.97, 0.80, 0.36)})
	out.append({"points": _diamond(Vector2(0.0, 0.20), Vector2(0.035, 0.035)), "color": Color(0.97, 0.80, 0.36)})
	out.append({"points": PackedVector2Array([Vector2(-0.40, 0.50), Vector2(-0.31, 0.29), Vector2(0.31, 0.29), Vector2(0.40, 0.50)]), "color": INK})
	out.append({"points": PackedVector2Array([Vector2(-0.35, 0.47), Vector2(-0.28, 0.33), Vector2(0.28, 0.33), Vector2(0.35, 0.47)]), "color": Color(0.47, 0.29, 0.17)})
	out.append({"points": PackedVector2Array([Vector2(-0.30, 0.375), Vector2(-0.28, 0.33), Vector2(0.28, 0.33), Vector2(0.30, 0.375)]), "color": Color(0.66, 0.44, 0.26)})
	return out


static func _medallion() -> Array[Dictionary]:
	var middle := Vector2(0.0, 0.10)
	var bone := Color(0.72, 0.70, 0.64)
	var out: Array[Dictionary] = [
		{"points": _disc(Vector2(0.0, -0.37), 0.13, 10), "color": INK},
		{"points": _disc(Vector2(0.0, -0.37), 0.09, 10), "color": Color(0.50, 0.45, 0.38)},
		{"points": _disc(Vector2(0.0, -0.37), 0.045, 8), "color": INK},
		{"points": _disc(middle, 0.40, 24), "color": INK},
		{"points": _disc(middle, 0.365, 24), "color": Color(0.50, 0.45, 0.38)},
		{"points": _disc(middle + Vector2(-0.02, -0.02), 0.32, 24), "color": Color(0.60, 0.55, 0.47)},
		{"points": _disc(middle, 0.28, 20), "color": Color(0.29, 0.31, 0.32)},
		{"points": _disc(middle + Vector2(0.0, 0.085), 0.105, 12), "color": bone},
	]
	for toe: Vector2 in [Vector2(-0.145, -0.03), Vector2(-0.055, -0.115), Vector2(0.055, -0.115), Vector2(0.145, -0.03)]:
		out.append({"points": _disc(middle + toe, 0.047, 8), "color": bone})
	return out


static func _quad(left: float, top: float, right: float, bottom: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(left, top), Vector2(right, top), Vector2(right, bottom), Vector2(left, bottom)])


static func _diamond(centre: Vector2, half: Vector2) -> PackedVector2Array:
	return PackedVector2Array([centre + Vector2(0.0, -half.y), centre + Vector2(half.x, 0.0),
			centre + Vector2(0.0, half.y), centre + Vector2(-half.x, 0.0)])


static func _disc(centre: Vector2, radius: float, corners: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in corners:
		points.append(centre + Vector2.from_angle(TAU * float(i) / float(corners)) * radius)
	return points


## Adds the line through `points` as one quad per stretch.
static func _stroke(out: Array[Dictionary], points: PackedVector2Array, width: float, color: Color) -> void:
	for i: int in points.size() - 1:
		var side: Vector2 = (points[i + 1] - points[i]).orthogonal().normalized() * width / 2.0
		out.append({"points": PackedVector2Array([points[i] + side, points[i + 1] + side, points[i + 1] - side, points[i] - side]), "color": color})

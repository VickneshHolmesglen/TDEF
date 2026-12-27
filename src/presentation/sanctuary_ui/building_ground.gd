class_name BuildingGround
extends Control

## Seats a Sanctuary building's flat art on the 3D ground (ADR-0046).
##
## The art stands on a drawn plinth, seen from above, so its lowest pixel is only the
## plinth's front corner. A round shadow at that corner hangs below the building and
## makes it float. This reads the art's real lower outline instead and lays along it:
##   - behind the art (draw_behind): trodden earth, a dark contact shadow under the
##     plinth and the building's own shadow falling away from the sun;
##   - in front of it (this node's own drawing): grass growing over the plinth's edge.
##
## Example:
##   _ground.set_art(_art.texture, fit_rect)      # on a tier change
##   BuildingGround.draw_behind(self, _ground)    # first thing in the view's _draw()

## Columns the outline is sampled at.
const SAMPLES: int = 28
## How far up from the lowest pixel the outline still counts as the base, as a share
## of the art's width (a plinth seen at 50 degrees is about half as deep as wide).
const BASE_DEPTH: float = 0.42
const EARTH: Color = Color(0.29, 0.23, 0.14, 0.85)
const CONTACT: Color = Color(0.07, 0.06, 0.1, 0.62)
const CAST: Color = Color(0.07, 0.07, 0.14, 0.3)
## The cast shadow's lean and length per px of height: up and to the right, like the
## shadows of the town's trees.
const CAST_LEAN: Vector2 = Vector2(0.5, -0.26)
const BLADE_COLORS: Array[Color] = [Color(0.27, 0.34, 0.15), Color(0.35, 0.42, 0.19), Color(0.44, 0.5, 0.24)]
const BLADE_STEP: float = 2.6

static var _soft: GradientTexture2D = null

var _texture: Texture2D = null
var _fit: Rect2 = Rect2()
var _base: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	name = "GroundEdge"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The art as drawn: `texture` stretched over `fit` (local px). Null clears it.
func set_art(texture: Texture2D, fit: Rect2) -> void:
	_texture = texture
	_fit = fit
	_base = PackedVector2Array()
	if texture != null:
		var image: Image = texture.get_image()
		if image != null:
			if image.is_compressed():
				image.decompress()
			_base = base_outline(image)
			for i: int in _base.size():
				_base[i] = fit.position + _base[i] * fit.size / Vector2(image.get_size())
	queue_redraw()


## Lower outline of the art's plinth in image px, left to right; empty for empty art.
static func base_outline(image: Image) -> PackedVector2Array:
	var used: Rect2i = image.get_used_rect()
	var points := PackedVector2Array()
	if used.size.x < 2:
		return points
	var top: int = maxi(used.position.y, used.end.y - ceili(used.size.x * BASE_DEPTH))
	for i: int in SAMPLES + 1:
		var x: int = mini(used.position.x + roundi(float(used.size.x) * i / SAMPLES), used.end.x - 1)
		for y: int in range(used.end.y - 1, top - 1, -1):
			if image.get_pixel(x, y).a > 0.5:
				points.append(Vector2(x, y + 1))
				break
	return points


## Earth, contact shadow and cast shadow of `ground`'s art, drawn onto its host.
static func draw_behind(ci: CanvasItem, ground: BuildingGround) -> void:
	if ground._base.size() < 3:
		return
	var box: Rect2 = ground.base_rect()
	# The building's own shape laid over on the ground, turning about its base line.
	var foot: float = box.get_center().y
	ci.draw_set_transform_matrix(Transform2D(Vector2.RIGHT, -CAST_LEAN, Vector2(CAST_LEAN.x * foot, foot + CAST_LEAN.y * foot)))
	# Black out the art's own colours; only its shape is wanted.
	ci.draw_texture_rect(ground._texture, ground._fit, false, CAST)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_soft(ci, box.grow_individual(box.size.x * 0.24, box.size.y * 0.55, box.size.x * 0.24, box.size.y * 0.42), EARTH)
	_draw_soft(ci, box.grow_individual(box.size.x * 0.12, box.size.y * 0.25, box.size.x * 0.17, box.size.y * 0.3), CONTACT)


## Bounds of the plinth's lower outline, local px.
func base_rect() -> Rect2:
	var box := Rect2(_base[0], Vector2.ZERO) if not _base.is_empty() else Rect2()
	for p: Vector2 in _base:
		box = box.expand(p)
	return box


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_base.size() * 31 + int(_fit.size.x))
	for i: int in range(1, _base.size()):
		var from: Vector2 = _base[i - 1]
		var to: Vector2 = _base[i]
		var steps: int = maxi(1, roundi(from.distance_to(to) / BLADE_STEP))
		for s: int in steps:
			if rng.randf() < 0.3:
				continue  # gaps, so it reads as tufts and not as a fringe
			var root: Vector2 = from.lerp(to, (s + rng.randf()) / steps) + Vector2(0.0, rng.randf_range(0.5, 2.5))
			var tip: Vector2 = root + Vector2(rng.randf_range(-2.0, 2.0), -rng.randf_range(2.5, 5.5))
			draw_colored_polygon(PackedVector2Array([root + Vector2(-0.9, 0), tip, root + Vector2(0.9, 0)]),
					BLADE_COLORS[rng.randi() % BLADE_COLORS.size()])


static func _draw_soft(ci: CanvasItem, box: Rect2, color: Color) -> void:
	if _soft == null:
		var fade := Gradient.new()
		fade.set_color(0, Color.WHITE)
		fade.set_color(1, Color(1, 1, 1, 0))
		fade.add_point(0.55, Color(1, 1, 1, 0.85))
		_soft = GradientTexture2D.new()
		_soft.gradient = fade
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
	ci.draw_texture_rect(_soft, box, false, color)

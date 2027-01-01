class_name BuildTileMarks
extends Node2D

## Everything the build palette's tiles have in common: role badges, trap pictures, prices,
## keys and NEW tags on top, and the plain faces (`faces`) underneath. Drawn for all tiles at
## once, kind by kind, they cost four draw calls instead of about six per tile (ADR-0050,
## slice 2).
##
## Add `faces` to the tiles' container before the tiles and this node after them: a
## container does not lay out a Node2D, yet its scroll area still clips it. Both follow
## each tile's place and scale.
##
## Example:
##   marks.set_tile(button, {role = "fire", price = "10g"})
##   marks.set_price_color(button, Color.RED)

const PRICE_SIZE: int = 13
const NEW_SIZE: int = 11
const OUTLINE_PX: int = 5
const OUTLINE_COLOR: Color = Color(0.1, 0.07, 0.03)
const NEW_COLOR: Color = Color(1.0, 0.85, 0.35)
const KEY_COLOR: Color = Color(0.78, 0.86, 1.0)
const PRICE_RIGHT_PX: float = 3.0
const PRICE_BOTTOM_PX: float = 4.0
const TRAP_DISABLED: Color = Color(1.0, 1.0, 1.0, 0.4)  ## matches a disabled Button's icon

const FACE_RADIUS: float = 4.0
const FACE_COLOR: Color = Color(0.13, 0.14, 0.17, 0.96)
const FACE_DISABLED_COLOR: Color = Color(0.13, 0.14, 0.17, 0.7)

## The faces of idle and disabled tiles. A hovered or pressed tile draws its own.
var faces := Node2D.new()
## Tile -> {role, trap, price, new_tag, key: String; price_color: Color}. Empty text = not drawn.
var _tiles: Dictionary[Button, Dictionary] = {}
var _poses: Dictionary[Button, Transform2D] = {}  # where each tile was last drawn


func _init() -> void:
	faces.name = "TileFaces"
	faces.draw.connect(_draw_faces)


## Follows tiles that grow, bounce or shake (ButtonFeedbackBinder).
func _process(_delta: float) -> void:
	for button: Button in _tiles:
		var pose: Transform2D = button.get_transform()
		if _poses.get(button) != pose:
			_poses[button] = pose
			refresh()


## Redraws after the tiles moved.
func refresh() -> void:
	queue_redraw()
	faces.queue_redraw()


func set_tile(button: Button, mark: Dictionary) -> void:
	_tiles[button] = mark
	button.draw.connect(refresh)  # a tile changing state changes its face and trap picture
	refresh()


func set_price_color(button: Button, color: Color) -> void:
	_tiles[button][&"price_color"] = color
	queue_redraw()


## What a tile shows.
func mark_of(button: Button) -> Dictionary:
	return _tiles.get(button, {})


func _draw_faces() -> void:
	var batch := ShapeBatch.new()
	for button: Button in _tiles:
		var mode: BaseButton.DrawMode = button.get_draw_mode()
		if not button.visible or (mode != BaseButton.DRAW_NORMAL and mode != BaseButton.DRAW_DISABLED):
			continue
		batch.pose = button.get_transform()
		var r: float = FACE_RADIUS
		var inner := Rect2(Vector2.ZERO, button.size).grow(-r)
		var points := PackedVector2Array()
		var corners: Array[Vector2] = [inner.end, Vector2(inner.position.x, inner.end.y), inner.position, Vector2(inner.end.x, inner.position.y)]
		for k: int in 4:
			for step: int in 5:
				points.append(corners[k] + Vector2.from_angle(PI * 0.5 * (float(k) + step / 4.0)) * r)
		batch.polygon(points, FACE_DISABLED_COLOR if mode == BaseButton.DRAW_DISABLED else FACE_COLOR)
	batch.flush(faces)


func _draw() -> void:
	var batch := ShapeBatch.new()
	for button: Button in _tiles:
		if not button.visible:
			continue
		var mark: Dictionary = _tiles[button]
		batch.pose = button.get_transform()
		var trap: String = mark.get(&"trap", "")
		if trap != "":
			TrapPicture.add_to(batch, trap, button.size * 0.5, TRAP_DISABLED if button.disabled else Color.WHITE)
		var role: String = mark.get(&"role", "")
		if role != "":
			BuildTileBadge.add_to(batch, role, Vector2(button.size.x - BuildTileBadge.RADIUS - 1.0, BuildTileBadge.RADIUS + 1.0))
	batch.flush(self)
	_draw_texts(true)
	_draw_texts(false)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## All outlines first, then all letters: text of one kind and size shares a draw.
func _draw_texts(outline: bool) -> void:
	for kind: StringName in [&"price", &"new_tag", &"key"]:
		for button: Button in _tiles:
			var text: String = _tiles[button].get(kind, "")
			if text == "" or not button.visible:
				continue
			var font: Font = button.get_theme_font(&"font", &"Label")
			var font_size: int = PRICE_SIZE if kind == &"price" else NEW_SIZE
			var at := Vector2(3.0, font.get_ascent(font_size) - 2.0)
			if kind == &"new_tag" and _tiles[button].get(&"key", "") != "":
				at.y += NEW_SIZE  # below the key
			elif kind == &"price":
				at = Vector2(button.size.x - PRICE_RIGHT_PX - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x,
						button.size.y - font.get_descent(font_size) - PRICE_BOTTOM_PX).round()
			draw_set_transform_matrix(button.get_transform())
			if outline:
				draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, OUTLINE_PX, OUTLINE_COLOR)
			else:
				draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
						_text_color(button, kind))


func _text_color(button: Button, kind: StringName) -> Color:
	match kind:
		&"new_tag": return NEW_COLOR
		&"key": return KEY_COLOR
	return _tiles[button].get(&"price_color", Color.WHITE)

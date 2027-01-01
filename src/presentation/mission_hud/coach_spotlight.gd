class_name CoachSpotlight
extends Node2D

## A breathing gold frame round the thing the tutorial talks about, with a bouncing arrow
## above a spot on the map. Screen space, drawn over the HUD, takes no input. Reduce
## Motion keeps it still.
##
## Example: spotlight.point_at(ready_button.get_global_rect())

const COLOR: Color = Color(1.0, 0.84, 0.36)
const OUTLINE: Color = Color(0.08, 0.05, 0.02, 0.75)
const FILL: Color = Color(1.0, 0.84, 0.36, 0.16)
const MARGIN: float = 4.0
const BREATH_PX: float = 4.0
const BREATHS_PER_SECOND: float = 0.9
const ARROW: float = 13.0
const ARROW_GAP: float = 8.0

var _rect: Rect2 = Rect2()
var _arrow: bool = false
var _time: float = 0.0


func _ready() -> void:
	top_level = true  # screen coordinates, whatever card it belongs to
	visible = false


## Frames `rect` (screen px). `arrow` is for spots on the map, which get a faint fill too.
## An empty rect hides the frame.
func point_at(rect: Rect2, arrow: bool = false) -> void:
	_rect = rect
	_arrow = arrow
	visible = rect.has_area()
	queue_redraw()


func get_rect_shown() -> Rect2:
	return _rect


func _process(delta: float) -> void:
	if visible and not ReduceMotion.enabled():
		_time += CoachCard.real_seconds(delta)
		queue_redraw()


func _draw() -> void:
	var breath: float = 0.5 + 0.5 * sin(_time * TAU * BREATHS_PER_SECOND)
	var frame: Rect2 = _rect.grow(MARGIN + BREATH_PX * breath)
	if _arrow:
		draw_rect(_rect, FILL)
	draw_rect(frame, OUTLINE, false, 7.0)
	draw_rect(frame, COLOR, false, 3.0)
	if not _arrow:
		return
	var tip := Vector2(frame.get_center().x, frame.position.y - ARROW_GAP * (0.5 + breath))
	var arrow := PackedVector2Array([tip, tip + Vector2(-ARROW, -ARROW * 1.3), tip + Vector2(ARROW, -ARROW * 1.3)])
	draw_colored_polygon(arrow, COLOR)
	arrow.append(tip)
	draw_polyline(arrow, OUTLINE, 2.0, true)

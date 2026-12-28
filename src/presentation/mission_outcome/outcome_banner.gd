class_name OutcomeBanner
extends Control

## The ribbon behind the title of the mission outcome screen. A win unrolls gold
## cloth with a glint running over it; a loss drops a torn, dark red one that
## bounces and hangs crooked. Drawn, and wider than the title it sits behind.
##
## Example:
##   var banner: OutcomeBanner = OutcomeBanner.attach_to(title_label)
##   banner.bright = true
##   banner.time = 0.2   # half unrolled; UNROLL_SECONDS and later = at rest

const UNROLL_SECONDS: float = 0.45
const GLINT_SECONDS: float = 0.6
## How far the cloth reaches past the title on each side, and its tails past that.
const OVERHANG_PX: float = 34.0
const TAIL_PX: float = 46.0
const TAIL_DROP_PX: float = 12.0
const NOTCH_PX: float = 16.0
const FALL_PX: float = 150.0
const CROOKED: float = -0.022
const TEAR_STEPS: int = 26
const TEAR_PX: float = 7.0

const GOLD_TOP: Color = Color(1.0, 0.86, 0.45)
const GOLD_BOTTOM: Color = Color(0.86, 0.56, 0.18)
const GOLD_INK: Color = Color(0.27, 0.14, 0.05)
const RED_TOP: Color = Color(0.5, 0.13, 0.13)
const RED_BOTTOM: Color = Color(0.27, 0.06, 0.09)
const RED_INK: Color = Color(0.93, 0.84, 0.74)

## True for a win: gold cloth. False for a loss: torn red cloth.
var bright: bool = true:
	set(value):
		bright = value
		queue_redraw()
## Seconds since the banner started to appear.
var time: float = INF:
	set(value):
		time = value
		queue_redraw()


## Puts a banner behind `title`, which must not clip its children.
static func attach_to(title: Label) -> OutcomeBanner:
	var banner := OutcomeBanner.new()
	banner.name = "Banner"
	banner.show_behind_parent = true
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return banner


## Colour of the lettering that reads on the cloth.
func ink() -> Color:
	return GOLD_INK if bright else RED_INK


## Share of the full width unrolled after `seconds`: 0, a little past 1, then 1.
static func unroll(seconds: float) -> float:
	if seconds <= 0.0:
		return 0.0
	if seconds >= UNROLL_SECONDS:
		return 1.0
	var back: float = seconds / UNROLL_SECONDS - 1.0
	return 1.0 + 2.2 * back * back * back + 1.2 * back * back


## Pixels above its place after `seconds`: falls, bounces twice, rests at 0.
static func drop(seconds: float) -> float:
	if seconds >= UNROLL_SECONDS:
		return 0.0
	return FALL_PX * (1.0 - Tween.interpolate_value(0.0, 1.0, maxf(seconds, 0.0), UNROLL_SECONDS,
			Tween.TRANS_BOUNCE, Tween.EASE_OUT) as float)


func _draw() -> void:
	var half: float = size.x * 0.5 + OVERHANG_PX
	if bright:
		half *= unroll(time)
		draw_set_transform(size * 0.5)
	else:
		draw_set_transform(size * 0.5 + Vector2.UP * drop(time), CROOKED)
	if half < 1.0:
		return
	var top: Color = GOLD_TOP if bright else RED_TOP
	var bottom: Color = GOLD_BOTTOM if bright else RED_BOTTOM
	var up: float = -size.y * 0.5
	var down: float = size.y * 0.5
	for side: float in [-1.0, 1.0]:
		_draw_tail(side, half, up, down, top.darkened(0.3), bottom.darkened(0.3))
	_draw_cloth(Rect2(-half + 4.0, up + 6.0, half * 2.0, size.y), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.35))
	_draw_cloth(Rect2(-half, up, half * 2.0, size.y), top, bottom)
	var trim: Color = Color(1.0, 0.96, 0.75, 0.9) if bright else Color(0.75, 0.42, 0.3, 0.7)
	draw_line(Vector2(-half, up + 5.0), Vector2(half, up + 5.0), trim, 2.0)
	if bright:
		draw_line(Vector2(-half, down - 5.0), Vector2(half, down - 5.0), Color(GOLD_INK, 0.45), 2.0)
		_draw_glint(half, up, down)


## The end of the ribbon, folded back behind it: a swallowtail and its fold.
func _draw_tail(side: float, half: float, up: float, down: float, top: Color, bottom: Color) -> void:
	var inner: float = side * (half - 22.0)
	var outer: float = side * (half + TAIL_PX * clampf(half / (size.x * 0.5), 0.0, 1.0))
	var middle: float = (up + down) * 0.5 + TAIL_DROP_PX
	draw_polygon(PackedVector2Array([
			Vector2(inner, up + TAIL_DROP_PX), Vector2(outer, up + TAIL_DROP_PX),
			Vector2(outer - side * NOTCH_PX, middle),
			Vector2(outer, down + TAIL_DROP_PX), Vector2(inner, down + TAIL_DROP_PX)]),
			PackedColorArray([top, top, top.lerp(bottom, 0.5), bottom, bottom]))
	draw_colored_polygon(PackedVector2Array([
			Vector2(inner, down), Vector2(side * half, down), Vector2(inner, down + TAIL_DROP_PX)]),
			bottom.darkened(0.5))


## The front of the ribbon. Whole for a win; for a loss its lower edge is torn.
func _draw_cloth(rect: Rect2, top: Color, bottom: Color) -> void:
	if bright:
		draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
				rect.end, Vector2(rect.position.x, rect.end.y)]), PackedColorArray([top, top, bottom, bottom]))
		return
	# Strips, so a ragged edge can never make a polygon the engine cannot fill.
	var step: float = rect.size.x / TEAR_STEPS
	for i: int in TEAR_STEPS:
		var x: float = rect.position.x + step * i
		draw_polygon(PackedVector2Array([Vector2(x, rect.position.y), Vector2(x + step, rect.position.y),
				Vector2(x + step, rect.end.y - tear(i + 1)), Vector2(x, rect.end.y - tear(i))]),
				PackedColorArray([top, top, bottom, bottom]))


## Depth of the tear at step `i`: the same every time, with two long rips.
static func tear(i: int) -> float:
	var depth: float = TEAR_PX * (0.5 + 0.5 * sin(i * 2.7) * cos(i * 1.3))
	return depth + (TEAR_PX * 2.0 if i == 5 or i == 19 else 0.0)


## A slanted streak of light that crosses the cloth once, right after it unrolled.
func _draw_glint(half: float, up: float, down: float) -> void:
	var share: float = (time - UNROLL_SECONDS) / GLINT_SECONDS
	if share <= 0.0 or share >= 1.0:
		return
	var x: float = lerpf(-half, half - 60.0, share)
	draw_colored_polygon(PackedVector2Array([Vector2(x + 22.0, up), Vector2(x + 60.0, up),
			Vector2(x + 38.0, down), Vector2(x, down)]), Color(1, 1, 1, 0.5 * sin(share * PI)))

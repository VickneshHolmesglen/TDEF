class_name StarRow
extends Control

## A row (or column) of mission stars: earned ones are filled gold, the others are dark with
## an outline, so the count never rests on colour alone
## (design/quick-specs/mission-stars-2026-12-26.md). Drawn, not text: the game
## font has no star glyph.
##
## Example:
##   var row: StarRow = StarRow.create(18.0)
##   row.stars = 2   # two filled, one empty
##   row.pop_in()    # the earned ones land one after the other

## Earned star `number` (from 1) touches down during pop_in(); with Reduce Motion
## only the last one is announced.
signal star_landed(number: int)

const POINTS: int = 5
## Inner corner radius as a share of the outer one: a chunky star.
const INNER_RATIO: float = 0.5
const GAP_RATIO: float = 0.16
const OUTLINE_RATIO: float = 0.09
const OUTLINE_MAX_PX: float = 3.0
const POP_SECONDS: float = 0.3
const POP_STAGGER_SECONDS: float = 0.22
## How far a landing star shoots past its final size.
const POP_OVERSHOOT: float = 0.45
const EMPTY_FILL: Color = Color(0.09, 0.1, 0.16, 0.85)
const EMPTY_LINE: Color = Color(0.62, 0.58, 0.5, 0.8)
const EARNED_FILL: Color = Color(0.98, 0.76, 0.24)
const EARNED_LIGHT: Color = Color(1.0, 0.92, 0.6)
const EARNED_LINE: Color = Color(0.36, 0.2, 0.07)

## Earned stars, 0 to MissionRating.MAX_STARS.
var stars: int = 0:
	set(value):
		stars = clampi(value, 0, MissionRating.MAX_STARS)
		queue_redraw()

var _star_size: float = 18.0
var _vertical: bool = false
## Seconds into the pop-in; past its end every earned star rests at full size.
var _pop_time: float = INF
var _pop_tween: Tween = null


## A row whose stars are `star_size` pixels across; `vertical` stacks them,
## first star at the bottom.
static func create(star_size: float, vertical: bool = false) -> StarRow:
	var row := StarRow.new()
	row.name = "StarRow"
	row._star_size = star_size
	row._vertical = vertical
	var length: float = star_size * (MissionRating.MAX_STARS + GAP_RATIO * (MissionRating.MAX_STARS - 1))
	row.custom_minimum_size = Vector2(star_size, length) if vertical else Vector2(length, star_size)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row


## Lands the earned stars one after the other, `delay` seconds from now; at rest at
## once with Reduce Motion.
func pop_in(delay: float = 0.0) -> void:
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	if ReduceMotion.enabled() or stars == 0 or not is_inside_tree():
		_set_pop_time(INF)
		if stars > 0:
			star_landed.emit(stars)
		return
	var length: float = POP_SECONDS + POP_STAGGER_SECONDS * (stars - 1)
	_set_pop_time(-delay)
	_pop_tween = create_tween()
	_pop_tween.tween_method(_set_pop_time, -delay, length, delay + length)


## Every earned star at rest at once; the last one still lands with its sound.
func finish() -> void:
	if _pop_tween == null or not _pop_tween.is_running():
		return
	_pop_tween.kill()
	_set_pop_time(INF)
	star_landed.emit(stars)


## Size of a landing star `time` seconds after it starts: 0, past 1, then 1.
## Example: pop_scale(0.0) == 0.0; pop_scale(POP_SECONDS) == 1.0.
static func pop_scale(time: float) -> float:
	if time <= 0.0:
		return 0.0
	if time >= POP_SECONDS:
		return 1.0
	var t: float = time / POP_SECONDS
	return t + sin(t * PI) * POP_OVERSHOOT


func _set_pop_time(value: float) -> void:
	for i: int in stars:
		var lands_at: float = POP_STAGGER_SECONDS * i + POP_SECONDS * 0.5
		if is_finite(value) and _pop_time < lands_at and value >= lands_at:
			star_landed.emit(i + 1)
	_pop_time = value
	queue_redraw()


func _draw() -> void:
	var step: Vector2 = (Vector2.UP if _vertical else Vector2.RIGHT) * _star_size * (1.0 + GAP_RATIO)
	for i: int in MissionRating.MAX_STARS:
		var center: Vector2 = size * 0.5 + step * (i - (MissionRating.MAX_STARS - 1) * 0.5)
		var shown: float = pop_scale(_pop_time - POP_STAGGER_SECONDS * i) if i < stars else 0.0
		if shown < 1.0:
			_draw_star(center, _star_size * 0.5, EMPTY_FILL, EMPTY_LINE)
		if shown > 0.0:
			_draw_star(center, _star_size * 0.5 * shown, EARNED_FILL, EARNED_LINE)
			# A lit upper-left facet, like the painted props.
			var star: PackedVector2Array = star_points(center, _star_size * 0.42 * shown)
			draw_colored_polygon(PackedVector2Array([center, star[8], star[9], star[0]]), EARNED_LIGHT)


func _draw_star(center: Vector2, radius: float, fill: Color, line: Color) -> void:
	var width: float = clampf(_star_size * OUTLINE_RATIO, 1.0, OUTLINE_MAX_PX)
	var points: PackedVector2Array = star_points(center, radius)
	draw_colored_polygon(points, fill)
	points.append(points[0])
	points.append(points[1])  # past the start, so the tip's corner is closed too
	draw_polyline(points, line, width, true)


## The ten corners of a star, from the top tip clockwise.
static func star_points(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in POINTS * 2:
		var reach: float = radius if i % 2 == 0 else radius * INNER_RATIO
		points.append(center + Vector2.UP.rotated(PI * i / POINTS) * reach)
	return points

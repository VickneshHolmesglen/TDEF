class_name HeroLevelUpEffect
extends Node2D

## Level-up flourish (2026-12-23, GDD hero.md Rule 32a): a pillar of golden light
## stands up around the hero, a ring races out over the ground, sparks spiral
## upward and "Level N!" pops overhead with what the hero gained. Placed by
## MissionScene on GEventBus.hero_leveled_up; follows the hero and frees itself.
## Reduce Motion: no spiral, pop or rise; the light and the words fade in place.

const LIFE_SECONDS: float = 2.0
## Levels gained this soon after the first belong to the same XP grant.
const FRESH_SECONDS: float = 0.3
const PILLAR_SECONDS: float = 1.1
const PILLAR_HEIGHT: float = 230.0
const PILLAR_WIDTH: float = 46.0
const RING_SECONDS: float = 0.6
const RING_RADIUS: float = 120.0
## Ground circles are squashed to match the tilted camera.
const GROUND_SQUASH: float = 0.62
const SPARK_COUNT: int = 22
const SPARK_SECONDS: float = 1.3
const TEXT_START_PX: float = 136.0
const TEXT_RISE_PX: float = 22.0
## Near the top of the screen the words go this far below the feet instead.
const TEXT_BELOW_PX: float = 14.0
const TOP_ROOM_PX: float = TEXT_START_PX + TEXT_RISE_PX + 16.0
const TITLE_SIZE: int = 34
const GAINS_SIZE: int = 17
const GOLD: Color = Color(1.0, 0.82, 0.32)
## Deep enough to read on pale sand as well as on grass.
const AMBER: Color = Color(1.0, 0.58, 0.08)
const PALE: Color = Color(1.0, 0.96, 0.78)
const OUTLINE: Color = Color(0.2, 0.09, 0.02)

var _time: float = 0.0
var _feet: Callable = Callable()
var _still: bool = false
var _painted: bool = false
var _level: int = 0
var _levels_gained: int = 0
var _skill_points: int = 0
## False for a hero without a class yet: such a level-up earns no skill point.
var earns_skill_points: bool = true
## Once the words are under the feet they stay there.
var _below: bool = false
var _title: Label = null
var _gains: Label = null


## Starts the effect. feet: () -> Vector2, where the hero's feet are drawn now.
## Example: fx.setup(8, _hero_feet_on_screen)
func setup(level: int, feet: Callable) -> void:
	_feet = feet
	_still = ReduceMotion.enabled()
	z_index = 6
	_painted = PaintedVfx.play(self, &"Blessing", Vector2.ZERO, RING_RADIUS, GOLD) != null
	_title = _make_label(TITLE_SIZE, GOLD, 9)
	_gains = _make_label(GAINS_SIZE, PALE, 6)
	add_level(level)
	_advance(0.0)


## One more level reached: the words show the newest level and the total gain.
func add_level(level: int) -> void:
	_level = level
	_levels_gained += 1
	_title.text = tr("HERO_LEVEL_UP") % level
	var attack: int = roundi(Hero.LEVEL_ATTACK_GROWTH) * _levels_gained
	_gains.text = tr("HERO_LEVEL_UP_GAINS") % [roundi(Hero.LEVEL_MAX_HP_GROWTH) * _levels_gained, attack, attack]
	if earns_skill_points and level % Hero.SKILL_POINT_LEVEL_INTERVAL == 0:
		_skill_points += 1
	if _skill_points > 0:
		_gains.text += "\n" + (tr("HERO_LEVEL_UP_SKILL_POINT") if _skill_points == 1
				else tr("HERO_LEVEL_UP_SKILL_POINTS") % _skill_points)


## True while further levels still belong to this effect.
func is_fresh() -> bool:
	return _time < FRESH_SECONDS and not is_queued_for_deletion()


## The level shown.
func get_level() -> int:
	return _level


## The gains line as shown.
func get_gains_text() -> String:
	return _gains.text


func _make_label(font_size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", OUTLINE)
	label.add_theme_constant_override("outline_size", outline)
	add_child(label)
	return label


func _process(delta: float) -> void:
	_advance(delta)


func _advance(delta: float) -> void:
	_time += delta
	if _time >= LIFE_SECONDS or not _feet.is_valid():
		queue_free()
		return
	global_position = _feet.call() as Vector2
	var t: float = _time / LIFE_SECONDS
	var rise: float = 0.0 if _still else TEXT_RISE_PX * (1.0 - pow(1.0 - t, 3.0))
	var pop: float = 1.0 if _still else _pop_scale(_time / 0.28)
	var alpha: float = clampf((1.0 - t) * 4.0, 0.0, 1.0)
	var top: float = -TEXT_START_PX - rise
	_below = _below or _near_top()
	if _below:
		top = TEXT_BELOW_PX - rise * 0.5
	_place(_title, top, pop, alpha)
	_place(_gains, top + TITLE_SIZE + 10.0, 1.0,
			alpha * clampf((_time - 0.2) / 0.15, 0.0, 1.0))
	queue_redraw()


## True where words above the hero would leave the screen or lie under a wave banner.
func _near_top() -> bool:
	var on_screen: Transform2D = get_global_transform_with_canvas()
	var feet: float = on_screen.origin.y
	var zoom: float = on_screen.get_scale().y
	return feet < TOP_ROOM_PX * zoom or WaveCallout.covers(get_tree(), feet - TOP_ROOM_PX * zoom, feet - 60.0 * zoom)


## Overshoots to about 1.25 and settles at 1.
static func _pop_scale(t: float) -> float:
	var p: float = clampf(t, 0.0, 1.0)
	return p + sin(p * PI) * 0.45


static func _place(label: Label, y: float, label_scale: float, alpha: float) -> void:
	var size: Vector2 = label.get_minimum_size()
	label.pivot_offset = size * 0.5
	label.scale = Vector2.ONE * maxf(label_scale, 0.01)
	label.position = Vector2(-size.x * 0.5, y)
	label.modulate.a = alpha


func _draw() -> void:
	if not _painted:
		_draw_ground()
	_draw_pillar()
	if not _still and not _painted:
		_draw_sparks()


func _draw_ground() -> void:
	var t: float = _time / RING_SECONDS
	if t >= 1.0:
		return
	var reach: float = RING_RADIUS * (0.6 if _still else 1.0 - pow(1.0 - t, 3.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GROUND_SQUASH))
	draw_circle(Vector2.ZERO, reach, Color(GOLD, 0.22 * (1.0 - t)))
	draw_arc(Vector2.ZERO, reach + 5.0, 0.0, TAU, 56, Color(AMBER, 0.9 * (1.0 - t)), 7.0 * (1.0 - t) + 1.5, true)
	draw_arc(Vector2.ZERO, reach, 0.0, TAU, 56, Color(PALE, 1.0 - t), 9.0 * (1.0 - t) + 1.5, true)
	draw_set_transform(Vector2.ZERO)


## A wide soft column with a bright core, fading out toward the top.
func _draw_pillar() -> void:
	var t: float = _time / PILLAR_SECONDS
	if t >= 1.0:
		return
	var grow: float = 1.0 if _still else 1.0 - pow(1.0 - clampf(t * 4.0, 0.0, 1.0), 3.0)
	var fade: float = 1.0 - t * t
	var narrow: float = 1.0 if _still else 1.0 - 0.7 * t * t
	_draw_beam(PILLAR_WIDTH * narrow, PILLAR_HEIGHT * grow, Color(AMBER, 0.62 * fade))
	_draw_beam(PILLAR_WIDTH * 0.4 * narrow, PILLAR_HEIGHT * grow, Color(PALE, 0.5 * fade))


## Strongest in the middle, clear at both sides and at the top.
func _draw_beam(half_width: float, height: float, color: Color) -> void:
	var clear := Color(color, 0.0)
	for side: float in [-1.0, 1.0]:
		draw_polygon(PackedVector2Array([
			Vector2(0.0, 8.0), Vector2(side * half_width, 0.0),
			Vector2(side * half_width, -height * 0.45), Vector2(0.0, -height * 0.45),
		]), PackedColorArray([color, clear, clear, color]))
		draw_polygon(PackedVector2Array([
			Vector2(0.0, -height * 0.45), Vector2(side * half_width, -height * 0.45),
			Vector2(side * half_width, -height), Vector2(0.0, -height),
		]), PackedColorArray([color, clear, clear, clear]))


## Four-point sparks climbing around the hero in a widening spiral.
func _draw_sparks() -> void:
	for i: int in SPARK_COUNT:
		var start: float = 0.5 * float(i) / SPARK_COUNT
		var t: float = (_time - start) / (SPARK_SECONDS - 0.5)
		if t <= 0.0 or t >= 1.0:
			continue
		var turn: float = float(i) * 2.4 + t * 3.5
		var at := Vector2(cos(turn) * (20.0 + 22.0 * t),
				sin(turn) * 12.0 - 8.0 - (70.0 + float(i % 5) * 16.0) * t)
		var size: float = (4.0 + float(i % 3) * 1.6) * sin(PI * t)
		var color: Color = PALE if i % 2 == 0 else AMBER
		draw_line(at - Vector2(0.0, size * 1.6), at + Vector2(0.0, size * 1.6), color, 2.0, true)
		draw_line(at - Vector2(size, 0.0), at + Vector2(size, 0.0), color, 2.0, true)

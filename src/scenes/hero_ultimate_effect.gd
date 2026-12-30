class_name HeroUltimateEffect
extends Node2D

## The Ultimate's blast (2026-12-23, GDD hero.md Rule 10a): a dome of light
## bursts from the hero, shock rings race out to the edge of its reach, and each
## skill category adds its own mark: physical cracks the ground, ranged rains
## arrows, elemental raises flames, support lets motes of light climb. The
## Ultimate's name pops overhead. Placed by MissionScene; frees itself.
## Reduce Motion: a still ring at full reach and the name, fading.

const LIFE_SECONDS: float = 1.7
const RING_SECONDS: float = 0.55
const FLARE_SECONDS: float = 0.4
const MARK_SECONDS: float = 1.1
## Marks per category at full reach; categories share them out.
const MARK_COUNT: int = 28
const GROUND_SQUASH: float = 0.62
const TEXT_START_PX: float = 168.0
const TEXT_RISE_PX: float = 20.0
const TEXT_BELOW_PX: float = 18.0
const NAME_SIZE: int = 32
const PALE: Color = Color(1.0, 0.97, 0.86)
const DARK: Color = Color(0.16, 0.09, 0.05)

var _time: float = 0.0
var _radius: float = 0.0
var _still: bool = false
var _painted: bool = false
var _color: Color = Color.WHITE
var _categories: Array[String] = []
## Per mark: position on the ground, category index, delay, size.
var _marks: Array[Dictionary] = []
var _name: Label = null


## Starts the blast of `ultimate_id`, reaching `radius` px.
## Example: fx.setup(&"elemental_ascendant", 256.0)
func setup(ultimate_id: StringName, radius: float) -> void:
	_radius = radius
	_still = ReduceMotion.enabled()
	_categories = UltimateComboTable.categories_of(ultimate_id)
	_color = UltimateMeter.color_for(ultimate_id)
	z_index = 7
	_painted = PaintedVfx.play(self, &"Ultimate", Vector2.ZERO, radius, _color.lightened(0.25)) != null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(ultimate_id)
	for i: int in MARK_COUNT:
		# Golden-angle spiral: even cover of the disc without clumps.
		var reach: float = radius * sqrt((float(i) + 1.0) / MARK_COUNT) * 0.95
		var at: Vector2 = Vector2.from_angle(float(i) * 2.4 + rng.randf() * 0.3) * reach
		_marks.append({&"at": at * Vector2(1.0, GROUND_SQUASH), &"kind": _categories[i % _categories.size()],
				&"delay": RING_SECONDS * 0.7 * reach / radius, &"size": rng.randf_range(0.8, 1.25)})
	_name = Label.new()
	_name.text = UltimateComboTable.display_name(ultimate_id) + "!"
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.add_theme_font_size_override("font_size", NAME_SIZE)
	_name.add_theme_color_override("font_color", _color.lightened(0.45))
	_name.add_theme_color_override("font_outline_color", DARK)
	_name.add_theme_constant_override("outline_size", 10)
	add_child(_name)
	_place_name()


func _process(delta: float) -> void:
	_time += delta
	if _time >= LIFE_SECONDS:
		queue_free()
		return
	_place_name()
	queue_redraw()


func _place_name() -> void:
	var t: float = _time / LIFE_SECONDS
	var rise: float = 0.0 if _still else TEXT_RISE_PX * (1.0 - pow(1.0 - t, 3.0))
	var p: float = clampf(_time / 0.25, 0.0, 1.0)
	var pop: float = 1.0 if _still else p + sin(p * PI) * 0.5
	var label_size: Vector2 = _name.get_minimum_size()
	var on_screen: Transform2D = get_global_transform_with_canvas()
	var near_top: bool = on_screen.origin.y < (TEXT_START_PX + TEXT_RISE_PX + 16.0) * on_screen.get_scale().y
	_name.pivot_offset = label_size * 0.5
	_name.scale = Vector2.ONE * maxf(pop, 0.01)
	_name.position = Vector2(-label_size.x * 0.5, TEXT_BELOW_PX if near_top else -TEXT_START_PX - rise)
	_name.modulate.a = clampf((1.0 - t) * 3.5, 0.0, 1.0)


func _draw() -> void:
	if not _painted:
		_draw_rings()
	if _still:
		return
	for mark: Dictionary in _marks:
		var t: float = (_time - float(mark[&"delay"])) / MARK_SECONDS
		if t > 0.0 and t < 1.0:
			_draw_mark(mark[&"at"], mark[&"kind"], mark[&"size"], t)
	if not _painted:
		_draw_flare()


func _draw_rings() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GROUND_SQUASH))
	var fade: float = 1.0 - clampf(_time / (LIFE_SECONDS * 0.7), 0.0, 1.0)
	var spread: float = 1.0 if _still else 1.0 - pow(1.0 - clampf(_time / RING_SECONDS, 0.0, 1.0), 2.5)
	draw_circle(Vector2.ZERO, _radius * spread, Color(_color, 0.3 * fade * fade))
	for i: int in 1 if _still else 3:
		var start: float = float(i) * 0.09
		var t: float = 1.0 if _still else clampf((_time - start) / RING_SECONDS, 0.0, 1.0)
		if t <= 0.0:
			continue
		var reach: float = _radius * (1.0 - pow(1.0 - t, 2.5))
		var width: float = (16.0 - 4.0 * i) * fade + 2.0
		draw_arc(Vector2.ZERO, reach, 0.0, TAU, 72, Color(_color.darkened(0.25), fade), width + 5.0, true)
		draw_arc(Vector2.ZERO, reach, 0.0, TAU, 72, Color(PALE if i == 0 else _color.lightened(0.3), fade), width * 0.5, true)
	draw_set_transform(Vector2.ZERO)


## The burst on the hero: a white-hot core with spokes of light.
func _draw_flare() -> void:
	var t: float = _time / FLARE_SECONDS
	if t >= 1.0:
		return
	var fade: float = 1.0 - t
	var centre := Vector2(0.0, -26.0)
	for i: int in 14:
		var along: Vector2 = Vector2.from_angle(TAU * float(i) / 14.0 + 0.2)
		var reach: float = (70.0 + 50.0 * float(i % 3)) * (0.4 + 0.9 * t)
		var side: Vector2 = along.orthogonal() * 7.0 * fade
		var root: Vector2 = centre + along * 14.0
		draw_colored_polygon(PackedVector2Array([root - side, root + side, centre + along * reach]),
				Color(_color.lightened(0.4), 0.85 * fade + 0.02))
	draw_circle(centre, 48.0 * (0.5 + t), Color(_color, 0.5 * fade))
	draw_circle(centre, 28.0 * (0.6 + 0.6 * t), Color(PALE, 0.9 * fade))


func _draw_mark(at: Vector2, kind: String, mark_size: float, t: float) -> void:
	var fade: float = 1.0 - t * t
	var color: Color = UltimateMeter.category_color(kind)
	match kind:
		"physical":  # a crack in the ground and a chip of stone thrown up
			var out: Vector2 = at.normalized() * 20.0 * mark_size
			draw_line(at - out, at + out * 0.2, Color(DARK, fade), 5.0, true)
			draw_line(at + out * 0.2, at + out + out.orthogonal() * 0.4, Color(DARK, fade), 3.0, true)
			var chip: Vector2 = at + out * t - Vector2(0.0, 150.0 * t * (1.0 - t) * mark_size)
			draw_rect(Rect2(chip - Vector2(4.0, 4.0) * mark_size, Vector2(8.0, 8.0) * mark_size), Color(color.darkened(0.3), fade))
		"ranged":  # an arrow drops in and stands quivering
			var drop: float = clampf(t * 5.0, 0.0, 1.0)
			var tip: Vector2 = at + Vector2(60.0, -240.0) * (1.0 - drop)
			var tail: Vector2 = tip + Vector2(9.0, -36.0) * mark_size
			if drop < 1.0:
				draw_line(tip, tip + Vector2(28.0, -112.0), Color(color, 0.45), 4.0, true)
			draw_line(tip, tail, Color(DARK, fade), 5.0, true)
			draw_line(tip, tail, Color(color.lightened(0.4), fade), 2.5, true)
			draw_line(tail, tail + Vector2(7.0, -3.0), Color(PALE, fade), 3.0, true)
			draw_line(tail, tail + Vector2(-5.0, -7.0), Color(PALE, fade), 3.0, true)
		"elemental":  # a tongue of flame
			var height: float = 58.0 * mark_size * sin(PI * minf(t * 1.3 + 0.08, 1.0))
			var sway: float = sin(_time * 13.0 + at.x) * 5.0
			_draw_flame(at, height, 13.0 * mark_size, sway, Color(color, 0.9 * fade))
			_draw_flame(at, height * 0.55, 7.0 * mark_size, sway * 0.5, Color(1.0, 0.86, 0.4, fade))
		"support":  # a mote of light climbing
			var up: Vector2 = at - Vector2(sin(t * 6.0 + at.x) * 6.0, 90.0 * t * mark_size)
			draw_circle(up, 9.0 * mark_size * fade, Color(color, 0.4 * fade))
			draw_line(up - Vector2(0.0, 9.0), up + Vector2(0.0, 9.0), Color(PALE, fade), 3.0, true)
			draw_line(up - Vector2(7.0, 0.0), up + Vector2(7.0, 0.0), Color(PALE, fade), 3.0, true)


func _draw_flame(at: Vector2, height: float, half_width: float, sway: float, color: Color) -> void:
	if height < 1.0:
		return
	draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, 4.0), at + Vector2(-half_width, -height * 0.22),
			at + Vector2(-half_width * 0.45 + sway * 0.4, -height * 0.6), at + Vector2(sway, -height),
			at + Vector2(half_width * 0.55 + sway * 0.4, -height * 0.55), at + Vector2(half_width, -height * 0.2)]), color)

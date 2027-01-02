class_name HeroEmoteBubble
extends Node2D

## The hero's words while an emote plays (GDD hero.md Rule 26f), or a villager's: a painted
## speech bubble over the speaker's head. Follows the hero and frees itself.
## Reduce Motion: it appears at full size instead of popping up.

const LIFE_SECONDS: float = 1.8
const POP_SECONDS: float = 0.16
const FADE_SECONDS: float = 0.3
## The tail's tip above the feet, and the bubble's gap above that tip.
const TIP_PX: float = 86.0
const TAIL_PX: float = 12.0
const PADDING: Vector2 = Vector2(12.0, 5.0)
const FONT_SIZE: int = 17
const PAPER: Color = Color(1.0, 0.96, 0.85)
const INK: Color = Color(0.23, 0.15, 0.12)
const TEXT_KEYS: Dictionary[StringName, StringName] = {
	&"wave": &"HERO_EMOTE_WAVE",
	&"salute": &"HERO_EMOTE_SALUTE",
	&"dance": &"HERO_EMOTE_DANCE",
	&"laugh": &"HERO_EMOTE_LAUGH",
}

var _time: float = 0.0
var _tip_px: float = TIP_PX
var _life: float = LIFE_SECONDS
var _feet: Callable = Callable()
var _label: Label = null
var _box: StyleBoxFlat = null


## emote: one of Hero.EMOTES. feet: () -> Vector2, where the hero's feet are
## drawn now, read every frame.
## Example: bubble.setup(&"wave", _hero_feet_on_screen)
func setup(emote: StringName, feet: Callable) -> void:
	say(tr(TEXT_KEYS[emote]), feet)


## Any words, their tail's tip `tip_px` above the feet, for `seconds`.
## Example: bubble.say("Good day!", feet, 30.0, 3.0)
func say(words: String, feet: Callable, tip_px: float = TIP_PX, seconds: float = LIFE_SECONDS,
		font_size: int = FONT_SIZE) -> void:
	_feet = feet
	_tip_px = tip_px
	_life = seconds
	z_index = 6
	_box = StyleBoxFlat.new()
	_box.bg_color = PAPER
	_box.border_color = INK
	_box.set_border_width_all(2)
	_box.set_corner_radius_all(12)
	_label = Label.new()
	_label.text = words
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", INK)
	_label.add_theme_constant_override("outline_size", 0)
	_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	add_child(_label)
	_advance(0.0)


## The words shown.
func get_text() -> String:
	return _label.text


func _process(delta: float) -> void:
	_advance(delta)


func _advance(delta: float) -> void:
	_time += delta
	if _time >= _life or not _feet.is_valid():
		queue_free()
		return
	global_position = (_feet.call() as Vector2) - Vector2(0.0, _tip_px)
	# Under a wave banner nobody could read it: it waits until the banner has gone.
	var on_screen: Transform2D = get_global_transform_with_canvas()
	visible = not WaveCallout.covers(get_tree(), on_screen.origin.y - 50.0, on_screen.origin.y)
	if not visible:
		_time = 0.0
		return
	var words: Vector2 = _label.get_minimum_size()
	_label.position = Vector2(-words.x * 0.5, -TAIL_PX - PADDING.y - words.y)
	var pop: float = 1.0 if ReduceMotion.enabled() else clampf(_time / POP_SECONDS, 0.0, 1.0)
	# Overshoots a little, then settles.
	scale = Vector2.ONE * (pop + 0.35 * sin(PI * pop) * pop)
	modulate.a = clampf((_life - _time) / FADE_SECONDS, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var words: Vector2 = _label.get_minimum_size()
	draw_style_box(_box, Rect2(_label.position - PADDING, words + PADDING * 2.0))
	# The tail covers the box's bottom border, so both read as one shape.
	draw_colored_polygon(PackedVector2Array([Vector2(-7.0, -TAIL_PX - 2.5), Vector2(7.0, -TAIL_PX - 2.5), Vector2.ZERO]), PAPER)
	draw_polyline(PackedVector2Array([Vector2(-7.0, -TAIL_PX - 1.0), Vector2.ZERO, Vector2(7.0, -TAIL_PX - 1.0)]), INK, 2.0, true)

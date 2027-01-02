class_name HeroDodgeFlash
extends Node2D

## Dodge roll (2026-12-23): a blow passed through the rolling hero. A pale ring
## snaps open around the hero and "Dodged!" floats up. Placed by MissionScene
## on GEventBus.hero_dodged_blow; follows the hero and frees itself.
## Reduce Motion: the ring doesn't grow and the word doesn't rise.

const LIFE_SECONDS: float = 0.8
const RING_SECONDS: float = 0.35
const RING_RADIUS: float = 40.0
const RING_COLOR: Color = Color(0.7, 0.95, 1.0)
const BODY_CENTRE_PX: float = 26.0
const TEXT_START_PX: float = 74.0
const TEXT_RISE_PX: float = 26.0
const FONT_SIZE: int = 20
## Near the top of the screen (the boss bar) the word goes this far below the feet instead.
const TOP_ROOM_PX: float = 190.0
const TEXT_BELOW_PX: float = 16.0

var _time: float = 0.0
var _feet: Callable = Callable()
var _still: bool = false
var _label: Label = null


## Starts the effect. feet: () -> Vector2, where the hero's feet are drawn now.
## Example: fx.setup(_hero_feet_on_screen)
func setup(feet: Callable) -> void:
	_feet = feet
	_still = ReduceMotion.enabled()
	z_index = 6
	_label = Label.new()
	_label.text = tr("HERO_DODGED")
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", RING_COLOR)
	_label.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.2))
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)
	_advance(0.0)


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
	var on_screen: Transform2D = get_global_transform_with_canvas()
	var top: float = -TEXT_START_PX - rise
	if on_screen.origin.y < TOP_ROOM_PX * on_screen.get_scale().y:
		top = TEXT_BELOW_PX - rise * 0.5
	_label.position = Vector2(-_label.get_minimum_size().x * 0.5, top)
	_label.modulate.a = clampf((1.0 - t) * 2.5, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var t: float = _time / RING_SECONDS
	if t >= 1.0:
		return
	var radius: float = RING_RADIUS * (1.0 if _still else 0.35 + 0.65 * sqrt(t))
	draw_arc(Vector2(0.0, -BODY_CENTRE_PX), radius, 0.0, TAU, 40, Color(RING_COLOR, 1.0 - t), 5.0 * (1.0 - t) + 1.0, true)

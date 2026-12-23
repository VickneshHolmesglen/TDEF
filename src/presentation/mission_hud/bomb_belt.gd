class_name BombBelt
extends Control

## The hero's bombs in the mission HUD's hero card (2026-12-24, GDD hero.md
## Rule 26c): one bomb per place on the belt, filled when carried, and the key
## that throws one. Hidden while the hero has none. Self-subscribing: driven
## only by GEventBus.hero_bombs_changed.

const ICON_STEP: float = 22.0
const ICON_RADIUS: float = 6.5
const PULSE_SECONDS: float = 0.5
const EMPTY_COLOR: Color = Color(0.1, 0.1, 0.13, 0.45)

var _count: int = 0
var _capacity: int = 0
var _label: Label = null
var _pulse: float = 0.0
var _tween: Tween = null


func _ready() -> void:
	name = "BombBelt"
	custom_minimum_size = Vector2(0, 22)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_label = Label.new()
	_label.name = "BombLabel"
	_label.text = tr("HUD_BOMB")
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GEventBus.hero_bombs_changed.connect(_on_bombs_changed)


func _exit_tree() -> void:
	GEventBus.hero_bombs_changed.disconnect(_on_bombs_changed)


## Bombs shown as carried.
func get_count() -> int:
	return _count


func _on_bombs_changed(count: int, capacity: int, gained: bool) -> void:
	_count = count
	_capacity = capacity
	visible = count > 0
	_label.offset_left = 8.0 + ICON_STEP * float(capacity)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_set_pulse(0.0)
	if gained and is_inside_tree() and not ReduceMotion.enabled():
		_tween = create_tween()
		_tween.tween_method(_set_pulse, 1.0, 0.0, PULSE_SECONDS)


func _set_pulse(value: float) -> void:
	_pulse = value
	queue_redraw()


func _draw() -> void:
	for i: int in _capacity:
		var at := Vector2(ICON_STEP * (float(i) + 0.5) + 2.0, size.y * 0.5 + 2.0)
		if i >= _count:
			draw_circle(at, ICON_RADIUS, EMPTY_COLOR)
			draw_arc(at, ICON_RADIUS, 0.0, TAU, 20, Color(HeroBombEffect.IRON_LIGHT, 0.5), 1.5, true)
			continue
		var grown: float = ICON_RADIUS * (1.0 + (0.5 * _pulse if i == _count - 1 else 0.0))
		draw_circle(at, grown + 1.5, HeroBombEffect.OUTLINE)
		draw_circle(at, grown, HeroBombEffect.IRON)
		draw_circle(at + Vector2(-2.0, -2.0), grown * 0.4, HeroBombEffect.IRON_LIGHT)
		draw_line(at + Vector2(1.0, -grown), at + Vector2(4.0, -grown - 3.0), HeroBombEffect.FUSE, 2.0, true)
		draw_circle(at + Vector2(4.5, -grown - 3.0), 2.2, HeroBombEffect.SPARK)

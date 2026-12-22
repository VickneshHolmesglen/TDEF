class_name UltimateMeter
extends Control

## The Ultimate button's face (2026-12-23, GDD hero.md Rule 10a): a bar that
## fills while the Ultimate recharges, then glows and names its key when ready.
## Fills its parent Button and takes no input itself; MissionHud feeds it.
##
## Example:
##   meter.set_ultimate(&"elemental_ascendant")
##   meter.set_cooldown(42.0, 60.0)

const NOTE_SECONDS: float = 1.4
const READY_POP_SECONDS: float = 0.45
const NAME_SIZE: int = 14
const STATUS_SIZE: int = 12
const TROUGH: Color = Color(0.07, 0.09, 0.11, 0.92)

var _ultimate_id: StringName = &""
var _remaining: float = 0.0
var _max: float = 1.0
var _note: String = ""
var _note_left: float = 0.0
var _pop_left: float = 0.0
var _time: float = 0.0
var _name: Label
var _status: Label


func _init() -> void:
	name = "UltimateMeter"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_name = _make_label(NAME_SIZE, 0.0, 0.56)
	_status = _make_label(STATUS_SIZE, 0.48, 1.0)


## Shows `ultimate_id`, fully charged. "" and "EMPTY" show the locked state.
func set_ultimate(ultimate_id: StringName) -> void:
	_ultimate_id = &"" if ultimate_id == &"EMPTY" else ultimate_id
	_remaining = 0.0
	_refresh()


## True once four skills give the hero an Ultimate.
func has_ultimate() -> bool:
	return _ultimate_id != &""


## `remaining` of `cooldown` seconds are left; the bar runs on by itself between
## calls and never calls itself full: only a 0 from the hero does.
func set_cooldown(remaining: float, cooldown: float) -> void:
	if _remaining > 0.0 and remaining <= 0.0:
		_pop_left = READY_POP_SECONDS
	_remaining = maxf(remaining, 0.0)
	_max = maxf(cooldown, 0.01)
	_refresh()


## 0 (just fired) to 1 (ready).
func get_charge() -> float:
	return 1.0 - clampf(_remaining / _max, 0.0, 1.0)


## Shows `text` on the status line for a moment.
func show_note(text: String) -> void:
	_note = text
	_note_left = NOTE_SECONDS
	_refresh()


## The status line as shown.
func get_status_text() -> String:
	return _status.text


## The colour of an Ultimate's first skill category.
## Example: UltimateMeter.color_for(&"elemental_ascendant")
static func color_for(ultimate_id: StringName) -> Color:
	var categories: Array[String] = UltimateComboTable.categories_of(ultimate_id)
	if categories.size() != 1 and categories.size() != 2:
		return Color(0.78, 0.55, 1.0)
	return category_color(categories[0])


## The effect colour of one skill category.
static func category_color(category: String) -> Color:
	match category:
		"physical":
			return Color(1.0, 0.66, 0.24)
		"ranged":
			return Color(0.45, 0.85, 0.4)
		"elemental":
			return Color(1.0, 0.4, 0.16)
	return Color(0.42, 0.78, 1.0)


func _make_label(font_size: int, top: float, bottom: float) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	label.add_theme_constant_override("outline_size", 5)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.anchor_top = top
	label.anchor_bottom = bottom
	add_child(label)
	return label


func _process(delta: float) -> void:
	_time += delta
	if _remaining > 0.0:
		_remaining = maxf(_remaining - delta, 0.01)
	_note_left = maxf(_note_left - delta, 0.0)
	_pop_left = maxf(_pop_left - delta, 0.0)
	_refresh()


func _refresh() -> void:
	if not has_ultimate():
		_name.text = tr("HUD_ULTIMATE")
		_status.text = tr("HUD_ULTIMATE_LOCKED")
	else:
		_name.text = UltimateComboTable.display_name(_ultimate_id)
		_status.text = tr("HUD_ULTIMATE_READY") if _remaining <= 0.0 else tr("HUD_ULTIMATE_CHARGING") % ceili(_remaining)
	if _note_left > 0.0:
		_status.text = _note
	modulate.a = 1.0 if has_ultimate() else 0.6
	queue_redraw()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size).grow(-2.0)
	draw_rect(box, TROUGH)
	if not has_ultimate():
		return
	var color: Color = color_for(_ultimate_id)
	var ready: bool = _remaining <= 0.0
	var fill := Rect2(box.position, Vector2(box.size.x * get_charge(), box.size.y))
	draw_rect(fill, Color(color.darkened(0.35), 0.85) if ready else Color(color.darkened(0.6), 0.85))
	if not ready:
		draw_line(Vector2(fill.end.x, box.position.y), fill.end, color, 2.0)
		return
	var glow: float = 0.75 if ReduceMotion.enabled() else 0.6 + 0.4 * sin(_time * 4.0)
	draw_rect(box, Color(color.lightened(0.35), glow), false, 2.0)
	if _pop_left > 0.0:
		draw_rect(box, Color(1.0, 1.0, 1.0, 0.7 * _pop_left / READY_POP_SECONDS))

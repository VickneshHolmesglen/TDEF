class_name PadPrompts
extends PanelContainer

## A row of gamepad button hints at the bottom centre, e.g. (A) Build  (B) Done.
## Hidden when given no hints. Steps up while the boon cards take its place.
## Usage: prompts.show_prompts([["A", "HUD_PAD_BUILD"], ["B", "HUD_PAD_DONE"]])

const BOTTOM: float = 52.0
const GAP: float = 8.0
const FONT_SIZE: int = 15
## Xbox face-button colours; the letter is always there too.
const BUTTON_COLORS: Dictionary[String, Color] = {
	"A": Color(0.42, 0.78, 0.36), "B": Color(0.9, 0.38, 0.32),
	"X": Color(0.38, 0.62, 0.95), "Y": Color(0.96, 0.78, 0.3),
}

## The boon cards, which share the bottom centre.
var boon_panel: BoonPickPanel = null

var _row: HBoxContainer
var _shown: Array = []


func _ready() -> void:
	name = &"PadPrompts"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var box := StyleBoxFlat.new()
	box.bg_color = Color(ShellChromeStyle.UI_CHROME, 0.92)
	box.set_corner_radius_all(8)
	box.content_margin_left = 12.0
	box.content_margin_right = 12.0
	box.content_margin_top = 5.0
	box.content_margin_bottom = 5.0
	add_theme_stylebox_override("panel", box)
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 6)
	add_child(_row)
	if boon_panel != null:
		boon_panel.visibility_changed.connect(_place)


## Shows `prompts`, pairs of [button letter, text key or finished text]; an empty array hides the row.
func show_prompts(prompts: Array) -> void:
	if prompts == _shown:
		return
	_shown = prompts.duplicate(true)
	visible = not prompts.is_empty()
	for child: Node in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	for prompt: Array in prompts:
		_row.add_child(_button_badge(prompt[0]))
		var label := Label.new()
		label.text = tr(prompt[1])
		label.add_theme_font_size_override("font_size", FONT_SIZE)
		label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
		_row.add_child(label)
	_place()


## The hints on show (tests).
func get_prompts() -> Array:
	return _shown


func _button_badge(letter: String) -> Label:
	var badge := Label.new()
	badge.text = letter
	badge.custom_minimum_size = Vector2(24.0, 24.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", FONT_SIZE)
	badge.add_theme_color_override("font_color", Color(0.08, 0.06, 0.04))
	var circle := StyleBoxFlat.new()
	circle.bg_color = BUTTON_COLORS.get(letter, ShellChromeStyle.UI_PARCHMENT)
	circle.set_corner_radius_all(12)
	if letter.length() > 1:  # LB/RB is a pill
		circle.content_margin_left = 8.0
		circle.content_margin_right = 8.0
	badge.add_theme_stylebox_override("normal", circle)
	return badge


func _place() -> void:
	reset_size()
	var view: Vector2 = get_viewport_rect().size
	var bottom: float = view.y - BOTTOM
	if boon_panel != null and boon_panel.visible:
		bottom = boon_panel.get_top() - GAP
	position = Vector2((view.x - size.x) * 0.5, bottom - size.y)

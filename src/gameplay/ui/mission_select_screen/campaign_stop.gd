class_name CampaignStop
extends Button

## One mission on the campaign map: its medallion with the name and status
## under it (design/quick-specs/campaign-map-2026-12-26.md). The caller sets
## text, tooltip, `disabled` and the medallion; CampaignMap places it.
##
## Example:
##   var stop := CampaignStop.new()
##   stop.set_medallion(entry.icon)
##   stop.text = "The Gap\nCleared: Hard"

const STOP_SIZE: Vector2 = Vector2(124.0, 102.0)
const MEDALLION_PX: float = 60.0
## The medallion's middle, from the stop's top left corner.
const MEDALLION_CENTER: Vector2 = Vector2(62.0, 34.0)
const FONT_SIZE: int = 13
const RING_PX: float = 3.0
const PLATE_COLOR: Color = Color(0.07, 0.08, 0.13, 0.8)
const DISC_COLOR: Color = Color(0.05, 0.06, 0.1, 0.95)
const LOCKED_TINT: Color = Color(0.36, 0.38, 0.46)
const LOCK_SIZE: Vector2 = Vector2(20.0, 24.0)

## The mission the details panel shows.
var selected: bool = false:
	set(value):
		selected = value
		_back.queue_redraw()

## Drawn behind the medallion and the text: shadow, ring and name plate.
var _back: Control = Control.new()


func _init() -> void:
	custom_minimum_size = STOP_SIZE
	size = STOP_SIZE
	focus_mode = Control.FOCUS_ALL
	toggle_mode = true  # pressed state marks the selected mission
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	expand_icon = true
	add_theme_constant_override("icon_max_width", int(MEDALLION_PX))
	add_theme_constant_override("line_spacing", -3)
	add_theme_font_size_override("font_size", FONT_SIZE)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		add_theme_color_override(color_name, ShellChromeStyle.UI_PARCHMENT)
	add_theme_color_override("font_disabled_color", Color(ShellChromeStyle.UI_PARCHMENT, 0.6))
	add_theme_color_override("icon_disabled_color", LOCKED_TINT)
	var box := StyleBoxEmpty.new()
	box.content_margin_top = MEDALLION_CENTER.y - MEDALLION_PX * 0.5
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, box)
	_back.show_behind_parent = true
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back.draw.connect(_draw_back)
	add_child(_back)
	for changed: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		changed.connect(_back.queue_redraw)


## Uses the round part of a mission card's art, wherever it sits on its canvas.
func set_medallion(art: Texture2D) -> void:
	if art == null:
		return
	var cut := AtlasTexture.new()
	cut.atlas = art
	cut.region = MedallionRim.medallion_rect(art)
	icon = cut


## Puts a padlock over the medallion of a map that is not open yet.
func add_lock() -> void:
	var lock := PixelLockGlyph.new()
	lock.name = "Lock"
	lock.color = ShellChromeStyle.UI_PARCHMENT
	lock.size = LOCK_SIZE
	lock.position = MEDALLION_CENTER - LOCK_SIZE * 0.5
	add_child(lock)


func _draw_back() -> void:
	var radius: float = MEDALLION_PX * 0.5
	var lines: int = text.count("\n") + 1
	var font: Font = get_theme_font("font")
	var text_width: float = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, FONT_SIZE).x
	var plate_top: float = MEDALLION_CENTER.y + radius
	var plate := StyleBoxFlat.new()
	plate.bg_color = PLATE_COLOR
	plate.set_corner_radius_all(5)
	_back.draw_style_box(plate, Rect2(MEDALLION_CENTER.x - text_width * 0.5 - 7.0, plate_top + 1.0,
			text_width + 14.0, minf(18.0 * lines, STOP_SIZE.y - plate_top)))
	var lit: bool = not disabled and (is_hovered() or has_focus())
	if selected:
		_back.draw_circle(MEDALLION_CENTER, radius + 11.0, Color(ShellChromeStyle.UI_ACCENT, 0.22), true, -1.0, true)
		_back.draw_circle(MEDALLION_CENTER, radius + 8.0, Color(ShellChromeStyle.UI_ACCENT, 0.4), true, -1.0, true)
	_back.draw_circle(MEDALLION_CENTER + Vector2(2.0, 4.0), radius + RING_PX, Color(0.0, 0.0, 0.0, 0.35), true, -1.0, true)
	var ring: Color = ShellChromeStyle.UI_RULE
	if disabled:
		ring = Color(0.32, 0.33, 0.4)
	elif selected:
		ring = ShellChromeStyle.UI_ACCENT
	elif lit:
		ring = ShellChromeStyle.UI_PARCHMENT
	_back.draw_circle(MEDALLION_CENTER, radius + RING_PX + (1.5 if selected or lit else 0.0), ring, true, -1.0, true)
	_back.draw_circle(MEDALLION_CENTER, radius, DISC_COLOR, true, -1.0, true)

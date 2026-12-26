class_name TownPanel
extends Control

## Something in the Sanctuary town seen up close: a framed panel over a dimmed
## town. Close, Cancel, a click beside it or leaving the town puts it away.
## Subclasses build their contents in _build() (starting with _build_frame()),
## fill them in _refresh() and drop them in _clear().

signal closed

const DIM: Color = Color(0.05, 0.04, 0.07, 0.62)
const PAPER: Color = Color(0.95, 0.89, 0.73)
const PAPER_DARK: Color = Color(0.86, 0.77, 0.58)
const INK: Color = Color(0.24, 0.16, 0.12)
const HEADING_FONT: Font = preload("res://assets/ui/fonts/Cinzel-Variable.ttf")

var _close_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()
	visibility_changed.connect(_on_visibility_changed)


## Shows the panel with its current contents.
func open() -> void:
	visible = true
	_refresh()
	_focus_first()


## Puts it away. Emits closed.
func close() -> void:
	if not visible:
		return
	visible = false
	_clear()
	closed.emit()


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## The town went out of sight (a side tab, a launch): don't come back open.
func _on_visibility_changed() -> void:
	if visible and not is_visible_in_tree():
		close()


func _build() -> void:
	pass


func _refresh() -> void:
	pass


func _clear() -> void:
	pass


## Where keyboard and gamepad start.
func _focus_first() -> void:
	_close_button.grab_focus()


## The dimmed town, the frame, its title and Close. Returns the column to fill.
func _build_frame(title_text: String, fill: Color, edge: Color) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = DIM
	dim.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed:
				close())
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.offset_bottom = -SanctuaryUI.LAUNCH_BUTTON_SIZE.y - 28.0  # clear of Launch Mission
	var frame := PanelContainer.new()
	frame.name = "Frame"
	frame.add_theme_stylebox_override("panel", _box(fill, edge, 8, 18))
	centre.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	frame.add_child(column)
	var top := HBoxContainer.new()
	top.name = "Top"
	top.add_theme_constant_override("separation", 16)
	column.add_child(top)
	var title: Label = _label(title_text, 24, PAPER, HEADING_FONT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(title)
	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = tr("BOUNTY_CLOSE")
	_close_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_close_button.pressed.connect(close)
	top.add_child(_close_button)
	return column


static func _label(text: String, font_size: int, color: Color, font: Font = null) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)  # smears dark ink on paper
	if font != null:
		label.add_theme_font_override("font", font)
	return label


static func _icon(texture: Texture2D, px: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2.ONE * px
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


static func _box(fill: Color, edge: Color, edge_px: int, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(edge_px)
	box.set_corner_radius_all(3)
	box.set_content_margin_all(margin)
	return box

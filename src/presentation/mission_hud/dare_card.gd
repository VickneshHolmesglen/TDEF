class_name DareCard
extends PanelContainer

## The dare for the next wave (WaveDares), between the Ultimate and the boon
## cards at the bottom of the screen: what it does to the wave, what it pays, and
## the button that accepts it or takes that back. Self-subscribing; hidden without a dare.
##
## Example: hud.add_child(DareCard.new())

## Right of the Ultimate and of the tower stats panel above it.
const LEFT: float = 160.0
const BOTTOM: float = 8.0
const TEXT_WIDTH: float = 142.0
const COLOR_DARE: Color = Color(1.0, 0.6, 0.42)
const COLOR_TAKEN: Color = Color(1.0, 0.82, 0.38)

var _body: VBoxContainer
var _title: Label
var _rule: Label
var _prize: Label
var _button: Button


func _ready() -> void:
	name = &"DareCard"
	z_index = -1  # a pile of toasts reaches down here: they stay readable on top
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxTexture = ShellChromeStyle.skin_panel(true)
	box.set_content_margin_all(10.0)
	add_theme_stylebox_override("panel", box)
	_body = VBoxContainer.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_theme_constant_override("separation", 4)
	add_child(_body)
	_title = _add_label(MissionHud.BODY_FONT_SIZE, COLOR_DARE)
	_rule = _add_label(13, ShellChromeStyle.UI_PARCHMENT)
	_prize = _add_label(13, PlanningCluster.RESIST_WEAK_COLOR)
	_button = Button.new()
	_button.name = &"Accept"
	_button.add_theme_font_size_override("font_size", MissionHud.BODY_FONT_SIZE)
	_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	_button.pressed.connect(_on_pressed)
	_body.add_child(_button)
	minimum_size_changed.connect(_place)
	GEventBus.wave_dare_changed.connect(_on_wave_dare_changed)
	var dares: WaveDares = WaveDares.find(get_tree())
	if dares != null:
		_on_wave_dare_changed(dares.get_dare(), dares.get_state())
	else:
		visible = false


func _exit_tree() -> void:
	GEventBus.wave_dare_changed.disconnect(_on_wave_dare_changed)


func get_button() -> Button:
	return _button


func _add_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = TEXT_WIDTH
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	_body.add_child(label)
	return label


func _place() -> void:
	reset_size()
	position = Vector2(LEFT, get_viewport_rect().size.y - BOTTOM - size.y)


func _on_wave_dare_changed(dare_id: StringName, state: WaveDares.State) -> void:
	visible = state == WaveDares.State.OFFERED or state == WaveDares.State.TAKEN
	if not visible:
		return
	var taken: bool = state == WaveDares.State.TAKEN
	_title.text = tr("HUD_DARE_TITLE") % tr(RunTwists.name_key(dare_id))
	_title.add_theme_color_override("font_color", COLOR_TAKEN if taken else COLOR_DARE)
	_rule.text = tr(RunTwists.desc_key(dare_id))
	_prize.text = tr("HUD_DARE_PRIZE")
	var key: String = ControlsGrid.keys_text([&"take_dare"])
	_button.text = tr("HUD_DARE_TAKEN" if taken else "HUD_DARE_TAKE") % key
	_button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(taken))
	_place.call_deferred()


func _on_pressed() -> void:
	GEventBus.wave_dare_toggle_requested.emit()
	if get_viewport().gui_get_focus_owner() == _button and not _button.has_focus(true):
		_button.release_focus()  # a mouse click: Space must start the wave, not press this again

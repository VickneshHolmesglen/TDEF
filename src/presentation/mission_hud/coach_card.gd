class_name CoachCard
extends PanelContainer

## The tutorial card at the bottom centre: a title and a line or two of text. Base of
## FirstMissionHints and ContextTips. Keeps the player's tutorial settings, which are a
## device preference like audio and display (tutorial.cfg), not save data.
##
## Pure presentation: never takes clicks or focus. Stays above whatever else uses the
## bottom centre (`stay_above`) and honors ReduceMotion (fade only, no slide).
##
## A text may name controls by their row in the pause menu's list: "{CONTROLS_REPAIR}"
## becomes "E", or the button once the gamepad is used. A "<key>_PAD" text replaces
## "<key>" for the gamepad where the steps themselves differ.

const SETTINGS_SECTION: String = "tutorial"
const DONE_KEY: String = "first_mission_hints_done"
const ENABLED_KEY: String = "tips_enabled"
const SEEN_KEY: String = "tips_seen"
const CARD_WIDTH: float = 560.0
const BOTTOM_MARGIN: float = 24.0
const GAP: float = 8.0
## Horizontal room taken by the skin panel's content margins (both sides).
const CARD_PADDING: float = 40.0
const FADE_SECONDS: float = 0.25
const SLIDE_PX: float = 16.0
## Cards with nothing to do retire after this many real seconds, at any game speed.
const INFO_HOLD_SECONDS: float = 9.0

static var SETTINGS_PATH: String = UserDataPaths.root() + "tutorial.cfg"
## Whether the gamepad was the last device used; shared, so a new card starts right.
static var pad_in_use: bool = false

## Controls that share the bottom centre; the card steps up over the visible ones.
var stay_above: Array[Control] = []
## -> Array[Rect2] of things at the right that the card moves left of when it would cover them.
var side_source: Callable = func() -> Array[Rect2]: return []

var _title: Label
var _body: Label
var _tween: Tween
var _body_key: StringName = &""
var _hold_left: float = INF
var _slide: float = 0.0


## The Tips switch in the settings.
static func are_tips_enabled() -> bool:
	return _read(ENABLED_KEY, true)


## Switching tips on again also starts them over.
static func set_tips_enabled(on: bool) -> void:
	if on and not are_tips_enabled():
		_write(SEEN_KEY, PackedStringArray())
		_write(DONE_KEY, false)
	_write(ENABLED_KEY, on)


static func _read(key: String, fallback: Variant) -> Variant:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)  # a missing file is fine: every key has a fallback
	return config.get_value(SETTINGS_SECTION, key, fallback)


static func _write(key: String, value: Variant) -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(SETTINGS_SECTION, key, value)
	config.save(SETTINGS_PATH)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_theme_stylebox_override("panel", ShellChromeStyle.skin_panel(true))
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	_title = Label.new()
	_title.uppercase = true
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", ShellChromeStyle.UI_ACCENT)
	box.add_child(_title)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A wrapping Label measures its minimum height at its minimum width; without
	# a fixed width that is 0, every word wraps onto its own line and the card
	# grew to fill the screen (live-caught 2026-11-02).
	_body.custom_minimum_size = Vector2(CARD_WIDTH - CARD_PADDING, 0)
	_body.add_theme_font_size_override("font_size", 17)
	_body.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	box.add_child(_body)


func _input(event: InputEvent) -> void:
	var pad: bool = event is InputEventJoypadButton or (event is InputEventJoypadMotion
			and absf((event as InputEventJoypadMotion).axis_value) >= InputModeTracker.JOYPAD_MOTION_DEADZONE)
	if not pad and not (event is InputEventKey or event is InputEventMouseButton):
		return
	pad_in_use = pad
	if visible:
		_refresh_body()


func _process(delta: float) -> void:
	if not visible:
		return
	_place()
	_hold_left -= real_seconds(delta)
	if _hold_left <= 0.0:
		_hold_left = INF
		_on_hold_over()


## `delta` without the game speed, so 3x does not rush the reading; still 0 while paused.
static func real_seconds(delta: float) -> float:
	return delta / maxf(Engine.time_scale, 0.01)


## Shows the card; it stays `hold` real seconds, or until told otherwise.
func show_card(title_key: StringName, body_key: StringName, hold: float = INF) -> void:
	_title.text = tr(title_key)
	_body_key = body_key
	_refresh_body()
	_hold_left = hold
	_kill_tween()
	visible = true
	modulate.a = 0.0
	_slide = 0.0 if ReduceMotion.enabled() else SLIDE_PX
	_place()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, FADE_SECONDS)
	_tween.tween_property(self, "_slide", 0.0, FADE_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func hide_card() -> void:
	_hold_left = INF
	if not visible:
		return
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
	_tween.tween_callback(func() -> void: visible = false)


## The text on the card (tests).
func get_body() -> String:
	return _body.text


## `text_key` translated, with its {CONTROLS_...} names filled in for the device in use.
static func text_for(text_key: StringName, pad: bool) -> String:
	var pad_key := StringName(text_key + "_PAD")
	var text: String = TranslationServer.translate(pad_key) if pad else String(pad_key)
	if text == String(pad_key):
		text = TranslationServer.translate(text_key)
	for row: String in ControlsGrid.ROWS:
		var token: String = "{%s}" % row
		if text.contains(token):
			var actions: Array = ControlsGrid.ROWS[row]
			text = text.replace(token, ControlsGrid.pad_text(actions) if pad else ControlsGrid.keys_text(actions))
	return text


## The hold ran out; the card fades unless a subclass has more to do.
func _on_hold_over() -> void:
	hide_card()


func _refresh_body() -> void:
	if _body_key != &"":
		_body.text = text_for(_body_key, pad_in_use)


func _place() -> void:
	size = get_combined_minimum_size()
	var view: Vector2 = get_viewport_rect().size
	var bottom: float = view.y - BOTTOM_MARGIN
	for other: Control in stay_above:
		if is_instance_valid(other) and other.is_visible_in_tree():
			var top: float = (other as BoonPickPanel).get_top() if other is BoonPickPanel else other.position.y
			bottom = minf(bottom, top - GAP)
	position = Vector2((view.x - size.x) * 0.5, bottom - size.y + _slide)
	for side: Rect2 in side_source.call():
		if side.intersects(Rect2(position, size)):
			position.x = side.position.x - GAP - size.x


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

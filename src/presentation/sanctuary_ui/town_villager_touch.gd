class_name TownVillagerTouch
extends Control

## Talking to the townsfolk of the Sanctuary: a button follows each villager. Pointed
## at, they stop and look up; pressed, they say a line in a speech bubble. Two who chat
## with each other take turns under a small bubble with three dots.
## Who was freed from a monster's rope in a mission (Captives) says thank you of their own
## accord, a moment after the player is back, one villager after the other; who isn't out
## in the town does it when they next are.
## TownVillagers walks them; this holds the buttons over them. Pressing is mouse only, and
## nothing is lost without it: the lines are colour.
##
## Example:
##   var touch := TownVillagerTouch.new()
##   town.add_child(touch)
##   touch.follow(backdrop.get_villagers())

const MIN_SIZE: Vector2 = Vector2(34.0, 40.0)
const HOLD_S: float = 0.4
const TALK_S: float = 3.4
const LINES: int = 3
const LINE_FONT_SIZE: int = 14
const TIP_GAP_PX: float = 4.0
## Each of a chatting pair speaks this long before the other answers.
const TURN_S: float = 1.5
const DOTS_SIZE: Vector2 = Vector2(24.0, 13.0)
## The town stands in view this long, with nobody speaking, before somebody says thank you.
const THANKS_AFTER_S: float = 2.5

## Defaults to the GAchievements autoload.
var achievements: Achievements = null

var _folk: TownVillagers = null
var _buttons: Array[Button] = []
## Next line of each villager, by id.
var _said: Dictionary[StringName, int] = {}
var _bubble: HeroEmoteBubble = null
var _time: float = 0.0
var _quiet_s: float = 0.0
var _hushed: bool = false


func _ready() -> void:
	name = "TownVillagerTouch"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if achievements == null:
		achievements = GAchievements


## Follows these villagers from now on.
func follow(folk: TownVillagers) -> void:
	_folk = folk
	_sync()


## While hushed nobody starts to speak: a panel covers the town.
func set_hushed(hushed: bool) -> void:
	_hushed = hushed


## The button over villager `index` (for tests and live checks).
func get_button(index: int) -> Button:
	return _buttons[index]


## The words being said, "" when nobody speaks.
func get_words() -> String:
	return _bubble.get_text() if is_instance_valid(_bubble) and not _bubble.is_queued_for_deletion() else ""


func _process(delta: float) -> void:
	if _folk == null or not is_visible_in_tree():
		return
	_time += delta
	_sync()
	_wait_to_thank(delta)
	queue_redraw()


func _wait_to_thank(delta: float) -> void:
	_quiet_s = 0.0 if _hushed or not get_words().is_empty() else _quiet_s + delta
	if _quiet_s < THANKS_AFTER_S:
		return
	for i: int in _folk.get_count():
		if achievements.owes_thanks(_folk.get_id(i)):
			talk(i)
			return


func _sync() -> void:
	while _buttons.size() > _folk.get_count():
		(_buttons.pop_back() as Button).queue_free()
	while _buttons.size() < _folk.get_count():
		_add()
	for i: int in _buttons.size():
		var rect: Rect2 = _folk.screen_rect(i)
		_buttons[i].size = rect.size.max(MIN_SIZE)
		_buttons[i].position = rect.get_center() - _buttons[i].size * 0.5
		if _buttons[i].is_hovered():
			_folk.attend(i, HOLD_S)


func _add() -> void:
	var button := Button.new()
	button.name = "Villager_%d" % _buttons.size()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.set_meta(ButtonFeedbackBinder.META_KEY, ButtonFeedbackBinder.KIND_NONE)
	button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)  # villager_chat is its sound
	button.pressed.connect(talk.bind(_buttons.size()))
	add_child(button)
	_buttons.append(button)


## Villager `index` says their next line, or their thanks if they owe some.
func talk(index: int) -> void:
	var id: StringName = _folk.get_id(index)
	var key: String = thanks_key(id)
	if achievements.owes_thanks(id):
		achievements.note_thanked(id)
		_folk.rejoice(index)
	else:
		var line: int = _said.get(id, 0)
		_said[id] = (line + 1) % LINES
		key = line_key(id, line)
	if is_instance_valid(_bubble):
		_bubble.queue_free()
	_folk.attend(index, TALK_S)
	_bubble = HeroEmoteBubble.new()
	add_child(_bubble)
	_bubble.say(tr(key), _crown.bind(index), TIP_GAP_PX, TALK_S, LINE_FONT_SIZE)
	GEventBus.cue_requested.emit(&"villager_chat")


## Example: line_key(&"villager_farmer_b", 0) == "VILLAGER_SAY_FARMER_1"
static func line_key(id: StringName, line: int) -> String:
	return "VILLAGER_SAY_%s_%d" % [_speaker(id), line + 1]


## Example: thanks_key(&"villager_smith") == "VILLAGER_THANKS_SMITH"
static func thanks_key(id: StringName) -> String:
	return "VILLAGER_THANKS_%s" % _speaker(id)


static func _speaker(id: StringName) -> String:
	return String(id).trim_prefix("villager_").trim_suffix("_b").to_upper()


## Over the villager's head, in canvas pixels.
func _crown(index: int) -> Vector2:
	if index >= _folk.get_count():
		return Vector2(-1000.0, -1000.0)
	var rect: Rect2 = _folk.screen_rect(index)
	return get_global_transform() * Vector2(rect.get_center().x, rect.position.y)


func _draw() -> void:
	if _folk == null or not get_words().is_empty():
		return  # one bubble at a time
	for pair: Vector2i in _folk.get_chats():
		var rect: Rect2 = _folk.screen_rect(pair.x if fmod(_time, TURN_S * 2.0) < TURN_S else pair.y)
		var middle := Vector2(rect.get_center().x, rect.position.y - TIP_GAP_PX - DOTS_SIZE.y * 0.5 - 3.0)
		var box := StyleBoxFlat.new()
		box.bg_color = HeroEmoteBubble.PAPER
		box.border_color = HeroEmoteBubble.INK
		box.set_border_width_all(1)
		box.set_corner_radius_all(6)
		draw_style_box(box, Rect2(middle - DOTS_SIZE * 0.5, DOTS_SIZE))
		# The dots come one by one; all three at once with Reduce Motion.
		var shown: int = 3 if ReduceMotion.enabled() else 1 + int(fmod(_time, TURN_S) / TURN_S * 3.0)
		for dot: int in shown:
			draw_circle(middle + Vector2((dot - 1) * 6.0, 0.0), 1.8, HeroEmoteBubble.INK, true, -1.0, true)

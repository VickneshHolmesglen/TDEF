class_name TrophyCourt
extends Control

## The Trophy Court in the Sanctuary town (trophy-court spec 2026-12-27): a
## plinth for every boss, with a statue on it once the boss is beaten. A statue
## that is new, or better than when the player last looked, comes down in front
## of him. Pointing at a plinth explains it; pressing a statue wakes it.
## TownTrophies draws the models, BossTrophies knows who earned what; this holds
## the buttons over them.
##
## Example:
##   var court := TrophyCourt.new()
##   court.info_changed.connect(_on_trophy_info_changed)
##   town.add_child(court)
##   court.show_in(backdrop.get_scenery())

## The line for the plinth pointed at; empty when none is.
signal info_changed(text: String)

## A breath before the first new statue comes down, and between two of them.
const FIRST_WAIT_S: float = 0.7
const NEXT_WAIT_S: float = 0.4
const HIGHLIGHT: Color = Color(1.0, 0.9, 0.55, 0.9)

## Default to the autoloads; tests inject their own.
var trophies: BossTrophies = null

var _statues: TownTrophies = null
var _buttons: Array[Button] = []
var _dust: Array[TownBuildingReaction] = []
## Bosses whose statue still has to come down.
var _waiting: Array[StringName] = []
var _wait: float = 0.0


func _ready() -> void:
	name = "TrophyCourt"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if trophies == null:
		trophies = BossTrophies.new(GAchievements, GMissionSelect)
	for index: int in trophies.bosses().size():
		_add_button(index)
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)


## Stands plinths and statues in the town's scenery. Call after each rebuild.
func show_in(scenery: Hd2dScenery) -> void:
	if _statues == null:
		_statues = TownTrophies.new()
		_statues.name = "TownTrophies"
		add_child(_statues)
	_statues.setup(scenery, trophies.bosses())
	refresh()


## Shows every statue as the player last saw it, then lets the new ones down.
func refresh() -> void:
	if _statues == null:
		return
	var bosses: Array[StringName] = trophies.bosses()
	for index: int in bosses.size():
		_statues.place(index, trophies.shown(bosses[index]))
	_waiting = trophies.fresh() if is_visible_in_tree() else ([] as Array[StringName])
	_wait = FIRST_WAIT_S
	set_process(not _waiting.is_empty())


## Keeps keyboard and gamepad off the court while a panel covers the town.
func set_focusable(focusable: bool) -> void:
	for button: Button in _buttons:
		button.focus_mode = Control.FOCUS_ALL if focusable else Control.FOCUS_NONE


## The button over a boss's plinth (for tests and live checks).
func get_button(boss: StringName) -> Button:
	return _buttons[trophies.bosses().find(boss)]


func get_statues() -> TownTrophies:
	return _statues


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = NEXT_WAIT_S
	_raise(_waiting.pop_front())
	set_process(not _waiting.is_empty())


func _raise(boss: StringName) -> void:
	var index: int = trophies.bosses().find(boss)
	var metal: int = trophies.metal(boss)
	trophies.mark_shown(boss)
	_statues.drop(index, metal, func() -> void:
			_dust[index].play(&"keep", Rect2(Vector2.ZERO, _buttons[index].size))
			GEventBus.trophy_raised.emit(boss, metal))


## Coming back to the town is when new statues show; one still in the air when
## he leaves is simply standing next time.
func _on_visibility_changed() -> void:
	refresh()


func _add_button(index: int) -> void:
	var boss: StringName = trophies.bosses()[index]
	var rect: Rect2 = TownTrophies.screen_rect(index)
	var button := Button.new()
	button.name = "Trophy_%s" % boss
	button.flat = true
	button.position = rect.position
	button.size = rect.size
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.border_color = HIGHLIGHT
	frame.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", frame)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, frame)
	button.set_meta(ButtonFeedbackBinder.META_KEY, ButtonFeedbackBinder.KIND_NONE)
	button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)  # trophy_woken has its own
	button.pressed.connect(_on_pressed.bind(index))
	button.mouse_entered.connect(_tell.bind(boss))
	button.focus_entered.connect(_tell.bind(boss))
	button.mouse_exited.connect(info_changed.emit.bind(""))
	button.focus_exited.connect(info_changed.emit.bind(""))
	add_child(button)
	_buttons.append(button)
	var dust := TownBuildingReaction.new()
	button.add_child(dust)
	_dust.append(dust)


func _tell(boss: StringName) -> void:
	info_changed.emit(trophies.info(boss))


func _on_pressed(index: int) -> void:
	var boss: StringName = trophies.bosses()[index]
	_tell(boss)
	if _statues != null and not _waiting.has(boss) and _statues.wake(index):
		GEventBus.trophy_woken.emit(boss)

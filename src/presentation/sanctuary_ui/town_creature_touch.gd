class_name TownCreatureTouch
extends Control

## Petting the Menagerie creatures that wander the Sanctuary town
## (design/quick-specs/creature-care-2026-12-28.md, slice 2): a button follows
## each creature. Pointed at, it stops and looks up; pressed, it is petted by the
## Menagerie's own rule. A small heart floats over a creature that has not been
## petted since the last mission.
## TownCreatureRoamer walks the creatures; this holds the buttons over them.
##
## Example:
##   var touch := TownCreatureTouch.new()
##   touch.info_changed.connect(_on_spot_info_changed)
##   town.add_child(touch)
##   touch.follow(backdrop.get_creature_roamer())

## The line for the creature pointed at; empty when none is.
signal info_changed(text: String)

## Smallest button, so a hare is as easy to hit as a stag.
const MIN_SIZE: Vector2 = Vector2(44.0, 40.0)
## A creature pointed at waits this long after the pointer has left.
const HOVER_HOLD_S: float = 0.4
const FOCUS_HOLD_S: float = 2.5
const HEART_PX: float = 13.0
const HEART_HOVER_PX: float = 18.0
const HEART_GAP_PX: float = 8.0
const HEART_BOB_PX: float = 2.5
const HEART_BOB_S: float = 1.6
const FOCUS_FRAME: Color = TrophyCourt.HIGHLIGHT

var _roamer: TownCreatureRoamer = null
var _buttons: Dictionary[int, Button] = {}
var _care: Dictionary[int, TownCreatureCareView] = {}
var _focusable: bool = true
var _time: float = 0.0


func _ready() -> void:
	name = "TownCreatureTouch"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GEventBus.creature_bond_rank_up.connect(_on_bond_rank_up)


func _exit_tree() -> void:
	GEventBus.creature_bond_rank_up.disconnect(_on_bond_rank_up)


## Follows this roamer's creatures from now on.
func follow(roamer: TownCreatureRoamer) -> void:
	_roamer = roamer
	_sync()


## Keeps keyboard and gamepad off the creatures while a panel covers the town.
func set_focusable(focusable: bool) -> void:
	_focusable = focusable
	for button: Button in _buttons.values():
		button.focus_mode = Control.FOCUS_ALL if focusable else Control.FOCUS_NONE


## The button over a creature, or null when it isn't out (for tests and live checks).
func get_button(creature_id: int) -> Button:
	return _buttons.get(creature_id)


func get_care_view(creature_id: int) -> TownCreatureCareView:
	return _care.get(creature_id)


func _process(delta: float) -> void:
	if _roamer == null or not is_visible_in_tree():
		return
	_time += delta
	_sync()


## One button per roaming creature, each over its creature.
func _sync() -> void:
	var ids: Array[int] = _roamer.get_ids()
	for id: int in _buttons.keys():
		if not ids.has(id):
			_remove(id)
	for id: int in ids:
		if not _buttons.has(id):
			_add(id)
		var button: Button = _buttons[id]
		var rect: Rect2 = _roamer.screen_rect(id)
		button.size = rect.size.max(MIN_SIZE)
		button.position = rect.get_center() - button.size * 0.5
		if button.is_hovered():
			_roamer.attend(id, HOVER_HOLD_S)
		button.queue_redraw()


func _add(id: int) -> void:
	var button := Button.new()
	button.name = "Creature_%d" % id
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL if _focusable else Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.border_color = FOCUS_FRAME
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(8)
	button.add_theme_stylebox_override("focus", frame)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.set_meta(ButtonFeedbackBinder.META_KEY, ButtonFeedbackBinder.KIND_NONE)
	button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)  # creature_petted has its own
	button.pressed.connect(_on_pressed.bind(id))
	button.mouse_entered.connect(_tell.bind(id))
	button.focus_entered.connect(_on_focused.bind(id))
	button.mouse_exited.connect(info_changed.emit.bind(""))
	button.focus_exited.connect(info_changed.emit.bind(""))
	button.draw.connect(_draw_waiting_heart.bind(button, id))
	add_child(button)
	_buttons[id] = button
	_care[id] = TownCreatureCareView.new(_roamer, id)
	button.add_child(_care[id])


func _remove(id: int) -> void:
	var button: Button = _buttons[id]
	if button.is_hovered() or button.has_focus():
		info_changed.emit("")
	_buttons.erase(id)
	_care.erase(id)
	button.queue_free()


func _on_focused(id: int) -> void:
	_roamer.attend(id, FOCUS_HOLD_S)
	_tell(id)


func _on_pressed(id: int) -> void:
	var creature: CreatureInstance = GMenagerie.get_creature(id)
	if creature == null:
		return
	var missed: bool = not creature.petted
	if GMenagerie.pet_creature(id):
		_care[id].play_pet(creature.species, missed)
		_tell(id)


func _on_bond_rank_up(creature_id: int, rank: int) -> void:
	if _care.has(creature_id) and is_visible_in_tree():
		_care[creature_id].play_rank_up(GMenagerie.get_creature(creature_id).species, tr("MENAGERIE_BOND_%d" % rank))


func _tell(id: int) -> void:
	var creature: CreatureInstance = GMenagerie.get_creature(id)
	if creature == null:
		return
	info_changed.emit(tr("TOWN_CREATURE_PETTED" if creature.petted else "TOWN_CREATURE_WAITING") % [
			String(creature.species).capitalize(), tr("MENAGERIE_BOND_%d" % Menagerie.bond_rank(creature))])


func _draw_waiting_heart(button: Button, id: int) -> void:
	var creature: CreatureInstance = GMenagerie.get_creature(id)
	if creature == null or creature.petted:
		return
	var bob: float = 0.0 if ReduceMotion.enabled() else sin(TAU * _time / HEART_BOB_S + id) * HEART_BOB_PX
	BondHearts.paint(button, Vector2(button.size.x * 0.5, bob - HEART_GAP_PX),
			HEART_HOVER_PX if button.is_hovered() or button.has_focus() else HEART_PX)

class_name UiAudioBinder
extends Node

## Auto-hooks every `BaseButton` and `Slider` (hover tick only) in the tree and dispatches UI audio cues
## (hover / click / confirm / cancel / denial) through an injected dispatch callable.
##
## Spec: docs/superpowers/specs/2026-09-27-ui-audio-cues-design.md §3-§4.
##
## Per-button override: set node meta `ui_audio` to `KIND_CONFIRM`,
## `KIND_CANCEL`, `KIND_PAGE` or `KIND_NONE`; absent means an ordinary click. Example:
## `button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)`.
##
## A disabled `BaseButton` emits no `pressed`, so denial is detected from
## `gui_input` and `button.disabled` is read at press time, never cached.
##
## The hover tick answers the player only: the pointer moving onto a usable button, or a direction
## or Tab key (or the gamepad) moving the focus to one. A button that appears or scrolls under a
## resting pointer, or that a screen focuses as it opens, stays silent. It plays for every kind,
## `KIND_NONE` included, since that one is about the press.

const META_KEY: StringName = &"ui_audio"
const KIND_CONFIRM: StringName = &"confirm"
const KIND_CANCEL: StringName = &"cancel"
const KIND_PAGE: StringName = &"page"
const KIND_NONE: StringName = &"none"
const CUE_CLICK: StringName = &"ui_click"
const CUE_CONFIRM: StringName = &"ui_confirm"
const CUE_CANCEL: StringName = &"ui_cancel"
const CUE_PAGE: StringName = &"page_turned"
const CUE_DENIED: StringName = &"ui_denied"
const CUE_HOVER: StringName = &"ui_hover"

## Sweeping across a row of buttons ticks at most this often; also the quiet time after any other
## cue from here, so a click is never followed by a tick for the button that slid under the pointer.
const HOVER_MIN_GAP_MSEC: int = 70
## The actions Godot moves the focus with.
const _FOCUS_ACTIONS: Array[StringName] = [&"ui_left", &"ui_right", &"ui_up", &"ui_down", &"ui_focus_next", &"ui_focus_prev"]

## Lazy prune: sweep entries of destroyed buttons once `_hooks` has grown by
## this many since the last sweep (buttons leaving the tree keep their hook,
## so pruning is keyed on real destruction, not tree exit).
const PRUNE_INTERVAL: int = 64

const _HOOKED_META: StringName = &"_ui_audio_hooked"

var _dispatch: Callable
var _tree: SceneTree
## button instance id -> [[signal name, Callable], ...], kept so
## `_exit_tree()` disconnects exactly what was connected (EventBus Rule 6).
var _hooks: Dictionary[int, Array] = {}
var _last_pruned_size: int = 0
var _last_cue_msec: int = -HOVER_MIN_GAP_MSEC
## The button the pointer came onto last, and the frame it did.
var _entered_id: int = 0
var _entered_frame: int = -1
## The frame of the player's last focus-moving key or gamepad press.
var _navigated_frame: int = -1


## Maps a button's `ui_audio` meta value to a cue name. `none` -> `&""`
## (no cue); null or any unknown value -> `CUE_CLICK`.
static func cue_for(kind: Variant) -> StringName:
	if kind is StringName or kind is String:
		match StringName(kind):
			KIND_CONFIRM:
				return CUE_CONFIRM
			KIND_CANCEL:
				return CUE_CANCEL
			KIND_PAGE:
				return CUE_PAGE
			KIND_NONE:
				return &""
	return CUE_CLICK


## True for input that would press a focused or pointed-at button: a left click, or the accept key
## or gamepad button (a held key's repeats don't count).
static func is_press(event: InputEvent) -> bool:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null:
		return mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	return event.is_action_pressed(&"ui_accept")


## `dispatch` has signature `(cue: StringName)`. Hooks every button already in
## `tree.root` and every one that enters later.
func setup(dispatch: Callable, tree: SceneTree) -> void:
	_dispatch = dispatch
	_tree = tree
	if not _tree.node_added.is_connected(_on_node_added):
		_tree.node_added.connect(_on_node_added)
	_hook_existing(_tree.root)


func hooked_count() -> int:
	return _hooks.size()


func _hook_existing(node: Node) -> void:
	_on_node_added(node)
	for child: Node in node.get_children(true):
		_hook_existing(child)


func _hook(button: Control) -> void:
	if button.has_meta(_HOOKED_META):
		return
	button.set_meta(_HOOKED_META, true)
	var links: Array = [
		[&"gui_input", _on_gui_input.bind(button)],
		[&"mouse_entered", _on_mouse_entered.bind(button)],
		[&"focus_entered", _on_focus_entered.bind(button)],
	]
	if button is BaseButton:
		links.append([&"pressed", _on_pressed.bind(button)])
	for link: Array in links:
		button.connect(link[0], link[1])
	_hooks[button.get_instance_id()] = links
	if _hooks.size() > _last_pruned_size + PRUNE_INTERVAL:
		_prune()


## Erases entries whose button has been freed.
func _prune() -> void:
	for id: int in _hooks.keys():
		if not is_instance_valid(instance_from_id(id)):
			_hooks.erase(id)
	_last_pruned_size = _hooks.size()


func _on_pressed(button: BaseButton) -> void:
	# get_meta() with a null default still logs an engine error for a missing key, so test has_meta first.
	var kind: Variant = button.get_meta(META_KEY) if button.has_meta(META_KEY) else null
	var cue: StringName = cue_for(kind)
	if cue != &"":
		_play(cue)


func _on_gui_input(event: InputEvent, button: Control) -> void:
	_note_navigation(event)
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		# Godot sends the motion that brought the pointer here right after `mouse_entered`. An entry
		# without one means the button came to the pointer.
		if _entered_id == button.get_instance_id():
			_entered_id = 0
			if _entered_frame == Engine.get_process_frames() and motion.relative != Vector2.ZERO:
				_play_hover(button)
	elif button is BaseButton and not _is_usable(button) and is_press(event):
		_play(CUE_DENIED)


func _on_mouse_entered(button: Control) -> void:
	_entered_id = button.get_instance_id()
	_entered_frame = Engine.get_process_frames()


func _on_focus_entered(button: Control) -> void:
	if _navigated_frame == Engine.get_process_frames():
		_play_hover(button)


## Also sees keys whose focus owner is not hooked (a list). Dialogs are windows
## of their own and don't pass by here; their buttons report through `_on_gui_input`.
func _input(event: InputEvent) -> void:
	_note_navigation(event)


func _note_navigation(event: InputEvent) -> void:
	if event is InputEventMouse:
		return
	for action: StringName in _FOCUS_ACTIONS:
		if event.is_action_pressed(action, true):
			_navigated_frame = Engine.get_process_frames()
			return


static func _is_usable(control: Control) -> bool:
	return (control as Slider).editable if control is Slider else not (control as BaseButton).disabled


func _play_hover(button: Control) -> void:
	if _is_usable(button) and Time.get_ticks_msec() - _last_cue_msec >= HOVER_MIN_GAP_MSEC:
		_play(CUE_HOVER)


func _play(cue: StringName) -> void:
	if _dispatch.is_valid():
		_last_cue_msec = Time.get_ticks_msec()
		_dispatch.call(cue)


func _on_node_added(node: Node) -> void:
	if node is BaseButton or node is Slider:
		_hook(node as Control)


func _exit_tree() -> void:
	_cleanup()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_cleanup()


func _cleanup() -> void:
	if _tree != null and _tree.node_added.is_connected(_on_node_added):
		_tree.node_added.disconnect(_on_node_added)
	for id: int in _hooks:
		var obj: Object = instance_from_id(id)
		if obj == null or not is_instance_valid(obj):
			continue
		var button: Control = obj as Control
		if button == null:
			continue
		for link: Array in _hooks[id]:
			if button.is_connected(link[0], link[1]):
				button.disconnect(link[0], link[1])
		button.remove_meta(_HOOKED_META)
	_hooks.clear()
	_last_pruned_size = 0

class_name ButtonFeedbackBinder
extends Node

## Auto-hooks every button in the tree (`Button` and `TextureButton` alike, e.g. the Main Menu's
## art plates; checkboxes and toggle switches are skipped) with tactile feedback: a small scale-up while hovered or
## focused (mouse and gamepad alike), a dip while pressed, a bounce past its size on release, and
## a short shake when a blocked (disabled) button is clicked. The visual sibling of
## `UiAudioBinder`, which gives the same buttons their click sounds.
##
## Runs in real time: game speed, hit stop, slow motion and pausing never change it.
##
## A button that also wants a pulse of its own calls `pop()`, so one tween owns its scale. Opt out
## per button with `button.set_meta(ButtonFeedbackBinder.META_KEY, ButtonFeedbackBinder.KIND_NONE)`.
## Honors `ReduceMotion`: with reduced motion on, nothing scales or shakes.
##
## Usage: `var binder := ButtonFeedbackBinder.new(); add_child(binder); binder.setup(get_tree())`

const META_KEY: StringName = &"ui_feedback"
const KIND_NONE: StringName = &"none"

const HOVER_SCALE: float = 1.04
const PRESS_SCALE: float = 0.92
## How far a released button swings past its resting size before it settles.
const BOUNCE_SCALE: float = 1.12
## Pixel caps on how far a button may grow/shrink along its longer side, so a full-width list row
## gets a subtle nudge instead of spilling ~40 px past the screen edges (seen live on Mission
## Select). Small buttons are unaffected: the percentage limit is the binding one for them.
const MAX_HOVER_GROWTH_PX: float = 12.0
const MAX_PRESS_SHRINK_PX: float = 18.0
const MAX_BOUNCE_GROWTH_PX: float = 22.0
const HOVER_DURATION: float = 0.08
const PRESS_DURATION: float = 0.05
const BOUNCE_DURATION: float = 0.08
const SETTLE_DURATION: float = 0.14
## Blocked click: a turn to and fro about the centre. Rotation, because containers own a button's
## position. The pixel cap keeps the ends of a wide button from swinging far.
const SHAKE_DEGREES: float = 4.0
const MAX_SHAKE_PX: float = 4.0
const SHAKE_STEP_DURATION: float = 0.04

const TOGGLE_GLOW: float = 1.7
const TOGGLE_GLOW_SECONDS: float = 0.35

const _HOOKED_META: StringName = &"_ui_feedback_hooked"
const _TWEEN_META: StringName = &"_ui_feedback_tween"
const _SHAKE_META: StringName = &"_ui_feedback_shake"

var _tree: SceneTree
## Focus only counts as "hovered" while the player is driving the UI with keyboard/gamepad. With
## the mouse in use the focus ring is hidden, and an enlarged-but-unpointed button reads as a bug.
## Static so `pop()` settles a button at the same size the binder would.
static var _using_mouse: bool = false


## Hooks every button already under `tree.root` and every one added later.
func setup(tree: SceneTree) -> void:
	_tree = tree
	_using_mouse = false
	if not _tree.node_added.is_connected(_on_node_added):
		_tree.node_added.connect(_on_node_added)
	_hook_existing(_tree.root)


## The scale a button of `size` should rest at for its current hover/focus state.
static func rest_scale(hovered: bool, size: Vector2 = Vector2.ZERO) -> Vector2:
	if not hovered:
		return Vector2.ONE
	var longest: float = maxf(size.x, size.y)
	var factor: float = HOVER_SCALE if longest <= 0.0 else minf(HOVER_SCALE, 1.0 + MAX_HOVER_GROWTH_PX / longest)
	return Vector2.ONE * factor


## The momentary press scale for a button of `size`.
static func press_scale(size: Vector2) -> Vector2:
	var longest: float = maxf(size.x, size.y)
	var factor: float = PRESS_SCALE if longest <= 0.0 else maxf(PRESS_SCALE, 1.0 - MAX_PRESS_SHRINK_PX / longest)
	return Vector2.ONE * factor


## The largest scale a button of `size` reaches as it springs back from a press.
static func bounce_scale(size: Vector2) -> Vector2:
	var longest: float = maxf(size.x, size.y)
	var factor: float = BOUNCE_SCALE if longest <= 0.0 else minf(BOUNCE_SCALE, 1.0 + MAX_BOUNCE_GROWTH_PX / longest)
	return Vector2.ONE * factor


## How far (radians) a blocked button of `size` turns to each side.
static func shake_angle(size: Vector2) -> float:
	var longest: float = maxf(size.x, size.y)
	var angle: float = deg_to_rad(SHAKE_DEGREES)
	return angle if longest <= 0.0 else minf(angle, MAX_SHAKE_PX / (longest * 0.5))


## Swells `button` to `peak` times its size and back to rest over `duration` seconds, for news
## that belongs to the button (e.g. the tower it armed was placed). Works on a disabled one too.
static func pop(button: BaseButton, peak: float, duration: float) -> void:
	if not _may_move(button):
		return
	var rest: Vector2 = rest_scale(_is_hovered(button) and not button.disabled, button.size)
	var tween: Tween = _restart(button)
	tween.tween_property(button, "scale", Vector2.ONE * peak, duration * 0.5)
	tween.tween_property(button, "scale", rest, duration * 0.5)


## True for the button kinds that get feedback: everything but checkbox/toggle-switch controls,
## where scaling the whole row reads as noise rather than a press.
static func is_eligible(node: Node) -> bool:
	return node is BaseButton and not (node is CheckBox or node is CheckButton)


func _hook_existing(node: Node) -> void:
	_on_node_added(node)
	for child: Node in node.get_children(true):
		_hook_existing(child)


func _hook(button: BaseButton) -> void:
	if button.has_meta(_HOOKED_META):
		return
	button.set_meta(_HOOKED_META, true)
	# Bound callables keep a reference to the button only through the button's own signals, so
	# they die with it: no registry to prune, nothing to disconnect on the button's side.
	button.mouse_entered.connect(_on_hover.bind(button, true))
	button.mouse_exited.connect(_on_hover.bind(button, false))
	button.focus_entered.connect(_on_hover.bind(button, true))
	button.focus_exited.connect(_on_hover.bind(button, false))
	button.button_down.connect(_on_button_down.bind(button))
	button.button_up.connect(_on_button_up.bind(button))
	button.gui_input.connect(_on_gui_input.bind(button))


static func _wants_feedback(button: BaseButton) -> bool:
	return not button.disabled and _may_move(button)


static func _may_move(button: BaseButton) -> bool:
	if ReduceMotion.enabled() or not button.is_inside_tree():
		return false
	return not (button.has_meta(META_KEY) and StringName(button.get_meta(META_KEY)) == KIND_NONE)


static func _is_hovered(button: BaseButton) -> bool:
	return button.is_hovered() or (button.has_focus() and not _using_mouse)


## Tracks the active input device; on a switch, re-settles the focused button so it grows or
## shrinks to match whether its focus is now meaningful.
func _input(event: InputEvent) -> void:
	var mouse: bool
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		mouse = true
	elif event is InputEventKey or event is InputEventJoypadButton:
		mouse = false
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
		mouse = false  # ignore stick drift below a deliberate push
	else:
		return
	if mouse == _using_mouse:
		return
	_using_mouse = mouse
	var viewport: Viewport = get_viewport()
	var focused: Control = viewport.gui_get_focus_owner() if viewport != null else null
	if focused != null and focused.has_meta(_HOOKED_META):
		_on_hover(focused as BaseButton, false)


func _on_hover(button: BaseButton, _entered: bool) -> void:
	if _wants_feedback(button):
		_tween_to(button, rest_scale(_is_hovered(button), button.size), HOVER_DURATION, Tween.TRANS_SINE)
	elif button.is_inside_tree() and button.has_meta(_TWEEN_META):
		# Became disabled/opted-out mid-hover: settle back rather than stay enlarged.
		_tween_to(button, Vector2.ONE, HOVER_DURATION, Tween.TRANS_SINE)


func _on_button_down(button: BaseButton) -> void:
	if _wants_feedback(button):
		_tween_to(button, press_scale(button.size), PRESS_DURATION, Tween.TRANS_SINE)


func _on_button_up(button: BaseButton) -> void:
	if not is_instance_valid(button) or not button.is_inside_tree():
		return
	var hovered: bool = _is_hovered(button)
	if _wants_feedback(button) and hovered:
		_bounce(button)
	elif _wants_feedback(button) or button.has_meta(_TWEEN_META):
		# Dragged off before letting go (nothing was pressed), or the press disabled the button.
		_tween_to(button, rest_scale(hovered and not button.disabled, button.size), SETTLE_DURATION, Tween.TRANS_SINE)


## A disabled button emits no `button_down`, so a blocked click is read from its raw input.
func _on_gui_input(event: InputEvent, button: BaseButton) -> void:
	if button.disabled and UiAudioBinder.is_press(event) and _may_move(button):
		_shake(button)


## Springs a pressed button back: past its resting size, then down to it. A click quicker than the
## dip finishes the dip first, so even the shortest tap is seen.
static func _bounce(button: BaseButton) -> void:
	var tween: Tween = _restart(button)
	var pressed_scale: Vector2 = press_scale(button.size)
	var left: float = clampf((button.scale.x - pressed_scale.x) / (1.0 - pressed_scale.x), 0.0, 1.0)
	if left > 0.05:
		tween.tween_property(button, "scale", pressed_scale, PRESS_DURATION * left).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "scale", bounce_scale(button.size), BOUNCE_DURATION).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "scale", rest_scale(true, button.size), SETTLE_DURATION).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


static func _shake(button: BaseButton) -> void:
	var tween: Tween = _restart(button, _SHAKE_META)
	var angle: float = shake_angle(button.size)
	for target: float in [angle, -angle, angle * 0.5, 0.0]:
		tween.tween_property(button, "rotation", target, SHAKE_STEP_DURATION).set_trans(Tween.TRANS_SINE)


static func _tween_to(button: BaseButton, target: Vector2, duration: float, trans: Tween.TransitionType) -> void:
	_restart(button).tween_property(button, "scale", target, duration).set_trans(trans).set_ease(Tween.EASE_OUT)


## Stops the tween kept under `meta` and returns a fresh one that runs in real time, also while
## the tree is paused (a button that pauses or resumes the game must still finish its bounce).
static func _restart(button: BaseButton, meta: StringName = _TWEEN_META) -> Tween:
	var previous: Variant = button.get_meta(meta) if button.has_meta(meta) else null
	if previous is Tween and (previous as Tween).is_valid():
		(previous as Tween).kill()
	button.pivot_offset = button.size * 0.5
	var tween: Tween = button.create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	button.set_meta(meta, tween)
	return tween


func _on_node_added(node: Node) -> void:
	if is_eligible(node):
		_hook(node as BaseButton)
	elif node is CheckBox or node is CheckButton:
		_hook_toggle(node as BaseButton)


## Checkboxes and switches lie in rows, so they light up for a moment instead of moving.
func _hook_toggle(button: BaseButton) -> void:
	if button.has_meta(_HOOKED_META):
		return
	button.set_meta(_HOOKED_META, true)
	button.pressed.connect(func() -> void: glow(button))


## Lights `button` up and lets it fade back. Example: ButtonFeedbackBinder.glow(check_button)
static func glow(button: BaseButton) -> void:
	if not button.is_inside_tree():
		return
	var tween: Tween = _restart(button)
	button.self_modulate = Color(TOGGLE_GLOW, TOGGLE_GLOW, TOGGLE_GLOW)
	tween.tween_property(button, "self_modulate", Color.WHITE, TOGGLE_GLOW_SECONDS)


func _exit_tree() -> void:
	if _tree != null and _tree.node_added.is_connected(_on_node_added):
		_tree.node_added.disconnect(_on_node_added)

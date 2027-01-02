class_name PadBuildCursor
extends Node2D

## Gamepad building: a cell cursor for the planning phases (SCOUT, INTERMISSION).
## A opens it; the D-pad or left stick steps it one cell per tap and repeats while held;
## A confirms the cell, B steps back. While a HUD button has focus the same inputs belong
## to the HUD, and B hands them back to the map. The hero stands still meanwhile.
## Mouse or keyboard input closes the cursor, and so does a wave starting.
##
## It knows nothing about towers: MissionScene listens to the signals and does the work.
##
## Usage:
##   cursor.can_open = func() -> bool: return _gameplay_root.visible
##   cursor.confirmed.connect(_on_pad_confirmed)

signal opened()
signal closed()
signal moved(cell: Vector2i)
## A on the map, over `cell`.
signal confirmed(cell: Vector2i)
## B on the map.
signal cancelled()
## B while a HUD button had focus; the map has the input again.
signal hud_left()
signal undo_pressed()
signal ready_pressed()
signal hold_pressed()
signal auto_start_pressed()
## A during a wave, when there is no cursor.
signal wave_action_pressed()

const BUILD_PHASES: Array[String] = ["SCOUT", "INTERMISSION"]
const REPEAT_DELAY: float = 0.3
const REPEAT_INTERVAL: float = 0.09
## Mouse travel in one event that counts as picking up the mouse, px.
const MOUSE_WAKE_PX: float = 3.0
const STICK_DEADZONE: float = 0.5
const COLOR: Color = Color(1.0, 0.86, 0.45)
const OUTLINE: Color = Color(0.1, 0.07, 0.03, 0.85)
const NO_CELL: Vector2i = Vector2i(-1, -1)

## Extra condition for opening, on top of the phase.
var can_open: Callable = func() -> bool: return true
## Ground point -> px it is drawn up the screen (hills).
var lift_source: Callable = func(_point: Vector2) -> float: return 0.0
## Off while a tower ghost marks the cell instead.
var show_marker: bool = true:
	set(value):
		if show_marker != value:
			show_marker = value
			_refresh_marker()

var _active: bool = false
var _cell: Vector2i = NO_CELL
var _phase: String = ""
var _pad_in_use: bool = false
var _held: Vector2i = Vector2i.ZERO
var _repeat_left: float = 0.0


func _ready() -> void:
	z_index = 50
	visible = false
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


func is_active() -> bool:
	return _active


func get_cell() -> Vector2i:
	return _cell


## True while the gamepad is the last device used and building is possible.
func wants_prompts() -> bool:
	return _pad_in_use and _can_build()


## True while the gamepad is the last device used and a wave is being fought.
func is_wave_action_available() -> bool:
	return _pad_in_use and _phase == "WAVE_ACTIVE" and bool(can_open.call())


## True while a HUD button, not the map, takes the gamepad's input.
func is_in_hud() -> bool:
	return _active and get_viewport().gui_get_focus_owner() != null


func open() -> void:
	if _active or not _can_build():
		return
	_active = true
	_held = _read_direction()
	get_viewport().gui_release_focus()
	if not GGrid.is_in_bounds(_cell):
		_cell = GGrid.world_to_cell(GGrid.get_world_rect().get_center())
	_refresh_marker()
	opened.emit()
	moved.emit(_cell)


func close() -> void:
	if not _active:
		return
	_active = false
	get_viewport().gui_release_focus()
	_refresh_marker()
	closed.emit()


## Forgets the last cell (a new mission has another map).
func reset() -> void:
	close()
	_cell = NO_CELL


## Moves the cursor by `step` cells, stopping at the map's edge.
func step(step_by: Vector2i) -> void:
	var last: Vector2i = GGrid.world_to_cell(GGrid.get_world_rect().end - Vector2.ONE)
	var target: Vector2i = (_cell + step_by).clamp(Vector2i.ZERO, last)
	if target == _cell:
		return
	_cell = target
	_refresh_marker()
	moved.emit(_cell)


func _input(event: InputEvent) -> void:
	var is_pad: bool = event is InputEventJoypadButton \
			or event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) >= STICK_DEADZONE
	if not is_pad:
		if _is_other_device(event):
			_pad_in_use = false
			close()
		return
	_pad_in_use = true
	if not _active:
		if event.is_action_pressed(&"build") and _can_build():
			open()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"build") and is_wave_action_available():
			get_viewport().set_input_as_handled()  # before a HUD button the mouse left focused
			wave_action_pressed.emit()
		return
	if is_in_hud():
		if event.is_action_pressed(&"ui_cancel"):
			release_hud()
			hud_left.emit()
			get_viewport().set_input_as_handled()
		return
	# Handled before the signals: they may focus a button, which must not get this press too.
	if event.is_action_pressed(&"build"):
		get_viewport().set_input_as_handled()
		confirmed.emit(_cell)
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
	elif event.is_action_pressed(&"undo_placement"):
		get_viewport().set_input_as_handled()
		undo_pressed.emit()
	elif event.is_action_pressed(&"start_wave"):
		get_viewport().set_input_as_handled()
		ready_pressed.emit()
	elif event.is_action_pressed(&"hold_countdown"):
		get_viewport().set_input_as_handled()
		hold_pressed.emit()
	elif event.is_action_pressed(&"auto_start_waves"):
		get_viewport().set_input_as_handled()
		auto_start_pressed.emit()


## Gives the input back to the map without stepping on a direction still held.
func release_hud() -> void:
	_held = _read_direction()
	_repeat_left = REPEAT_DELAY
	get_viewport().gui_release_focus()


func _process(delta: float) -> void:
	if _active:
		tick(delta, _read_direction())


## Steps the cursor for `delta` s with `direction` held. Runs from _process; tests call it.
func tick(delta: float, direction: Vector2i) -> void:
	if is_in_hud():
		_held = direction
		_repeat_left = REPEAT_DELAY
		return
	if direction != _held:
		# Only a newly pushed axis steps, so rolling the stick into a diagonal moves one cell each way.
		var fresh := Vector2i(
				direction.x if direction.x != _held.x else 0, direction.y if direction.y != _held.y else 0)
		_held = direction
		_repeat_left = REPEAT_DELAY
		if fresh != Vector2i.ZERO:
			step(fresh)
		return
	if direction == Vector2i.ZERO:
		return
	_repeat_left -= delta
	if _repeat_left <= 0.0:
		_repeat_left += REPEAT_INTERVAL
		step(direction)


func _read_direction() -> Vector2i:
	return Vector2i(
			int(Input.is_action_pressed(&"ui_right")) - int(Input.is_action_pressed(&"ui_left")),
			int(Input.is_action_pressed(&"ui_down")) - int(Input.is_action_pressed(&"ui_up")))


func _can_build() -> bool:
	return _phase in BUILD_PHASES and bool(can_open.call())


func _is_other_device(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		return (event as InputEventMouseMotion).screen_relative.length() >= MOUSE_WAKE_PX
	return event is InputEventMouseButton or event is InputEventKey and event.is_pressed()


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_phase = new_phase
	if not new_phase in BUILD_PHASES:
		close()


func _refresh_marker() -> void:
	visible = _active and show_marker
	if _active:
		var center: Vector2 = GGrid.cell_to_world(_cell)
		position = center - Vector2(0.0, lift_source.call(center))
	queue_redraw()


## Four gold corner brackets around the cell, dark-edged so they read on sand and grass.
func _draw() -> void:
	var half: float = GGrid.get_cell_size() * 0.5 - 2.0
	var arm: float = half * 0.55
	draw_rect(Rect2(-half, -half, half * 2.0, half * 2.0), Color(COLOR, 0.14))
	for pass_style: Array in [[OUTLINE, 7.0], [COLOR, 3.5]]:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var tip: Vector2 = corner * half
			draw_polyline(PackedVector2Array([tip - Vector2(corner.x * arm, 0.0), tip,
					tip - Vector2(0.0, corner.y * arm)]), pass_style[0], pass_style[1])

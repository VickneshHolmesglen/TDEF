class_name PadBuildWheel
extends Control

## Gamepad build menu: the towers (on the lane the traps) in a ring around the build cursor's
## cell, twelve to a page. Point the stick at one, or step round with the D-pad's left and
## right; LB, RB and the D-pad's up and down turn the page; A picks. The middle stays open, so
## the ghost of the tower pointed at shows on its cell.
##
## It takes input by holding the focus: whatever takes the focus away (B, the mouse, a dialog)
## closes it. It knows nothing about building: PlanningCluster fills it and acts on the signals.
##
## Example:
##   wheel.open([{id = &"archer", title = "Archer", icon = texture, affordable = true,
##           mark = {role = "ranged", price = "50g"}}], &"archer", Vector2(640, 360))

## The choice pointed at changed, also when the wheel opens.
signal looked_at(id: StringName)
## A on a choice that can be paid for; the wheel is already closed.
signal picked(id: StringName)
## A on a choice that costs too much; the wheel stays open.
signal denied(id: StringName)
## Y: the player wants the list instead.
signal list_wanted()
signal closed()

const PAGE_SIZE: int = 12
const RADIUS: float = 116.0  ## to the middle of the tiles
const INNER: float = 86.0
const OUTER: float = 146.0
const ICON_SIZE: float = 46.0
const LOOKED_AT_SCALE: float = 1.25
## Name, price and page dots, under the ring, or over it low on the map.
const PLATE_SIZE: Vector2 = Vector2(210.0, 54.0)
const PLATE_GAP: float = 6.0
const EDGE: float = 8.0
## The build list and the stats of the tower pointed at stand on the left.
const LEFT_PANEL: float = 160.0
## Kept free at the bottom for the button hints.
const BOTTOM_ROOM: float = 92.0
const POINT_DEADZONE: float = 0.5
const OPEN_SECONDS: float = 0.12
const TITLE_SIZE: int = 16
const PRICE_SIZE: int = 13
const BACK_COLOR: Color = Color(0.09, 0.1, 0.13, 0.95)
const SLICE_COLOR: Color = Color(0.95, 0.78, 0.36, 0.34)
const GOLD: Color = Color(0.95, 0.78, 0.36)
const OUTLINE: Color = Color(0.1, 0.07, 0.03)
const TRAP_BACK: Color = Color(0.62, 0.53, 0.36)  ## road: a tar pool is as dark as the ring
const POOR_TINT: Color = Color(0.55, 0.55, 0.6, 0.55)

var _choices: Array[Dictionary] = []
var _index: int = 0
var _cost_here: int = -1
var _cell_at: Vector2 = Vector2.ZERO
var _stick: Vector2 = Vector2.ZERO
var _age: float = OPEN_SECONDS


func _init() -> void:
	name = &"PadBuildWheel"
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	visible = false
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	focus_exited.connect(close)


## Shows `choices` (see the class example) around the screen point `at`, pointing at
## `preferred` if it is there and can be paid for, else at the first one that can.
func open(choices: Array[Dictionary], preferred: StringName, at: Vector2) -> void:
	if choices.is_empty():
		return
	_choices = choices
	_cell_at = at
	_stick = Vector2.ZERO
	_index = 0
	for i: int in range(choices.size() - 1, -1, -1):
		if choices[i].affordable:
			_index = i
	for i: int in choices.size():
		if choices[i].id == preferred and choices[i].affordable:
			_index = i
	_age = OPEN_SECONDS if ReduceMotion.enabled() else 0.0
	visible = true
	grab_focus()
	queue_redraw()
	looked_at.emit(_choices[_index].id)


func close() -> void:
	if not visible:
		return
	visible = false
	if has_focus():
		release_focus()
	closed.emit()


## What the choice pointed at costs on its cell, when that differs (hills cost more).
func show_cost(gold: int) -> void:
	if gold != _cost_here:
		_cost_here = gold
		queue_redraw()


func page_count() -> int:
	return ceili(_choices.size() / float(PAGE_SIZE))


## The choice pointed at, or "" while closed.
func current() -> StringName:
	return _choices[_index].id if visible else &""


## Which of `count` slices a stick pushed along `direction` points at; slice 0 is at the
## top and they run clockwise.
## Example: slice_at(Vector2.RIGHT, 4) -> 1
static func slice_at(direction: Vector2, count: int) -> int:
	return posmod(roundi((direction.angle() + PI * 0.5) / TAU * count), count)


## True when there is no room for the name plate under a ring around `at`.
static func plate_on_top(at: Vector2, view: Vector2) -> bool:
	return at.y > view.y - OUTER - PLATE_GAP - PLATE_SIZE.y - BOTTOM_ROOM


## Where the ring's middle goes for a cell at `at`: on it, or as near as a screen of size
## `view` allows beside the build list, the name plate and the button hints.
static func middle_for(at: Vector2, view: Vector2) -> Vector2:
	var low := Vector2(LEFT_PANEL + OUTER + EDGE, OUTER + EDGE)
	var high := Vector2(view.x - OUTER - EDGE, view.y - OUTER - BOTTOM_ROOM)
	return at.clamp(low, high.max(low))


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventJoypadMotion
	if motion != null:
		if motion.axis == JOY_AXIS_LEFT_X:
			_stick.x = motion.axis_value
		elif motion.axis == JOY_AXIS_LEFT_Y:
			_stick.y = motion.axis_value
		else:
			return
		accept_event()  # the stick must not also walk the focus through the HUD
		if _stick.length() >= POINT_DEADZONE:
			_look_at(_page_start() + slice_at(_stick, _page_length()))
		return
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed:
		return
	match button.button_index:
		JOY_BUTTON_A: _pick()
		JOY_BUTTON_Y: list_wanted.emit()
		JOY_BUTTON_DPAD_RIGHT: _look_at(posmod(_index + 1, _choices.size()))
		JOY_BUTTON_DPAD_LEFT: _look_at(posmod(_index - 1, _choices.size()))
		JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_DPAD_DOWN: _turn_page(1)
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_UP: _turn_page(-1)
		_: return
	accept_event()


func _pick() -> void:
	var choice: Dictionary = _choices[_index]
	if not choice.affordable:
		denied.emit(choice.id)
		return
	close()
	picked.emit(choice.id)


func _look_at(index: int) -> void:
	if index == _index:
		return
	_index = index
	queue_redraw()
	looked_at.emit(_choices[_index].id)


## Keeps pointing the same way, as far as the other page has that many.
func _turn_page(by: int) -> void:
	var page: int = posmod(_index / PAGE_SIZE + by, page_count())
	_look_at(mini(page * PAGE_SIZE + _index % PAGE_SIZE, _choices.size() - 1))


func _page_start() -> int:
	return _index - _index % PAGE_SIZE


func _page_length() -> int:
	return mini(PAGE_SIZE, _choices.size() - _page_start())


func _process(delta: float) -> void:
	if visible and _age < OPEN_SECONDS:
		_age += delta
		queue_redraw()


func _draw() -> void:
	if _choices.is_empty():
		return
	var middle: Vector2 = middle_for(_cell_at, get_viewport_rect().size)
	var grown: float = lerpf(0.8, 1.0, ease(clampf(_age / OPEN_SECONDS, 0.0, 1.0), 0.4))
	var pose := Transform2D(0.0, Vector2.ONE * grown, 0.0, middle)
	var start: int = _page_start()
	var count: int = _page_length()
	var slice: float = TAU / count
	var looked: int = _index - start
	var looked_angle: float = looked * slice - PI * 0.5
	var half: float = minf(slice, TAU / 6.0) * 0.5  # a page of two must not light up half the ring
	var batch := ShapeBatch.new()
	var plate_top: float = OUTER + PLATE_GAP
	if plate_on_top(_cell_at, get_viewport_rect().size):
		plate_top = -plate_top - PLATE_SIZE.y
	if middle.distance_to(_cell_at) > INNER:  # near an edge the ring stands beside its cell
		var toward: Vector2 = middle.direction_to(_cell_at)
		batch.line(middle + toward * OUTER, _cell_at, OUTLINE, 6.0)
		batch.line(middle + toward * OUTER, _cell_at, GOLD, 3.0)
	batch.pose = pose
	batch.arc(Vector2.ZERO, Vector2.ONE * (INNER + OUTER) * 0.5, 0.0, TAU, 64, BACK_COLOR, OUTER - INNER)
	batch.arc(Vector2.ZERO, Vector2.ONE * (INNER + OUTER) * 0.5, looked_angle - half, looked_angle + half, 16,
			SLICE_COLOR, OUTER - INNER)
	batch.arc(Vector2.ZERO, Vector2.ONE * OUTER, looked_angle - half, looked_angle + half, 16, GOLD, 3.0)
	_add_plate(batch, plate_top)
	batch.flush(self)
	draw_set_transform_matrix(pose)
	for i: int in count:
		_draw_icon(_choices[start + i], Vector2.from_angle(i * slice - PI * 0.5) * RADIUS, i == looked)
	batch.pose = pose
	for i: int in count:
		_add_marks(batch, _choices[start + i], Vector2.from_angle(i * slice - PI * 0.5) * RADIUS, i == looked)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	batch.flush(self)
	draw_set_transform_matrix(pose)
	for i: int in count:
		var mark: Dictionary = _choices[start + i].mark
		var at: Vector2 = Vector2.from_angle(i * slice - PI * 0.5) * RADIUS + Vector2(0.0, ICON_SIZE * 0.5 + 3.0)
		_text(mark.price, at, PRICE_SIZE, _price_color(_choices[start + i].affordable))
	_draw_plate_text(plate_top)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_icon(choice: Dictionary, at: Vector2, is_looked_at: bool) -> void:
	var icon: Texture2D = choice.get(&"icon")
	if icon == null:
		return
	var box: Vector2 = Vector2.ONE * ICON_SIZE * (LOOKED_AT_SCALE if is_looked_at else 1.0)
	var native: Vector2 = icon.get_size()
	var fitted: Vector2 = native * minf(box.x / native.x, box.y / native.y)
	draw_texture_rect(icon, Rect2(at - fitted * 0.5, fitted), false, Color.WHITE if choice.affordable else POOR_TINT)


func _add_marks(batch: ShapeBatch, choice: Dictionary, at: Vector2, is_looked_at: bool) -> void:
	var mark: Dictionary = choice.mark
	if mark.get(&"trap", "") != "":
		batch.ellipse(at, Vector2.ONE * ICON_SIZE * 0.5, TRAP_BACK, 32)
		TrapPicture.add_to(batch, mark.trap, at, Color.WHITE if choice.affordable else POOR_TINT)
	if mark.get(&"role", "") != "":
		var reach: float = ICON_SIZE * 0.5 * (LOOKED_AT_SCALE if is_looked_at else 1.0) - 3.0
		BuildTileBadge.add_to(batch, mark.role, at + Vector2(reach, -reach))


func _add_plate(batch: ShapeBatch, top: float) -> void:
	var box := Rect2(Vector2(-PLATE_SIZE.x * 0.5, top), PLATE_SIZE)
	batch.polygon(PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end,
			Vector2(box.position.x, box.end.y)]), BACK_COLOR)
	var pages: int = page_count()
	for page: int in pages if pages > 1 else 0:
		var is_this: bool = page == _index / PAGE_SIZE
		batch.circle(Vector2((page - (pages - 1) * 0.5) * 14.0, box.end.y - 8.0), 4.0 if is_this else 2.5,
				GOLD if is_this else Color(0.7, 0.72, 0.78))


func _draw_plate_text(top: float) -> void:
	var choice: Dictionary = _choices[_index]
	_text(choice.title, Vector2(0.0, top + 18.0), TITLE_SIZE, ShellChromeStyle.UI_PARCHMENT)
	var payable: bool = choice.affordable and (_cost_here < 0 or GMissionEconomy.can_afford(_cost_here))
	var line: String = choice.mark.price if _cost_here < 0 else "%dg" % _cost_here
	if choice.mark.get(&"new_tag", "") != "":
		line += "  ·  " + choice.mark.new_tag
	if not payable:
		line += "  ·  " + tr(&"HUD_PAD_TOO_DEAR")
	_text(line, Vector2(0.0, top + 35.0), PRICE_SIZE, _price_color(payable))


func _price_color(payable: bool) -> Color:
	return PlanningCluster.TILE_PRICE_COLOR if payable else PlanningCluster.TILE_PRICE_SHORT_COLOR


## Outlined text with its baseline's middle at `at`.
func _text(text: String, at: Vector2, font_size: int, color: Color) -> void:
	var font: Font = get_theme_font(&"font", &"Label")
	at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * 0.5
	draw_string_outline(font, at.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, OUTLINE)
	draw_string(font, at.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

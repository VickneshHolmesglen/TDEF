class_name ConstellationOverlay
extends Node2D

## The constellations on the map (constellations-live spec 2027-01-02): a thread of light
## between the feet of linked towers with a small star at each, and, while a tower is in
## hand, dashed threads to the towers it would join with the name and the bonus above it.
## A new thread flares up; one that breaks turns grey and fades.
##
## Example:
##   overlay.constellation = constellation
##   overlay.foot_source = func(tower_id: int) -> Vector2: return visuals[tower_id].position

## Cold starlight: amber drowned in the sunlit grass and the gold range circles.
const THREAD: Color = Color(0.88, 0.96, 1.0)
const GLOW: Color = Color(0.3, 0.58, 1.0)
const EDGE: Color = Color(0.05, 0.09, 0.24)
const BROKEN: Color = Color(0.62, 0.62, 0.66)
const FLARE_SECONDS: float = 0.8
const BREAK_SECONDS: float = 0.5
## The thread stops this far from a tower's foot, so that it does not run into the base.
const FOOT_GAP: float = 19.0
const DASH_PX: float = 7.0
const LABEL_LIFT: float = 92.0
const LABEL_SIZE: int = 17

var constellation: Constellation = null
## foot_source(tower_id) -> Vector2, where a tower stands on the screen; Vector2.INF for none.
var foot_source: Callable = Callable()

## Link (pair of tower ids) -> [from, to, seconds it has shone].
var _threads: Dictionary[Vector2i, Array] = {}
## Broken threads: [from, to, seconds since].
var _broken: Array[Array] = []
var _ghost_threads: Array[PackedVector2Array] = []
var _ghost_foot: Vector2 = Vector2.ZERO
var _ghost_text: String = ""
var _dirty: bool = false


func _ready() -> void:
	set_process(false)
	GEventBus.constellation_activated.connect(_on_activated)
	GEventBus.constellation_deactivated.connect(_on_deactivated)


func _exit_tree() -> void:
	GEventBus.constellation_activated.disconnect(_on_activated)
	GEventBus.constellation_deactivated.disconnect(_on_deactivated)


func _on_activated(_pattern_id: String, _grid_origin: Vector2i, _bonus_type: String, _bonus_value: float) -> void:
	_queue_refresh()


func _on_deactivated(_pattern_id: String, _reason: String) -> void:
	_queue_refresh()


## One tower can make or break a dozen shapes at once, and its visual comes after the event.
func _queue_refresh() -> void:
	if not _dirty:
		_dirty = true
		refresh.call_deferred()


## Takes over the links as they are now.
func refresh() -> void:
	_dirty = false
	show_ghost([], Vector2.ZERO)  # its tower may be the one just built
	var links: Array[Vector2i] = constellation.links()
	for pair: Vector2i in _threads.keys():
		if not links.has(pair):
			_broken.append([_threads[pair][0], _threads[pair][1], 0.0])
			_threads.erase(pair)
	for pair: Vector2i in links:
		var from: Vector2 = foot_source.call(pair.x)
		var to: Vector2 = foot_source.call(pair.y)
		if from != Vector2.INF and to != Vector2.INF:
			_threads[pair] = [from, to, _threads[pair][2] if _threads.has(pair) else 0.0]
	set_process(true)
	queue_redraw()


## How many threads shine, for tests and the live check.
func get_thread_count() -> int:
	return _threads.size()


## What the tower in hand would form, standing at `foot`; an empty list shows nothing.
## Example: overlay.show_ghost(constellation.would_form(cell, "fire"), foot)
func show_ghost(formed: Array[ConstellationInstance], foot: Vector2) -> void:
	if formed.is_empty() and _ghost_threads.is_empty():
		return
	_ghost_foot = foot
	_ghost_text = ghost_text(formed)
	_ghost_threads.clear()
	var drawn: Dictionary[Vector2i, bool] = {}
	for instance: ConstellationInstance in formed:
		for pair: Vector2i in Constellation.links_of(instance):
			if drawn.has(pair) or _threads.has(pair):
				continue
			drawn[pair] = true
			var from: Vector2 = foot if pair.x == Constellation.GHOST_ID else foot_source.call(pair.x)
			var to: Vector2 = foot_source.call(pair.y)
			if from != Vector2.INF and to != Vector2.INF:
				_ghost_threads.append(PackedVector2Array([from, to]))
	queue_redraw()


## One line for each kind of bonus, the strongest constellation that gives it.
## Example: "The Plough  +16% attack speed\nThe Spear  +10% damage"
static func ghost_text(formed: Array[ConstellationInstance]) -> String:
	var lines: Dictionary[String, String] = {}
	for instance: ConstellationInstance in formed:
		if not lines.has(instance.bonus_type):
			lines[instance.bonus_type] = "%s  %s" % [Constellation.name_of(instance.shape_id),
					Constellation.bonus_text(instance.bonus_type, instance.bonus_value)]
	return "\n".join(lines.values())


func _process(delta: float) -> void:
	var moving: bool = false
	for thread: Array in _threads.values():
		if thread[2] < FLARE_SECONDS:
			thread[2] += delta
			moving = true
	for thread: Array in _broken:
		thread[2] += delta
	_broken = _broken.filter(func(thread: Array) -> bool: return thread[2] < BREAK_SECONDS)
	set_process(moving or not _broken.is_empty())
	queue_redraw()


func _draw() -> void:
	var batch := ShapeBatch.new()
	var still: bool = ReduceMotion.enabled()
	for thread: Array in _broken:
		var left: float = 1.0 - thread[2] / BREAK_SECONDS
		_add_thread(batch, thread[0], thread[1], BROKEN, left * 0.8, 2.0)
	for thread: Array in _threads.values():
		var flare: float = 0.0 if still else clampf(1.0 - thread[2] / FLARE_SECONDS, 0.0, 1.0)
		batch.line(_toward(thread[0], thread[1]), _toward(thread[1], thread[0]), Color(GLOW, 0.5 + 0.4 * flare), 8.0 + 8.0 * flare)
		_add_thread(batch, thread[0], thread[1], THREAD, 0.95, 2.6 + 1.5 * flare)
	for points: PackedVector2Array in _ghost_threads:
		var from: Vector2 = _toward(points[0], points[1])
		var to: Vector2 = _toward(points[1], points[0])
		batch.line(from, to, Color(GLOW, 0.75), 9.0)
		batch.dashed_line(from, to, THREAD, 3.0, DASH_PX)
	batch.flush(self)
	if not _ghost_threads.is_empty():
		_draw_ghost_text()


func _draw_ghost_text() -> void:
	var font: Font = ThemeDB.fallback_font
	var lines: PackedStringArray = _ghost_text.split("\n")
	for i: int in lines.size():
		var width: float = font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
		var at := _ghost_foot + Vector2(-width * 0.5, -LABEL_LIFT - (lines.size() - 1 - i) * (LABEL_SIZE + 4.0))
		draw_string_outline(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, 6, EDGE)
		draw_string(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, THREAD)


func _add_thread(batch: ShapeBatch, from: Vector2, to: Vector2, color: Color, alpha: float, width: float) -> void:
	var a: Vector2 = _toward(from, to)
	var b: Vector2 = _toward(to, from)
	batch.line(a, b, Color(EDGE, alpha * 0.6), width + 2.5)
	batch.line(a, b, Color(color, alpha), width)
	for at: Vector2 in [a, b]:
		_add_star(batch, at, width * 3.4 + 2.5, Color(EDGE, alpha * 0.6))
		_add_star(batch, at, width * 3.4, Color(color, alpha))


static func _add_star(batch: ShapeBatch, at: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i: int in 8:
		points.append(at + Vector2.UP.rotated(TAU * i / 8.0) * (radius if i % 2 == 0 else radius * 0.32))
	batch.polygon(points, color)


static func _toward(from: Vector2, to: Vector2) -> Vector2:
	return from + (to - from).limit_length(FOOT_GAP)

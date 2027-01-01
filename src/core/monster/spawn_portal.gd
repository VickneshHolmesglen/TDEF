class_name SpawnPortal
extends Node2D

## A swirling rift on the ground at a lane's spawn cell. It opens when a wave
## starts, flares each time a monster steps out of it, and closes when the wave
## ends -- so the player sees where every wave comes from.
##
## Presentation only: MonsterManager owns one per spawn cell (created lazily on
## the first wave_started) and calls open()/close()/pulse(). Drawn with _draw()
## like MonsterInstance's affix rings: a flattened ellipse, so it reads as a
## hole in the ground under the monsters' feet in the tilted camera.
## Reduce Motion: the rift still opens and flares, but its swirl stands still.
##
## Example:
##   var portal := SpawnPortal.new()
##   add_child(portal)
##   portal.position = grid.cell_to_world(spawn_cell)
##   portal.open()

## Half-width of the rift in world units (a cell is 64).
const RADIUS: float = 40.0
## Vertical squash of the ellipse (matches the tilted ground plane).
const Y_SQUASH: float = 0.45
const OPEN_SECONDS: float = 0.45
const CLOSE_SECONDS: float = 0.35
const PULSE_SECONDS: float = 0.35
## Extra size at the peak of a flare.
const PULSE_GROWTH: float = 0.25
## Swirl turns per second.
const SWIRL_SPEED: float = 0.35
const SWIRL_ARMS: int = 3
const MOTE_COUNT: int = 6
const EDGE_STEPS: int = 48
## How far motes rise above the rift before fading (world units).
const MOTE_RISE: float = 34.0
const COLOR_CORE: Color = Color(0.13, 0.05, 0.2, 0.85)
const COLOR_RIFT: Color = Color(0.45, 0.2, 0.78, 0.9)
const COLOR_RIM: Color = Color(0.86, 0.62, 1.0, 1.0)
const COLOR_OUTLINE: Color = Color(0.1, 0.04, 0.14, 0.9)

## set_dare_color() value for an ordinary wave: the rift's own violet.
const NO_DARE: Color = Color(0, 0, 0, 0)
## A dared wave's rift is wider and throws more sparks, higher.
const DARE_GROWTH: float = 1.25
const DARE_MOTE_COUNT: int = 14
const DARE_MOTE_RISE: float = 70.0

var _dare_color: Color = NO_DARE
var _openness: float = 0.0
var _pulse: float = 0.0
var _swirl: float = 0.0
var _time: float = 0.0
var _is_open: bool = false
var _open_tween: Tween = null
var _pulse_tween: Tween = null


func _ready() -> void:
	visible = false
	set_process(false)


## Opens the rift (springs out from nothing). Safe to call while already open.
func open() -> void:
	_is_open = true
	visible = true
	set_process(true)
	_tween_openness(1.0, OPEN_SECONDS, Tween.TRANS_BACK)


## Burns in a dare's colour from now on; NO_DARE gives the usual violet back.
## Example: portal.set_dare_color(WaveDares.color_of(&"wildblood"))
func set_dare_color(color: Color) -> void:
	_dare_color = color
	queue_redraw()


func get_dare_color() -> Color:
	return _dare_color


## Closes the rift, then hides it. `instant` skips the animation (Retry/launch).
func close(instant: bool = false) -> void:
	_is_open = false
	if instant or not visible:
		_kill(_open_tween)
		_set_openness(0.0)
		return
	_tween_openness(0.0, CLOSE_SECONDS, Tween.TRANS_QUAD)


## Flares the rift as a monster steps out of it.
func pulse() -> void:
	if not _is_open:
		return
	_kill(_pulse_tween)
	_pulse = 1.0
	_pulse_tween = create_tween()
	_pulse_tween.tween_method(_set_pulse, 1.0, 0.0, PULSE_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func is_open() -> bool:
	return _is_open


## 0 closed .. 1 fully open (overshoots a little while springing open).
func get_openness() -> float:
	return _openness


## 1 right after pulse(), falling to 0.
func get_pulse() -> float:
	return _pulse


func _process(delta: float) -> void:
	_time += delta
	if not ReduceMotion.enabled():
		_swirl = fmod(_swirl + delta * SWIRL_SPEED * TAU, TAU)
	queue_redraw()


func _tween_openness(target: float, seconds: float, trans: Tween.TransitionType) -> void:
	_kill(_open_tween)
	_open_tween = create_tween()
	_open_tween.tween_method(_set_openness, _openness, target, seconds) \
			.set_trans(trans).set_ease(Tween.EASE_OUT)


func _set_openness(value: float) -> void:
	_openness = value
	if value <= 0.0 and not _is_open:
		visible = false
		set_process(false)
	queue_redraw()


func _set_pulse(value: float) -> void:
	_pulse = value


func _kill(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()


func _draw() -> void:
	if _openness <= 0.0:
		return
	var r: float = RADIUS * _openness * (1.0 + PULSE_GROWTH * _pulse)
	var fade: float = clampf(_openness, 0.0, 1.0)
	var dared: bool = _dare_color != NO_DARE
	var c_core: Color = Color(_dare_color.darkened(0.82), COLOR_CORE.a) if dared else COLOR_CORE
	var c_rift: Color = Color(_dare_color.darkened(0.45), COLOR_RIFT.a) if dared else COLOR_RIFT
	var c_rim: Color = _dare_color.lightened(0.25) if dared else COLOR_RIM
	var motes: int = DARE_MOTE_COUNT if dared else MOTE_COUNT
	var rise: float = DARE_MOTE_RISE if dared else MOTE_RISE
	if dared:
		r *= DARE_GROWTH
	var batch := ShapeBatch.new()
	# Rising motes first: in screen space (unsquashed), above the rift.
	for i: int in motes:
		var phase: float = fmod(_time * 0.6 + float(i) / float(motes), 1.0)
		var a: float = TAU * float(i) / float(motes) + float(i) * 1.7
		var base := Vector2(cos(a) * r * 0.7, sin(a) * r * 0.7 * Y_SQUASH)
		var p := base + Vector2(0.0, -rise * phase)
		batch.circle(p, 2.5 * (1.0 - phase) + 1.0, Color(c_rim, fade * (1.0 - phase)))
	var flat := Vector2(1.0, Y_SQUASH)
	batch.ellipse(Vector2.ZERO, flat * (r + 3.0), Color(COLOR_OUTLINE, COLOR_OUTLINE.a * fade), EDGE_STEPS)
	batch.ellipse(Vector2.ZERO, flat * r, Color(c_rift, c_rift.a * fade), EDGE_STEPS)
	batch.ellipse(Vector2.ZERO, flat * r * 0.62, Color(c_core, c_core.a * fade), EDGE_STEPS)
	# Swirl arms spiralling into the core.
	for arm: int in SWIRL_ARMS:
		var start: float = _swirl + TAU * float(arm) / float(SWIRL_ARMS)
		batch.arc(Vector2.ZERO, flat * r * 0.82, start, start + PI * 0.55, 12, Color(c_rim, 0.8 * fade), 2.2)
		batch.arc(Vector2.ZERO, flat * r * 0.45, start + PI * 0.3, start + PI * 0.8, 10, Color(c_rim, 0.55 * fade), 1.5)
	var rim := c_rim.lerp(Color.WHITE, _pulse * 0.6)
	batch.arc(Vector2.ZERO, flat * r, 0.0, TAU, EDGE_STEPS, Color(rim, fade), 2.2 + 2.2 * _pulse)
	batch.flush(self)

class_name TowerSpirits
extends Node2D

## The spirits a Wraithwood holds (boss-blueprints spec 2026-12-27): pale wisps
## that circle its crown. A new one rises where the monster fell and flies over;
## at the end of the wave they all drift up and fade. Added by MissionScene to the
## tower's visual, at the height of its crown.
## Reduce Motion: the wisps stand still in a ring and appear in place.
## Example: spirits.gather(monster_position_on_screen); spirits.wisp_position(0)

const GLOW: Color = Color(0.36, 0.92, 0.6)
const CORE: Color = Color(0.93, 1.0, 0.95)
const SIZE: float = 7.0
const RING: Vector2 = Vector2(38.0, 15.0)
const TURN_SPEED: float = 1.7  ## radians per second
const FLY_SECONDS: float = 0.8
const RISE_PX: float = 46.0
const FADE_SECONDS: float = 0.7
const FLARE_SECONDS: float = 0.25

## One per spirit: {"from": Vector2 (this node's space), "age": float}
var _wisps: Array[Dictionary] = []
var _time: float = 0.0
var _flare: float = 0.0
var _leaving: float = -1.0
var _still: bool = false


func _ready() -> void:
	_still = ReduceMotion.enabled()
	z_index = 3


## A spirit joins, coming from `from` (global position).
func gather(from: Vector2) -> void:
	if _leaving >= 0.0:
		_wisps.clear()
		_leaving = -1.0
	_wisps.append({"from": to_local(from), "age": FLY_SECONDS if _still else 0.0})


## They throw their wisps: a short flare.
func flare() -> void:
	_flare = FLARE_SECONDS


## The wave is over: they rise and fade.
func release() -> void:
	if _leaving < 0.0:
		_leaving = 0.0


func count() -> int:
	return 0 if _leaving >= 0.0 else _wisps.size()


## Where the spirit with this index is now (global position).
func wisp_position(index: int) -> Vector2:
	return to_global(_place(index)) if index < _wisps.size() else global_position


func _process(delta: float) -> void:
	_time += delta
	_flare = maxf(_flare - delta, 0.0)
	for wisp: Dictionary in _wisps:
		wisp["age"] += delta
	if _leaving >= 0.0:
		_leaving += delta
		if _leaving >= FADE_SECONDS:
			_wisps.clear()
			_leaving = -1.0
	queue_redraw()


func _angle(index: int) -> float:
	return TAU * index / maxi(_wisps.size(), 1) + (0.0 if _still else _time * TURN_SPEED)


func _place(index: int) -> Vector2:
	var angle: float = _angle(index)
	var seat := Vector2(cos(angle) * RING.x, sin(angle) * RING.y + (0.0 if _still else sin(_time * 3.1 + index * 2.0) * 3.0))
	var t: float = smoothstep(0.0, 1.0, _wisps[index]["age"] / FLY_SECONDS)
	return (_wisps[index]["from"] as Vector2).lerp(seat, t) - Vector2(0.0, sin(PI * t) * RISE_PX)


func _draw() -> void:
	var fade: float = 1.0 - _leaving / FADE_SECONDS if _leaving >= 0.0 else 1.0
	for i: int in _wisps.size():
		# The ones passing behind the crown look smaller and dimmer.
		var near: float = 0.5 + 0.5 * sin(_angle(i))
		var tail := Vector2(sin(_angle(i)), -0.55).normalized()
		draw_wisp(self, _place(i) - Vector2(0.0, (1.0 - fade) * 40.0),
				SIZE * (lerpf(0.75, 1.0, near) + 0.6 * _flare / FLARE_SECONDS), tail, fade * lerpf(0.6, 1.0, near))


## One wisp on `canvas`: a pale face with two eyes in a green glow, and a tail
## of three shrinking puffs along `tail`.
static func draw_wisp(canvas: CanvasItem, at: Vector2, size: float, tail: Vector2, alpha: float) -> void:
	for k: int in range(3, 0, -1):
		canvas.draw_circle(at + tail * size * 0.85 * k, size * (0.95 - 0.23 * k), Color(GLOW, 0.5 * alpha))
	canvas.draw_circle(at, size * 1.9, Color(GLOW, 0.18 * alpha))
	canvas.draw_circle(at, size * 1.25, Color(GLOW, 0.65 * alpha))
	canvas.draw_circle(at, size * 0.85, Color(CORE, 0.95 * alpha))
	for side: float in [-1.0, 1.0]:
		canvas.draw_circle(at + Vector2(side * size * 0.32, -size * 0.05), size * 0.17, Color(0.08, 0.25, 0.17, alpha))

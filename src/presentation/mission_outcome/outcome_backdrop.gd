class_name OutcomeBackdrop
extends Control

## What moves behind the mission outcome panel. A win: slow rays of light and one
## shower of confetti. A loss: the edges of the screen darken to red and ash keeps
## falling. Reduce Motion: the rays or the red edges only, standing still.
## Every piece is worked out from the time alone, so nothing is stored or spawned.

const RAYS: int = 14
const RAY_TURN: float = 0.09
const RAY_COLOR: Color = Color(1.0, 0.85, 0.45, 0.2)
const FADE_IN_SECONDS: float = 0.6
const CONFETTI: int = 90
const CONFETTI_SPREAD_SECONDS: float = 2.2
const ASH: int = 60
const EDGE_COLOR: Color = Color(0.42, 0.03, 0.05, 0.45)
const EDGE_SHARE: float = 0.3
const CONFETTI_COLORS: Array[Color] = [Color(1.0, 0.8, 0.3), Color(0.87, 0.28, 0.25),
		Color(0.35, 0.68, 0.86), Color(0.95, 0.9, 0.78), Color(0.5, 0.76, 0.4)]

var _bright: bool = true
var _time: float = 0.0


func _init() -> void:
	name = "Effects"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


## Starts from the beginning: rays and confetti if `bright`, red edges and ash if not.
func play(bright: bool) -> void:
	_bright = bright
	_time = FADE_IN_SECONDS if ReduceMotion.enabled() else 0.0
	set_process(not ReduceMotion.enabled())
	queue_redraw()


func stop() -> void:
	set_process(false)


func _process(delta: float) -> void:
	# The game may still run at 2x behind the panel; this should not.
	_time += delta / maxf(Engine.time_scale, 0.01)
	queue_redraw()


func _draw() -> void:
	var shown: float = clampf(_time / FADE_IN_SECONDS, 0.0, 1.0)
	if _bright:
		_draw_rays(shown)
		if is_processing():
			_draw_confetti()
	else:
		_draw_edges(shown)
		if is_processing():
			_draw_ash(shown)


func _draw_rays(shown: float) -> void:
	var reach: float = size.length() * 0.6
	var edge := Color(RAY_COLOR, 0.0)
	for i: int in RAYS:
		var angle: float = TAU * i / RAYS + _time * RAY_TURN
		var width: float = PI / RAYS * (0.75 if i % 2 == 0 else 0.45)
		draw_polygon(PackedVector2Array([size * 0.5, size * 0.5 + Vector2.from_angle(angle - width * 0.5) * reach,
				size * 0.5 + Vector2.from_angle(angle + width * 0.5) * reach]),
				PackedColorArray([Color(RAY_COLOR, RAY_COLOR.a * shown * 2.0), edge, edge]))


## Paper that tumbles down once; empty after about seven seconds.
func _draw_confetti() -> void:
	for i: int in CONFETTI:
		var fall_seconds: float = 3.2 + 1.8 * _noise(i, 1)
		var share: float = (_time - CONFETTI_SPREAD_SECONDS * _noise(i, 2)) / fall_seconds
		if share <= 0.0 or share >= 1.0:
			continue
		var sway: float = sin(_time * (1.5 + 2.0 * _noise(i, 3)) + i) * 24.0
		var at := Vector2(size.x * _noise(i, 4) + sway, lerpf(-20.0, size.y + 20.0, share))
		# The width swings through 0, so a flat piece looks like it turns over.
		var flip: float = cos(_time * (4.0 + 5.0 * _noise(i, 5)) + i)
		draw_set_transform(at, sin(_time * 2.0 + i) * 0.8, Vector2(flip, 1.0))
		var color: Color = CONFETTI_COLORS[i % CONFETTI_COLORS.size()]
		draw_rect(Rect2(-5.0, -8.0, 10.0, 16.0), color if flip > 0.0 else color.darkened(0.25))
	draw_set_transform(Vector2.ZERO)


func _draw_edges(shown: float) -> void:
	var color := Color(EDGE_COLOR, EDGE_COLOR.a * shown)
	var clear := Color(EDGE_COLOR, 0.0)
	var inset: Vector2 = size * EDGE_SHARE
	var corners: Array[Vector2] = [Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]
	var inner: Array[Vector2] = [inset, Vector2(size.x - inset.x, inset.y), size - inset, Vector2(inset.x, size.y - inset.y)]
	for i: int in 4:
		var next: int = (i + 1) % 4
		draw_polygon(PackedVector2Array([corners[i], corners[next], inner[next], inner[i]]),
				PackedColorArray([color, color, clear, clear]))


func _draw_ash(shown: float) -> void:
	for i: int in ASH:
		var share: float = fposmod(_time / (6.0 + 6.0 * _noise(i, 1)) + _noise(i, 2), 1.0)
		var sway: float = sin(_time * (0.5 + _noise(i, 3)) + i) * 30.0
		var at := Vector2(size.x * _noise(i, 4) + sway, lerpf(-10.0, size.y + 10.0, share))
		var grey: float = 0.45 + 0.35 * _noise(i, 5)
		var glowing: bool = i % 7 == 0
		draw_circle(at, 1.5 + 2.0 * _noise(i, 6),
				Color(1.0, 0.45, 0.15, 0.8 * shown) if glowing else Color(grey, grey, grey, 0.55 * shown))


## A steady value from 0 to 1 for piece `i`, one per `channel`.
static func _noise(i: int, channel: int) -> float:
	return fposmod(sin(i * 12.9898 + channel * 78.233) * 43758.5453, 1.0)

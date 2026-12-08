class_name SupplyCacheVisual
extends Node2D

## Mission events (2026-12-08): what the player sees of one supply cache.
## Placed by MissionScene on GEventBus.supply_cache_dropped; the cache's
## rules live in SupplyCaches, this node only mirrors them.
##   1. Drop (DROP_SECONDS): the crate falls in under its shadow, lands with a
##      squash and a dust ring.
##   2. Waiting: a gold ring pulses on the ground, an arrow bobs over the
##      crate and a timer arc around it runs down; the arrow blinks for the
##      last BLINK_SECONDS.
##   3. open(gold): the lid flies off, coins burst out and a "+N" rises;
##      vanish(): the crate shrinks and fades. Both free the node after.
## Reduce Motion: no fall, bob or squash; the burst and fade still play.

const DROP_SECONDS: float = 0.45
const DROP_HEIGHT: float = 170.0
const OPEN_SECONDS: float = 0.8
const VANISH_SECONDS: float = 0.35
const BLINK_SECONDS: float = 5.0
const COIN_COUNT: int = 10
## Whole-effect scale: the crate must read at the fitted mission zoom (~0.7).
const DRAW_SCALE: float = 1.35
const WOOD: Color = Color(0.66, 0.43, 0.24)
const WOOD_SHADE: Color = Color(0.48, 0.29, 0.15)
const BAND: Color = Color(0.98, 0.78, 0.25)
const OUTLINE: Color = Color(0.12, 0.07, 0.05)
const GOLD: Color = Color(1.0, 0.84, 0.3)

enum State { WAITING, OPENING, VANISHING }

var _state: State = State.WAITING
var _time: float = 0.0
var _end_time: float = 0.0
var _lifetime: float = 20.0
var _gold: int = 0
var _still: bool = false
var _coin_dirs: Array[Vector2] = []


## Starts the drop. lifetime matches the cache's own (SupplyCaches.LIFETIME).
## Example: fx.setup(20.0)
func setup(lifetime: float) -> void:
	_lifetime = maxf(lifetime, 0.1)
	scale = Vector2(DRAW_SCALE, DRAW_SCALE)
	_still = ReduceMotion.enabled()
	_time = DROP_SECONDS if _still else 0.0
	for i: int in range(COIN_COUNT):
		var angle: float = -PI * (0.1 + 0.8 * float(i) / float(COIN_COUNT - 1))
		_coin_dirs.append(Vector2.from_angle(angle) * (70.0 + 25.0 * float(i % 3)))
	queue_redraw()


## Plays the opening burst showing `gold`, then frees the node.
func open(gold: int) -> void:
	if _state != State.WAITING:
		return
	_gold = gold
	_state = State.OPENING
	_end_time = 0.0


## Plays the fade-out, then frees the node.
func vanish() -> void:
	if _state != State.WAITING:
		return
	_state = State.VANISHING
	_end_time = 0.0


## 0..1 share of the cache's lifetime left (1 at landing).
func get_time_fraction() -> float:
	return clampf(1.0 - maxf(_time - DROP_SECONDS, 0.0) / _lifetime, 0.0, 1.0)


## True once the crate has landed.
func has_landed() -> bool:
	return _time >= DROP_SECONDS


func _process(delta: float) -> void:
	_time += delta
	if _state != State.WAITING:
		_end_time += delta
		var span: float = OPEN_SECONDS if _state == State.OPENING else VANISH_SECONDS
		if _end_time >= span:
			queue_free()
			return
	queue_redraw()


func _draw() -> void:
	match _state:
		State.WAITING:
			_draw_waiting()
		State.OPENING:
			_draw_opening(_end_time / OPEN_SECONDS)
		State.VANISHING:
			var k: float = 1.0 - _end_time / VANISH_SECONDS
			_draw_crate(Vector2.ZERO, k, k, false)


func _draw_waiting() -> void:
	var fall: float = clampf(_time / DROP_SECONDS, 0.0, 1.0)
	draw_circle(Vector2(0.0, 2.0), 15.0 * (0.4 + 0.6 * fall), Color(0.0, 0.0, 0.0, 0.3 * fall))
	if fall < 1.0:
		var y: float = -DROP_HEIGHT * (1.0 - fall * fall)
		_draw_crate(Vector2(0.0, y), 1.0, 1.0, false)
		return
	var since: float = _time - DROP_SECONDS
	# Landing: a dust ring and a squash that settles.
	if since < 0.35:
		var d: float = since / 0.35
		draw_arc(Vector2(0.0, 2.0), 14.0 + 26.0 * d, 0.0, TAU, 32, Color(0.85, 0.78, 0.62, 0.7 * (1.0 - d)), 3.0, true)
	var squash: float = 1.0 if _still else 1.0 - 0.25 * maxf(0.0, 1.0 - since / 0.18)
	var frac: float = get_time_fraction()
	var pulse: float = fmod(since, 1.2) / 1.2
	draw_arc(Vector2.ZERO, 18.0 + 14.0 * pulse, 0.0, TAU, 32, Color(GOLD, 0.5 * (1.0 - pulse)), 2.5, true)
	draw_arc(Vector2.ZERO, 24.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 32, Color(GOLD, 0.85), 3.0, true)
	_draw_crate(Vector2.ZERO, 1.0, squash, false)
	var remaining: float = frac * _lifetime
	var arrow_on: bool = remaining > BLINK_SECONDS or fmod(remaining, 0.4) > 0.2
	if arrow_on:
		var bob: float = 0.0 if _still else 4.0 * sin(since * 5.0)
		_draw_arrow(Vector2(0.0, -46.0 + bob))


func _draw_opening(k: float) -> void:
	var fade: float = clampf(1.0 - (k - 0.6) / 0.4, 0.0, 1.0)
	draw_arc(Vector2.ZERO, 14.0 + 50.0 * k, 0.0, TAU, 40, Color(1.0, 0.95, 0.7, 0.9 * (1.0 - k)), 4.0, true)
	_draw_crate(Vector2.ZERO, fade, 1.0, true)
	# Lid tumbles up and off to the side.
	var lid_pos := Vector2(18.0 * k, -22.0 - 60.0 * k + 90.0 * k * k)
	draw_set_transform(lid_pos, 2.5 * k, Vector2.ONE)
	draw_rect(Rect2(-15.0, -4.0, 30.0, 8.0), Color(WOOD, fade))
	draw_rect(Rect2(-15.0, -4.0, 30.0, 8.0), Color(OUTLINE, fade), false, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for dir: Vector2 in _coin_dirs:
		var p: Vector2 = Vector2(0.0, -16.0) + dir * k + Vector2(0.0, 120.0 * k * k)
		draw_circle(p, 4.0, Color(GOLD, fade))
		draw_arc(p, 4.0, 0.0, TAU, 12, Color(OUTLINE, 0.8 * fade), 1.5, true)
	var font: Font = ThemeDB.fallback_font
	var text: String = "+%d" % _gold
	var text_pos := Vector2(-16.0, -40.0 - 30.0 * k)
	draw_string_outline(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, 5, Color(OUTLINE, fade))
	draw_string(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, Color(GOLD, fade))


## The crate with its bottom centre at `base`; `scale_y` squashes it, `open`
## (lid_off) leaves the lid off.
func _draw_crate(base: Vector2, alpha: float, scale_y: float, lid_off: bool) -> void:
	if alpha <= 0.0:
		return
	var w: float = 30.0 * (2.0 - scale_y) * alpha
	var h: float = 24.0 * scale_y * alpha
	var rect := Rect2(base.x - w / 2.0, base.y - h, w, h)
	draw_rect(rect, Color(WOOD, alpha))
	draw_rect(Rect2(rect.position.x + w * 0.62, rect.position.y, w * 0.38, h), Color(WOOD_SHADE, alpha))
	draw_rect(Rect2(rect.position.x, rect.position.y + h * 0.42, w, h * 0.16), Color(BAND, alpha))
	draw_line(rect.position + Vector2(3.0, 3.0), rect.end - Vector2(3.0, 3.0), Color(WOOD_SHADE, alpha), 2.0)
	if lid_off:
		draw_rect(Rect2(rect.position.x + 3.0, rect.position.y, w - 6.0, 4.0), Color(GOLD, alpha))
	draw_rect(rect, Color(OUTLINE, alpha), false, 2.0)


func _draw_arrow(tip: Vector2) -> void:
	var pts := PackedVector2Array([tip, tip + Vector2(-9.0, -10.0), tip + Vector2(-4.0, -10.0),
			tip + Vector2(-4.0, -20.0), tip + Vector2(4.0, -20.0), tip + Vector2(4.0, -10.0),
			tip + Vector2(9.0, -10.0)])
	draw_colored_polygon(pts, GOLD)
	pts.append(pts[0])
	draw_polyline(pts, OUTLINE, 2.0)

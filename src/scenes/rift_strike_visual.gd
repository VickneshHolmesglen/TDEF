class_name RiftStrikeVisual
extends Node2D

## A blow of a Rift Obelisk (boss-blueprints spec 2026-12-28): a rift tears open over
## the monster, a stone blade drops out of it and stands in the ground for a moment
## while the rift closes. It only reads its RiftStrike, which TowerSystem moves.
## MissionScene places it at the root's origin; it frees itself.
## Reduce Motion: the blade is simply there when it lands, and fades.
## Example: fx.setup(strike, _terrain_lift)

const HEIGHT_PX: float = 118.0   ## the rift over the monster's feet
const RIFT_TALL: float = 17.0
const RIFT_WIDE: float = 40.0
const BLADE_PX: float = 58.0
const OPEN_SHARE: float = 0.45   ## of the fall time; the blade drops after it
const REST_SECONDS: float = 0.4
const DARK: Color = Color(0.09, 0.05, 0.2)
const RIM: Color = Color(0.56, 0.5, 1.0)
const LIGHT: Color = Color(0.84, 0.84, 1.0)
const STONE: Color = Color(0.5, 0.43, 0.3)
const STONE_LITE: Color = Color(0.68, 0.59, 0.42)
const GOLD: Color = Color(0.88, 0.69, 0.27)
const POINTS: int = 20

var _strike: RiftStrike = null
var _lift_source: Callable
## Seconds since the blow was done, -1 before.
var _ending: float = -1.0
var _still: bool = false


## `lift_source` returns how far the terrain raises a map point on screen.
func setup(strike: RiftStrike, lift_source: Callable) -> void:
	_strike = strike
	_lift_source = lift_source
	_still = ReduceMotion.enabled()
	z_index = 4


## How far down the blade is: 0 still in the rift, 1 in the ground.
func fallen() -> float:
	if _strike.landed:
		return 1.0
	var t: float = clampf((_strike.age / RiftStrike.FALL_SECONDS - OPEN_SHARE) / (1.0 - OPEN_SHARE), 0.0, 1.0)
	return 0.0 if _still else t * t


func _process(delta: float) -> void:
	if _strike == null:
		queue_free()
		return
	if _ending >= 0.0:
		_ending += delta
		if _ending >= REST_SECONDS:
			queue_free()
			return
	elif _strike.done:
		_ending = 0.0
		if _strike.landed:
			_burst()
	queue_redraw()


func _foot() -> Vector2:
	return _strike.at - Vector2(0.0, _lift_source.call(_strike.at) if _lift_source.is_valid() else 0.0)


## Stone chips and a ring where the blade goes in.
func _burst() -> void:
	if get_parent() == null:
		return
	var fx := AttackBurstVfx.new()
	fx.name = "RiftBurst"
	get_parent().add_child(fx)
	fx.position = _foot()
	fx.setup(AttackStyle.RIFT, AttackBurstVfx.Kind.IMPACT, RIM, Vector2.UP)


func _draw() -> void:
	if _strike == null:
		return
	var foot: Vector2 = _foot()
	var fade: float = 1.0 if _ending < 0.0 else 1.0 - _ending / REST_SECONDS
	var open: float = fade if _still else minf(ease(clampf(_strike.age / (RiftStrike.FALL_SECONDS * OPEN_SHARE), 0.0, 1.0), 0.35), fade)
	_draw_rift(foot - Vector2(0.0, HEIGHT_PX), open)
	if _strike.done and not _strike.landed:
		return
	# A mark on the ground says where it comes down.
	draw_set_transform(foot, 0.0, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 28, Color(RIM, 0.75 * open), 2.5, true)
	draw_set_transform(Vector2.ZERO)
	var down: float = fallen()
	if down > 0.0:
		# The tip ends a little in the ground.
		_draw_blade(foot - Vector2(0.0, (HEIGHT_PX - BLADE_PX) * (1.0 - down) - 5.0), down, fade)


## The tear: dark inside, a bright ragged rim.
func _draw_rift(at: Vector2, open: float) -> void:
	if open <= 0.02:
		return
	var shape := PackedVector2Array()
	for i: int in POINTS:
		var angle: float = TAU * i / POINTS
		var ragged: float = 1.0 + (0.1 if i % 2 == 0 else -0.08) + (0.0 if _still else 0.06 * sin(_strike.age * 30.0 + i * 1.9))
		shape.append(at + Vector2(cos(angle) * RIFT_WIDE * lerpf(0.5, 1.0, open), sin(angle) * RIFT_TALL * open) * ragged)
	draw_circle(at, RIFT_WIDE * 0.9 * open, Color(RIM, 0.18 * open))
	draw_colored_polygon(shape, Color(DARK, 0.95))
	shape.append(shape[0])
	draw_polyline(shape, Color(RIM, open), 4.0, true)
	draw_polyline(shape, Color(LIGHT, open), 1.6, true)


## The blade, point down at `tip`. What is still inside the rift isn't drawn.
func _draw_blade(tip: Vector2, down: float, fade: float) -> void:
	var tall: float = BLADE_PX * minf(1.0, 0.35 + down * 1.3)
	var top: Vector2 = tip - Vector2(0.0, tall)
	if down < 1.0:
		draw_line(top, top - Vector2(0.0, 26.0 * down), Color(LIGHT, 0.5), 9.0, true)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-9.0, -16.0), top + Vector2(-9.0, 0.0), top, ]), Color(STONE, fade))
	draw_colored_polygon(PackedVector2Array([tip, top, top + Vector2(9.0, 0.0), tip + Vector2(9.0, -16.0)]), Color(STONE_LITE, fade))
	draw_line(top + Vector2(0.0, 6.0), tip - Vector2(0.0, 12.0), Color(RIM.lerp(LIGHT, 0.4), fade), 3.0, true)
	if tall >= BLADE_PX:
		draw_rect(Rect2(top - Vector2(14.0, 3.0), Vector2(28.0, 6.0)), Color(GOLD, fade))
		draw_line(top, top - Vector2(0.0, 11.0), Color(STONE, fade), 6.0)
		draw_circle(top - Vector2(0.0, 13.0), 4.5, Color(RIM, fade))

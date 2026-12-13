class_name CoinBurst
extends Node2D

## Tower sell (2026-12-10): a spray of spinning gold coins pops out of a sold
## tower as it packs up, arcs out, bounces once on the ground and fades. The
## coin count grows with the refund. Cosmetic: the gold is already paid.
## Origin = the tower's foot; coins start at start_height px above it.
## Reduce Motion: no arc or bounce, coins rise gently and fade.
## Frees itself when done.
## Example: var fx := CoinBurst.new(); root.add_child(fx); fx.setup(refund, 40.0)

const MIN_COINS: int = 7
const MAX_COINS: int = 14
## Refund gold per coin above the minimum.
const GOLD_PER_COIN: float = 12.0
const GRAVITY: float = 820.0
const LAUNCH_UP_MIN: float = 190.0
const LAUNCH_UP_MAX: float = 270.0
const LAUNCH_OUT_MIN: float = 60.0
const LAUNCH_OUT_MAX: float = 130.0
const BOUNCE_KEEP: float = 0.35
const GROUND_SQUASH: float = 0.42
const LIFETIME: float = 1.15
const FADE_SECONDS: float = 0.35
const STILL_RISE: float = 36.0
const COIN_RADIUS: float = 8.5
const SPIN_SPEED: float = 11.0
const GOLD: Color = Color(1.0, 0.8, 0.25)
const GOLD_DARK: Color = Color(0.72, 0.48, 0.1)
const OUTLINE: Color = Color(0.1, 0.07, 0.06)

var _coins: Array[Dictionary] = []
var _age: float = 0.0
var _still: bool = false


## Coins for a refund: MIN_COINS, plus one per GOLD_PER_COIN, at most MAX_COINS.
static func coin_count_for(refund: int) -> int:
	return clampi(MIN_COINS + floori(maxf(refund, 0) / GOLD_PER_COIN), MIN_COINS, MAX_COINS)


## refund: gold paid back (sets the coin count). start_height: px above the
## foot the coins burst from (about the tower's middle).
func setup(refund: int, start_height: float, rng_seed: int = 0) -> void:
	_still = ReduceMotion.enabled()
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	_coins.clear()
	var count: int = coin_count_for(refund)
	for i: int in count:
		var angle: float = TAU * float(i) / count + rng.randf_range(-0.3, 0.3)
		var out: float = rng.randf_range(LAUNCH_OUT_MIN, LAUNCH_OUT_MAX)
		_coins.append({
			&"ground": Vector2.ZERO,  # position on the ground plane (screen px)
			&"ground_vel": Vector2(cos(angle) * out, sin(angle) * out * GROUND_SQUASH),
			&"height": start_height,
			&"vel_up": rng.randf_range(LAUNCH_UP_MIN, LAUNCH_UP_MAX),
			&"spin": rng.randf_range(0.0, TAU),
			&"bounced": false,
		})
	z_index = 2
	queue_redraw()


## Number of coins in this burst.
func coin_count() -> int:
	return _coins.size()


## Screen positions of the coins (relative to this node), for tests.
func coin_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for c: Dictionary in _coins:
		out.append((c[&"ground"] as Vector2) - Vector2(0.0, c[&"height"] as float))
	return out


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	for c: Dictionary in _coins:
		_step(c, delta)
	queue_redraw()


func _step(c: Dictionary, delta: float) -> void:
	c[&"spin"] = (c[&"spin"] as float) + SPIN_SPEED * delta
	if _still:
		c[&"height"] = (c[&"height"] as float) + STILL_RISE * delta
		return
	var on_ground: bool = (c[&"height"] as float) <= 0.0 and (c[&"vel_up"] as float) == 0.0
	if on_ground:
		return
	c[&"ground"] = (c[&"ground"] as Vector2) + (c[&"ground_vel"] as Vector2) * delta
	c[&"vel_up"] = (c[&"vel_up"] as float) - GRAVITY * delta
	c[&"height"] = (c[&"height"] as float) + (c[&"vel_up"] as float) * delta
	if (c[&"height"] as float) <= 0.0:
		c[&"height"] = 0.0
		if not (c[&"bounced"] as bool):
			c[&"bounced"] = true
			c[&"vel_up"] = -(c[&"vel_up"] as float) * BOUNCE_KEEP
			c[&"ground_vel"] = (c[&"ground_vel"] as Vector2) * 0.5
		else:
			c[&"vel_up"] = 0.0


func _draw() -> void:
	var alpha: float = clampf((LIFETIME - _age) / FADE_SECONDS, 0.0, 1.0)
	for c: Dictionary in _coins:
		var ground: Vector2 = c[&"ground"]
		var height: float = c[&"height"]
		# Shadow on the ground, shrinking as the coin rises.
		var shadow_scale: float = clampf(1.0 - height / 160.0, 0.35, 1.0)
		_draw_ellipse(ground, Vector2(COIN_RADIUS, COIN_RADIUS * 0.4) * shadow_scale, Color(0, 0, 0, 0.25 * alpha))
		var p: Vector2 = ground - Vector2(0.0, height)
		# Spin: the coin's face narrows to its rim and back.
		var face: float = absf(cos(c[&"spin"] as float))
		var radii := Vector2(maxf(COIN_RADIUS * face, 1.5), COIN_RADIUS)
		_draw_ellipse(p, radii + Vector2(1.5, 1.5), Color(OUTLINE, alpha))
		_draw_ellipse(p, radii, Color(GOLD_DARK, alpha))
		_draw_ellipse(p - Vector2(0.0, 0.8), radii * 0.78, Color(GOLD, alpha))
		if face > 0.75:
			draw_circle(p + Vector2(-radii.x * 0.3, -radii.y * 0.35), 1.4, Color(1, 1, 0.9, alpha))


func _draw_ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i: int in 14:
		var a: float = TAU * float(i) / 14.0
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(pts, color)

class_name HeroBombEffect
extends Node2D

## A thrown bomb (2026-12-24): a round bomb tumbles from the hero's hand along
## an arc, fuse spitting, while a ring on the ground shows what the blast will
## cover; then a fireball, a shock ring, flying clods, smoke and a scorch mark
## that fades. Placed by MissionScene on GEventBus.hero_bomb_thrown with its
## origin at the landing point; HeroBombs deals the damage on the same clock.
## Frees itself. Reduce Motion: no tumble, flying clods or drifting smoke.

const BLAST_SECONDS: float = 0.55
const SMOKE_SECONDS: float = 1.1
const SCORCH_SECONDS: float = 2.6
const HAND_PX: float = 34.0
const ARC_PX: float = 96.0
const BOMB_RADIUS: float = 9.0
## Ground ellipse: the camera looks down at the lane at an angle.
const GROUND_SQUASH: float = 0.6
const IRON: Color = Color(0.2, 0.21, 0.27)
const IRON_LIGHT: Color = Color(0.46, 0.49, 0.6)
const OUTLINE: Color = Color(0.07, 0.05, 0.07)
const FUSE: Color = Color(0.8, 0.65, 0.42)
const SPARK: Color = Color(1.0, 0.87, 0.38)
const FIRE: Color = Color(1.0, 0.5, 0.12)
const FIRE_CORE: Color = Color(1.0, 0.95, 0.72)
const SMOKE: Color = Color(0.3, 0.26, 0.27)
const SCORCH: Color = Color(0.1, 0.07, 0.06)
const PUFFS: int = 9
const CLODS: int = 12

var _from: Vector2 = Vector2.ZERO
var _flight: float = 0.55
var _radius: float = 96.0
var _time: float = 0.0
var _still: bool = false
var _painted: bool = false
## False when ShotMarks leaves the scorch on the ground instead.
var draws_scorch: bool = true
## Per puff / clod: unit direction x reach share, z = size share.
var _puffs: Array[Vector3] = []
var _clods: Array[Vector3] = []
var _scorch: PackedVector2Array = PackedVector2Array()


## from: the hero's feet relative to this node; flight: seconds in the air;
## radius: blast reach (px).
## Example: fx.setup(hero_feet - landing, 0.55, 96.0)
func setup(from: Vector2, flight: float, radius: float) -> void:
	_from = from
	_flight = maxf(flight, 0.01)
	_radius = radius
	_still = ReduceMotion.enabled()
	z_index = 2
	_scatter(_puffs, PUFFS, 0.25, 0.72)
	_scatter(_clods, CLODS, 0.6, 1.1)
	for i: int in 18:
		_scorch.append(Vector2.from_angle(TAU * float(i) / 18.0) * randf_range(0.42, 0.62))


func _scatter(into: Array[Vector3], count: int, near: float, far: float) -> void:
	for i: int in count:
		var way: Vector2 = Vector2.from_angle(TAU * (float(i) + randf_range(-0.35, 0.35)) / float(count)) \
				* randf_range(near, far)
		into.append(Vector3(way.x, way.y, randf_range(0.65, 1.0)))


## True once the bomb has gone off.
func has_exploded() -> bool:
	return _time >= _flight


func _process(delta: float) -> void:
	var was_flying: bool = not has_exploded()
	_time += delta
	if was_flying and has_exploded():
		_painted = PaintedVfx.play(self, &"Explosion", Vector2.ZERO, _radius) != null
	if _time >= _flight + SCORCH_SECONDS:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if not has_exploded():
		_draw_flight(_time / _flight)
		return
	var since: float = _time - _flight
	if draws_scorch:
		_draw_scorch(since / SCORCH_SECONDS)
	if _painted:
		return
	if since < SMOKE_SECONDS:
		_draw_smoke(since / SMOKE_SECONDS)
	if since < BLAST_SECONDS:
		_draw_blast(since / BLAST_SECONDS)


func _draw_flight(k: float) -> void:
	# What the blast will cover, closing in as the bomb comes down.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GROUND_SQUASH))
	draw_circle(Vector2.ZERO, _radius, Color(FIRE, 0.14))
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 48, Color(OUTLINE, 0.55), 6.0, true)
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 48, Color(FIRE, 0.95), 3.0, true)
	draw_arc(Vector2.ZERO, _radius * (1.0 - k), 0.0, TAU, 40, Color(SPARK, 0.8), 2.5, true)
	draw_set_transform(Vector2.ZERO)
	var ground: Vector2 = _from.lerp(Vector2.ZERO, k)
	draw_circle(ground, BOMB_RADIUS * 0.8, Color(0.0, 0.0, 0.0, 0.28))
	for i: int in range(5, 0, -1):  # spark trail
		var back: float = k - 0.035 * float(i)
		if back > 0.0:
			draw_circle(_air(back), 4.5 - 0.7 * float(i), Color(SPARK, 0.75 - 0.12 * float(i)))
	_draw_bomb(_air(k), 0.0 if _still else k * TAU * 1.25)


## Where the bomb is `k` (0..1) of the way through its flight.
func _air(k: float) -> Vector2:
	return _from.lerp(Vector2.ZERO, k) - Vector2(0.0, HAND_PX * (1.0 - k) + ARC_PX * 4.0 * k * (1.0 - k))


func _draw_bomb(at: Vector2, spin: float) -> void:
	draw_set_transform(at, spin)
	draw_circle(Vector2.ZERO, BOMB_RADIUS + 2.0, OUTLINE)
	draw_circle(Vector2.ZERO, BOMB_RADIUS, IRON)
	draw_circle(Vector2(-2.6, -2.8), BOMB_RADIUS * 0.42, IRON_LIGHT)
	draw_rect(Rect2(-3.5, -BOMB_RADIUS - 4.0, 7.0, 5.0), OUTLINE)
	draw_polyline(PackedVector2Array([Vector2(0.0, -12.0), Vector2(2.0, -16.0), Vector2(6.0, -18.0)]), FUSE, 2.5, true)
	var flare: float = 5.0 if _still else 4.0 + 2.0 * absf(sin(_time * 40.0))
	draw_circle(Vector2(6.0, -18.0), flare, SPARK)
	draw_circle(Vector2(6.0, -18.0), flare * 0.5, FIRE_CORE)
	draw_set_transform(Vector2.ZERO)


func _draw_scorch(k: float) -> void:
	var points := PackedVector2Array()
	for p: Vector2 in _scorch:
		points.append(p * Vector2(1.0, GROUND_SQUASH) * _radius)
	draw_colored_polygon(points, Color(SCORCH, 0.42 * (1.0 - k)))


func _draw_smoke(k: float) -> void:
	var out: float = 1.0 if _still else 1.0 - pow(1.0 - k, 3.0)
	var rise: float = 0.0 if _still else 46.0 * k
	for p: Vector3 in _puffs:
		var at: Vector2 = Vector2(p.x, p.y * GROUND_SQUASH) * _radius * (0.45 + 0.55 * out) - Vector2(0.0, 8.0 + rise * p.z)
		draw_circle(at, _radius * 0.24 * p.z * (0.6 + 0.5 * out), Color(SMOKE, 0.5 * (1.0 - k) * minf(k * 6.0, 1.0)))


func _draw_blast(k: float) -> void:
	var out: float = 1.0 - pow(1.0 - k, 3.0)
	var fade: float = 1.0 - k
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GROUND_SQUASH))
	draw_arc(Vector2.ZERO, _radius * (0.3 + 0.7 * out), 0.0, TAU, 48, Color(FIRE, 0.9 * fade), 11.0 * fade + 1.0, true)
	draw_arc(Vector2.ZERO, _radius * (0.3 + 0.7 * out), 0.0, TAU, 48, Color(FIRE_CORE, fade), 4.0 * fade + 1.0, true)
	draw_set_transform(Vector2.ZERO)
	# Fireball: lobes in three passes, dark edge to white-hot core, burning out.
	var burn: float = clampf(1.0 - k / 0.7, 0.0, 1.0)
	for layer: Array in [[1.0, OUTLINE, 0.55], [0.86, FIRE, 1.0], [0.55, SPARK, 1.0], [0.3, FIRE_CORE, 1.0]]:
		var share: float = layer[0]
		for p: Vector3 in _puffs:
			var at: Vector2 = Vector2(p.x, p.y * GROUND_SQUASH) * _radius * 0.6 * out - Vector2(0.0, 14.0 + 16.0 * out)
			draw_circle(at, _radius * 0.3 * p.z * share * sqrt(burn), Color(layer[1] as Color, float(layer[2]) * minf(burn * 2.0, 1.0)))
	if _still:
		return
	for c: Vector3 in _clods:
		var hop: float = sin(PI * k) * 52.0 * c.z
		draw_circle(Vector2(c.x, c.y * GROUND_SQUASH) * _radius * out - Vector2(0.0, hop), 5.0 * c.z * fade + 1.0, Color(SCORCH.lightened(0.2), fade))

class_name AttackBurstVfx
extends Node2D

## Attack effects per weapon type (2026-12-08): the muzzle flash at a tower's
## crown when it fires, and the impact burst where its shot lands. The look
## comes from AttackStyle (arrow, cannon, magic, siege); see that class for
## what each one draws. Placed by MissionScene (muzzle) and ProjectileVisual
## (impact) and frees itself after the style's lifetime.
## The burst itself is a painted Effekseer effect (PaintedVfx); what is drawn here
## stands in when that can't play, and draws the small arrow and magic muzzles.
## Reduce Motion: no flying debris or drifting smoke, only the flash and ring.

enum Kind { MUZZLE, IMPACT }

const DUST_COLOR: Color = Color(0.62, 0.55, 0.45)
const SMOKE_COLOR: Color = Color(0.7, 0.68, 0.66)
const SPLINTER_COLOR: Color = Color(0.72, 0.56, 0.36)
const DEBRIS_GRAVITY: float = 260.0  ## world px/s^2, pulls debris back down
const RUNE_TICKS: int = 6
## Painted reach against the style's burst radius: the drawn debris flew this far too.
const PAINTED_REACH: float = 1.5
## Painted impact per style. MAGIC picks by element instead.
const PAINTED_IMPACTS: Dictionary[StringName, StringName] = {
	AttackStyle.ARROW: &"Arrow_Impact", AttackStyle.CANNON: &"Stone_Impact", AttackStyle.SIEGE: &"Explosion",
	AttackStyle.AXE: &"Slash", AttackStyle.BROOD: &"Slash", AttackStyle.ROLL: &"Stone_Impact",
	AttackStyle.WALL: &"Stone_Impact", AttackStyle.MOTH: &"Fire_Impact", AttackStyle.TONGUE: &"Poison_Impact",
	AttackStyle.SPORE: &"Poison_Impact", AttackStyle.SPIRIT: &"Magic_Impact", AttackStyle.SHADOW: &"Magic_Impact",
	AttackStyle.RAY: &"Magic_Impact", AttackStyle.RIFT: &"Magic_Impact",
}

var _style: StringName = AttackStyle.CANNON
var _kind: Kind = Kind.IMPACT
var _color: Color = Color.WHITE
var _direction: Vector2 = Vector2.RIGHT
var _params: Dictionary = {}
var _life: float = 0.3
var _time: float = 0.0
var _still: bool = false
var _painted: bool = false
## Per-chunk launch velocity, rolled once in setup().
var _debris_velocity: PackedVector2Array = PackedVector2Array()
## Per-puff drift velocity, rolled once in setup().
var _smoke_velocity: PackedVector2Array = PackedVector2Array()


## Starts the burst. direction: the shot's travel direction (muzzle: towards
## the target; impact: the way the shot was moving). color: the element colour
## for magic, ignored by the other styles. element: the magic shot's element.
## Set position and scale first: the painted burst starts here.
## Example: fx.setup(AttackStyle.CANNON, AttackBurstVfx.Kind.IMPACT, Color.WHITE, Vector2.RIGHT)
func setup(style: StringName, kind: Kind, color: Color, direction: Vector2, element: String = "") -> void:
	_style = style
	_kind = kind
	_params = AttackStyle.params(style)
	_color = color if style == AttackStyle.MAGIC else _params["flash"] as Color
	_direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	_life = _params["life"] as float
	if kind == Kind.MUZZLE:
		_life *= 0.75
	_still = ReduceMotion.enabled()
	z_index = 5
	_painted = _play_painted(element)
	_roll_particles()
	queue_redraw()


## Starts the painted burst beside this node, so it can outlast it.
func _play_painted(element: String) -> bool:
	var reach: float = PAINTED_REACH * scale.x
	if _kind == Kind.MUZZLE:
		if _style != AttackStyle.CANNON and _style != AttackStyle.SIEGE:
			return false
		return PaintedVfx.play(get_parent(), &"Muzzle_Blast", position, (_params["muzzle"] as float) * reach,
				Color.WHITE, _direction.angle(), z_index) != null
	reach *= _params["impact"] as float
	if _style == AttackStyle.MAGIC:
		return PaintedVfx.play_element(get_parent(), element, position, reach, _color, z_index) != null
	if not PAINTED_IMPACTS.has(_style):
		return false
	var id: StringName = PAINTED_IMPACTS[_style]
	var tint: Color = _color if id == &"Magic_Impact" or id == &"Slash" else Color.WHITE
	return PaintedVfx.play(get_parent(), id, position, reach, tint, _direction.angle() + PI * 0.5 if id == &"Slash" else 0.0,
			z_index) != null


## Seconds the burst lives before freeing itself.
func get_lifetime() -> float:
	return _life


## Number of debris chunks / sparks / splinters this burst throws.
func get_debris_count() -> int:
	return _debris_velocity.size()


## Number of smoke or dust puffs this burst draws.
func get_smoke_count() -> int:
	return _smoke_velocity.size()


func _roll_particles() -> void:
	var size: float = _params["impact"] as float if _kind == Kind.IMPACT else _params["muzzle"] as float
	var debris: int = _params["debris"] as int
	var smoke: int = _params["smoke"] as int
	if _kind == Kind.MUZZLE:
		debris = 0 if _style != AttackStyle.MAGIC else 4
	if _still:
		debris = 0
	_debris_velocity.resize(debris)
	for i: int in debris:
		var angle: float
		if _style == AttackStyle.ARROW:
			# splinters kick back against the arrow's flight
			angle = (-_direction).angle() + randf_range(-0.9, 0.9)
		else:
			angle = TAU * (float(i) + randf_range(-0.3, 0.3)) / float(debris)
		var speed: float = size * randf_range(5.0, 9.0)
		var v: Vector2 = Vector2.from_angle(angle) * speed
		if _style == AttackStyle.CANNON or _style == AttackStyle.SIEGE:
			v.y -= size * 4.0  # thrown up, gravity brings it back
		_debris_velocity[i] = v
	_smoke_velocity.resize(smoke)
	for i: int in smoke:
		var drift: Vector2 = Vector2.from_angle(TAU * float(i) / float(maxi(smoke, 1)) + randf_range(-0.4, 0.4))
		if _kind == Kind.MUZZLE:
			drift = (_direction * 1.4 + drift * 0.6)
		_smoke_velocity[i] = (drift * size * 1.6 + Vector2(0.0, -size * 0.8)) * (0.0 if _still else 1.0)


func _process(delta: float) -> void:
	_time += delta
	if _time >= _life:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _painted:
		return
	var p: float = clampf(_time / _life, 0.0, 1.0)
	var batch := ShapeBatch.new()
	var size: float = _params["impact"] as float if _kind == Kind.IMPACT else _params["muzzle"] as float
	_draw_smoke(batch, p, size)
	_draw_flash(batch, p, size)
	if _style == AttackStyle.MAGIC:
		_draw_rune_ring(batch, p, size)
	elif _style == AttackStyle.SIEGE and _kind == Kind.IMPACT:
		var ring: float = size * (0.4 + 1.4 * p)
		batch.arc(Vector2.ZERO, Vector2.ONE * ring, 0.0, TAU, 32, Color(1.0, 0.9, 0.7, 0.8 * (1.0 - p)), 4.0 * (1.0 - p) + 1.0)
	_draw_debris(batch, p, size)
	batch.flush(self)


## Bright core that blooms and dies in the first half of the burst. Cannon and
## siege muzzles also throw a spiky blast cone along the shot.
func _draw_flash(batch: ShapeBatch, p: float, size: float) -> void:
	var f: float = clampf(1.0 - p * 2.2, 0.0, 1.0)
	if f <= 0.0:
		return
	batch.circle(Vector2.ZERO, size * (0.55 + 0.45 * (1.0 - f)), Color(_color, 0.45 * f))
	batch.circle(Vector2.ZERO, size * 0.35 * f + 1.0, Color(1.0, 1.0, 0.95, 0.9 * f))
	if _kind == Kind.MUZZLE and (_style == AttackStyle.CANNON or _style == AttackStyle.SIEGE):
		var side: Vector2 = _direction.orthogonal()
		for spread: float in [-0.45, 0.0, 0.45]:
			var tip: Vector2 = (_direction + side * spread).normalized() * size * (1.6 if spread == 0.0 else 1.1) * (0.6 + 0.4 * f)
			var base: Vector2 = side * size * 0.25
			batch.polygon(PackedVector2Array([base, tip, -base]), Color(_color, 0.85 * f))
	elif _kind == Kind.MUZZLE and _style == AttackStyle.ARROW:
		batch.line(Vector2.ZERO, _direction * size * 1.8 * f, Color(1.0, 1.0, 1.0, 0.8 * f), 2.0)
	elif _kind == Kind.IMPACT and _style == AttackStyle.MAGIC:
		# four-point star flare
		for axis: Vector2 in [Vector2.RIGHT, Vector2.UP]:
			var arm: Vector2 = axis * size * 1.5 * f
			batch.line(-arm, arm, Color(1.0, 1.0, 1.0, 0.9 * f), 2.0)


## Grey (muzzle) or dusty (impact) puffs that swell, drift and fade.
func _draw_smoke(batch: ShapeBatch, p: float, size: float) -> void:
	if _smoke_velocity.is_empty():
		return
	var base_color: Color = SMOKE_COLOR if _kind == Kind.MUZZLE else DUST_COLOR
	var t: float = p * _life
	for i: int in _smoke_velocity.size():
		var centre: Vector2 = _smoke_velocity[i] * t
		var radius: float = size * (0.35 + 0.5 * p) * (0.8 + 0.2 * float(i % 3))
		batch.circle(centre, radius, Color(base_color, 0.55 * (1.0 - p)))


## Magic: a ring of rune ticks that opens outward and turns as it fades.
func _draw_rune_ring(batch: ShapeBatch, p: float, size: float) -> void:
	var radius: float = size * (0.5 + 0.8 * p)
	var a: float = 1.0 - p
	batch.arc(Vector2.ZERO, Vector2.ONE * radius, 0.0, TAU, 28, Color(_color, 0.75 * a), 2.0)
	var spin: float = p * PI * 0.6
	for i: int in RUNE_TICKS:
		var dir: Vector2 = Vector2.from_angle(spin + TAU * float(i) / float(RUNE_TICKS))
		var c: Vector2 = dir * radius
		var tick: float = 3.0 * a + 1.0
		batch.polygon(PackedVector2Array([c + dir * tick, c + dir.orthogonal() * tick,
				c - dir * tick, c - dir.orthogonal() * tick]), Color(_color.lightened(0.4), 0.9 * a))


## Debris chunks (cannon/siege), splinters (arrow) or sparks (magic).
func _draw_debris(batch: ShapeBatch, p: float, size: float) -> void:
	if _debris_velocity.is_empty():
		return
	var t: float = p * _life
	var a: float = 1.0 - p
	for i: int in _debris_velocity.size():
		var v: Vector2 = _debris_velocity[i]
		match _style:
			AttackStyle.ARROW:
				var pos: Vector2 = v * t
				batch.line(pos, pos - v.normalized() * 6.0, Color(SPLINTER_COLOR, a), 2.0)
			AttackStyle.MAGIC:
				var pos: Vector2 = v * t * 0.8
				batch.line(pos, pos - v * 0.03, Color(_color.lightened(0.5), a), 2.0)
			_:
				var pos: Vector2 = v * t + Vector2(0.0, 0.5 * DEBRIS_GRAVITY * t * t)
				var chunk: float = size * 0.16 * (0.7 + 0.3 * float(i % 3))
				batch.line(pos - Vector2(chunk * 0.5, 0.0), pos + Vector2(chunk * 0.5, 0.0),
						Color(DUST_COLOR.darkened(0.35), a), chunk)

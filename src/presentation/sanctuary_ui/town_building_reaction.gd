class_name TownBuildingReaction
extends Control

## The little show a Sanctuary town building puts on when it is pressed
## (building-reactions-2026-12-26.md): sparks at the smithy, stars round the
## Seer's Tower, birds off the Menagerie roof and so on. Drawn over the
## building's art from a list of short-lived bits; idle (no processing, nothing
## drawn) between shows. Purely visual: TownBuildingView owns the bounce and
## AudioCueDispatcher the sound.
##
## Example:
##   var reaction := TownBuildingReaction.new()
##   view.add_child(reaction)
##   reaction.play(&"blacksmith", art_rect)

enum Shape { SPARK, PUFF, STAR, CHIP, CONFETTI, BIRD, RING, SLASH }

const GOLD: Color = Color(1.0, 0.82, 0.36)
const EMBER: Color = Color(1.0, 0.62, 0.22)
const STEEL: Color = Color(0.86, 0.94, 1.0)
const CREAM: Color = Color(1.0, 0.96, 0.84)
const CRIMSON: Color = Color(0.82, 0.22, 0.24)
const ROYAL_BLUE: Color = Color(0.29, 0.47, 0.8)
const VIOLET: Color = Color(0.76, 0.62, 1.0)
const SMOKE: Color = Color(0.72, 0.69, 0.68, 0.75)
const DUST: Color = Color(0.86, 0.76, 0.58, 0.8)
const STONE: Color = Color(0.62, 0.6, 0.58)
const LEAF: Color = Color(0.5, 0.72, 0.32)
const FEATHER: Color = Color(0.22, 0.2, 0.26)
const INK: Color = Color(0.16, 0.12, 0.14, 0.85)
const HAMMER_BLOWS: int = 3
const HAMMER_GAP_S: float = 0.17


## One short-lived piece of a show, in this Control's px and seconds.
class Bit:
	var shape: Shape
	var delay: float
	var life: float
	var pos: Vector2
	var velocity: Vector2
	var gravity: float
	var size: float
	var color: Color
	var spin: float


var _bits: Array[Bit] = []
var _time: float = 0.0
var _length: float = 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "Reaction"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


## Plays the show of `building_id` over `art` (the visible building, px in the
## parent's space), dropping one still running. An id without a show of its own
## gets a puff of dust. Does nothing under reduce-motion.
func play(building_id: StringName, art: Rect2) -> void:
	stop()
	if ReduceMotion.enabled():
		return
	match building_id:
		&"castle":
			_castle(art)
		&"seers_tower":
			_seers_tower(art)
		&"armoury":
			_armoury(art)
		&"blacksmith":
			_blacksmith(art)
		&"training_hall":
			_training_hall(art)
		&"menagerie":
			_menagerie(art)
		&"keep":
			_keep(art)
		_:
			_ground_dust(art, 8)
	for bit: Bit in _bits:
		_length = maxf(_length, bit.delay + bit.life)
	set_process(true)
	queue_redraw()


## Ends the show at once.
func stop() -> void:
	_bits.clear()
	_time = 0.0
	_length = 0.0
	set_process(false)
	queue_redraw()


## True while a show runs.
func is_playing() -> bool:
	return not _bits.is_empty()


## Seconds the current show lasts in total; 0 when idle.
func length_s() -> float:
	return _length


func _process(delta: float) -> void:
	_time += delta
	if _time >= _length:
		stop()
	else:
		queue_redraw()


# --- The shows ---------------------------------------------------------------

## Confetti in the castle's colours from both towers.
func _castle(art: Rect2) -> void:
	var colors: Array[Color] = [GOLD, CRIMSON, CREAM, ROYAL_BLUE]
	for i: int in 44:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var from: Vector2 = _at(art, 0.5 + side * 0.24, 0.22)
		var burst: Vector2 = Vector2(side * _rng.randf_range(-15.0, 105.0), _rng.randf_range(-165.0, -50.0))
		_add(Shape.CONFETTI, _rng.randf_range(0.0, 0.18), _rng.randf_range(1.0, 1.7), from, burst, 130.0,
				_rng.randf_range(3.0, 4.6), colors[(i / 2) % colors.size()], _rng.randf_range(5.0, 11.0))
	_add(Shape.RING, 0.0, 0.45, _at(art, 0.5, 0.96), Vector2.ZERO, 0.0, art.size.x * 0.6, GOLD)


## Stars circling out of the tower's top.
func _seers_tower(art: Rect2) -> void:
	var top: Vector2 = _at(art, 0.5, 0.2)
	for i: int in 16:
		var angle: float = TAU * float(i) / 16.0 + _rng.randf_range(-0.15, 0.15)
		var out := Vector2(cos(angle), sin(angle) * 0.7)
		_add(Shape.STAR, 0.02 * float(i % 4), _rng.randf_range(0.7, 1.1), top + out * 8.0,
				out * _rng.randf_range(30.0, 62.0), -14.0, _rng.randf_range(4.0, 7.5),
				[CREAM, VIOLET, GOLD][i % 3], _rng.randf_range(-2.0, 2.0))
	_add(Shape.RING, 0.0, 0.5, top, Vector2.ZERO, 0.0, art.size.x * 0.55, VIOLET)


## Light running over the racks of steel, from left to right.
func _armoury(art: Rect2) -> void:
	for i: int in 9:
		var across: float = float(i) / 8.0
		var spot: Vector2 = _at(art, 0.12 + 0.76 * across, _rng.randf_range(0.35, 0.8))
		_add(Shape.STAR, across * 0.3, 0.45, spot, Vector2(0.0, -6.0), 0.0, _rng.randf_range(7.0, 11.0),
				STEEL if i % 3 != 0 else GOLD, 1.2)
	for i: int in 8:
		_add(Shape.SPARK, 0.03 * float(i), 0.4, _at(art, 0.5, 0.7),
				Vector2.from_angle(_rng.randf_range(-PI, 0.0)) * _rng.randf_range(60.0, 120.0), 160.0, 1.6, STEEL)


## Three hammer blows on the anvil, and the chimney coughing smoke.
func _blacksmith(art: Rect2) -> void:
	var anvil: Vector2 = _at(art, 0.5, 0.78)
	for blow: int in HAMMER_BLOWS:
		var at_s: float = float(blow) * HAMMER_GAP_S
		_add(Shape.STAR, at_s, 0.16, anvil, Vector2.ZERO, 0.0, 18.0, CREAM)
		for i: int in 11:
			_add(Shape.SPARK, at_s, _rng.randf_range(0.35, 0.65), anvil,
					Vector2.from_angle(_rng.randf_range(-PI * 0.95, -PI * 0.05)) * _rng.randf_range(110.0, 230.0),
					380.0, 3.0, GOLD if i % 2 == 0 else EMBER)
	for i: int in 5:
		_add(Shape.PUFF, 0.12 * float(i), 1.0, _at(art, 0.68, 0.12), Vector2(_rng.randf_range(4.0, 14.0), -34.0),
				0.0, _rng.randf_range(6.0, 9.0), SMOKE)


## Two blades crossing in front of the hall.
func _training_hall(art: Rect2) -> void:
	var centre: Vector2 = _at(art, 0.5, 0.6)
	_add(Shape.SLASH, 0.0, 0.32, centre, Vector2.ZERO, 0.0, art.size.x * 0.42, CREAM, -PI * 0.25)
	_add(Shape.SLASH, 0.12, 0.32, centre, Vector2.ZERO, 0.0, art.size.x * 0.42, GOLD, -PI * 0.75)
	_add(Shape.STAR, 0.16, 0.24, centre, Vector2.ZERO, 0.0, 17.0, CREAM)
	for i: int in 10:
		_add(Shape.SPARK, 0.16, 0.4, centre, Vector2.from_angle(TAU * float(i) / 10.0) * _rng.randf_range(70.0, 130.0),
				120.0, 1.8, STEEL)
	_ground_dust(art, 6)


## Birds startled off the roof, and leaves shaken loose.
func _menagerie(art: Rect2) -> void:
	for i: int in 6:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		_add(Shape.BIRD, 0.04 * float(i), 1.3, _at(art, 0.5 + side * _rng.randf_range(0.05, 0.3), 0.25),
				Vector2(side * _rng.randf_range(25.0, 70.0), _rng.randf_range(-95.0, -55.0)), -20.0,
				_rng.randf_range(6.0, 8.5), FEATHER, _rng.randf_range(16.0, 22.0))
	for i: int in 12:
		_add(Shape.CHIP, _rng.randf_range(0.0, 0.15), _rng.randf_range(0.7, 1.1), _at(art, _rng.randf_range(0.15, 0.85), 0.35),
				Vector2(_rng.randf_range(-45.0, 45.0), _rng.randf_range(-50.0, -10.0)), 90.0, 3.4,
				LEAF.lightened(_rng.randf_range(0.0, 0.25)), _rng.randf_range(-6.0, 6.0))


## A block dropping into place: dust along the foot and chips flying.
func _keep(art: Rect2) -> void:
	_ground_dust(art, 14)
	_add(Shape.RING, 0.0, 0.4, _at(art, 0.5, 0.95), Vector2.ZERO, 0.0, art.size.x * 0.7, DUST)
	for i: int in 12:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		_add(Shape.CHIP, 0.02, _rng.randf_range(0.5, 0.8), _at(art, 0.5 + side * 0.35, 0.9),
				Vector2(side * _rng.randf_range(15.0, 80.0), _rng.randf_range(-150.0, -70.0)), 420.0,
				_rng.randf_range(3.0, 5.0), STONE.lightened(_rng.randf_range(0.0, 0.3)), _rng.randf_range(-9.0, 9.0))


## Dust rolling out to both sides of the building's foot.
func _ground_dust(art: Rect2, count: int) -> void:
	for i: int in count:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		_add(Shape.PUFF, _rng.randf_range(0.0, 0.06), _rng.randf_range(0.45, 0.75),
				_at(art, 0.5 + side * _rng.randf_range(0.2, 0.45), 0.95),
				Vector2(side * _rng.randf_range(20.0, 55.0), _rng.randf_range(-16.0, -4.0)), 0.0,
				_rng.randf_range(5.0, 9.0), DUST)


## The point `x`, `y` (0..1) of the building's visible art.
func _at(art: Rect2, x: float, y: float) -> Vector2:
	return art.position + art.size * Vector2(x, y)


## Queues one bit. `spin` is rad/s (flaps per second for BIRD, the fixed angle
## for SLASH).
func _add(shape: Shape, delay: float, life: float, pos: Vector2, velocity: Vector2, gravity: float,
		bit_size: float, color: Color, spin: float = 0.0) -> void:
	var bit := Bit.new()
	bit.shape = shape
	bit.delay = delay
	bit.life = life
	bit.pos = pos
	bit.velocity = velocity
	bit.gravity = gravity
	bit.size = bit_size
	bit.color = color
	bit.spin = spin
	_bits.append(bit)


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	for bit: Bit in _bits:
		var age: float = _time - bit.delay
		if age < 0.0 or age >= bit.life:
			continue
		var t: float = age / bit.life
		var at: Vector2 = bit.pos + bit.velocity * age + Vector2(0.0, 0.5 * bit.gravity * age * age)
		var color: Color = bit.color
		color.a *= clampf((1.0 - t) * 2.5, 0.0, 1.0)
		match bit.shape:
			Shape.SPARK:
				var speed: Vector2 = bit.velocity + Vector2(0.0, bit.gravity * age)
				draw_line(at, at - speed * 0.06, color, bit.size, true)
			Shape.PUFF:
				var radius: float = bit.size * lerpf(0.6, 1.7, sqrt(t))
				draw_circle(at, radius, color, true, -1.0, true)
				draw_circle(at - Vector2(radius, radius) * 0.25, radius * 0.55, Color(color.lightened(0.3), color.a * 0.7), true, -1.0, true)
			Shape.STAR:
				_draw_star(at, bit.size * sin(PI * minf(t * 1.4 + 0.15, 1.0)), bit.spin * age, color)
			Shape.CHIP:
				_draw_quad(at, Vector2(bit.size, bit.size * 0.65), bit.spin * age, color)
			Shape.CONFETTI:
				_draw_quad(at, Vector2(bit.size, bit.size * maxf(absf(cos(bit.spin * age)), 0.15) * 0.7), bit.spin * 0.3 * age, color)
			Shape.BIRD:
				_draw_bird(at, bit, age, color)
			Shape.RING:
				var spread: float = bit.size * (1.0 - pow(1.0 - t, 3.0))
				draw_set_transform(at, 0.0, Vector2(1.0, 0.36))
				draw_arc(Vector2.ZERO, spread, 0.0, TAU, 40, color, lerpf(6.0, 1.5, t), true)
				draw_set_transform(Vector2.ZERO)
			Shape.SLASH:
				_draw_slash(at, bit, t, color)


## A four-pointed twinkle.
func _draw_star(at: Vector2, radius: float, angle: float, color: Color) -> void:
	if radius < 0.5:
		return
	var points := PackedVector2Array()
	for i: int in 8:
		points.append(at + Vector2.from_angle(angle + TAU * float(i) / 8.0) * (radius if i % 2 == 0 else radius * 0.3))
	draw_colored_polygon(points, color)


func _draw_quad(at: Vector2, half: Vector2, angle: float, color: Color) -> void:
	draw_set_transform(at, angle)
	draw_rect(Rect2(-half, half * 2.0), color)
	draw_set_transform(Vector2.ZERO)


## Two wings beating around a small body.
func _draw_bird(at: Vector2, bit: Bit, age: float, color: Color) -> void:
	var lift: float = sin(bit.spin * age) * bit.size * 0.7
	for side: float in [-1.0, 1.0]:
		var elbow: Vector2 = at + Vector2(side * bit.size * 0.5, -lift * 0.7 - 1.0)
		draw_polyline(PackedVector2Array([at, elbow, at + Vector2(side * bit.size, -lift * 0.4 + 1.0)]), color, 2.4, true)
	draw_circle(at, 2.0, color, true, -1.0, true)


## A blade's sweep: a crescent running along its angle and thinning out.
func _draw_slash(at: Vector2, bit: Bit, t: float, color: Color) -> void:
	var along: Vector2 = Vector2.from_angle(bit.spin)
	var across: Vector2 = along.orthogonal()
	var reach: float = minf(t * 3.0, 1.0)
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i: int in 13:
		var u: float = float(i) / 12.0 * reach
		var bow: float = sin(PI * u)
		var mid: Vector2 = at - along * bit.size + along * bit.size * 2.0 * u
		upper.append(mid + across * bow * 10.0)
		lower.append(mid + across * bow * lerpf(2.0, 9.0, t))
	lower.reverse()
	upper.append_array(lower)
	draw_polyline(upper, Color(INK, color.a * 0.5), 2.0, true)
	draw_polyline(upper.slice(0, 13), color, lerpf(5.0, 1.0, t), true)

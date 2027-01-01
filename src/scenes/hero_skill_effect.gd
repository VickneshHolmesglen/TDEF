class_name HeroSkillEffect
extends Node2D

## The look of one hero skill cast (2026-12-23, GDD hero.md Rule 12a). The
## skill's delivery picks the shape and its damage type the colour: a swing
## throws a crescent, shots fly down their line, a volley fans out, a beam cracks
## over like lightning, zones burst outwards, a channel whirls around the hero and
## a buff sends a ring of light out to its reach (plus a bubble while it shields).
## Since 2026-12-30 a zone dropped on a monster arrives as a burning ball (or a
## shell) with a trail, out of the hero's hand or the sky; ice zones grow a wave of
## crystals that shatters; lightning forks. The hit itself never waits for the look.
## Placed by MissionScene on GEventBus.hero_skill_cast; frees itself.
## Reduce Motion: the struck area lights up and fades, nothing flies or spins.

## The cast arrived: at once, or when its ball reached the ground.
signal landed

const LIFE_SECONDS: float = 0.5
## How long a thrown ball / a meteor is in the air, and the trail behind it lasts.
const THROW_SECONDS: float = 0.18
const FALL_SECONDS: float = 0.3
const TRAIL_SECONDS: float = 0.42
const TRAIL_PUFFS: int = 20
const THROW_ARC_PX: float = 34.0
## Where a meteor comes from, relative to where it lands.
const SKY: Vector2 = Vector2(-210.0, -460.0)
const BALL_PX: float = 15.0
const METEOR_PX: float = 24.0
## Ice zones: rows of crystals from the middle outwards, x = share of the reach,
## y = crystals in the row. They stand until SHATTER_AT, then burst.
const ICE_SECONDS: float = 0.95
const ICE_ROWS: Array[Vector2] = [Vector2(0.4, 7.0), Vector2(0.68, 11.0), Vector2(0.95, 16.0)]
const ICE_HEIGHT_PX: float = 40.0
const WAVE_SHARE: float = 0.28
const RISE_SHARE: float = 0.09
const SHATTER_AT: float = 0.5
const ICE_WHITE: Color = Color(0.92, 0.98, 1.0)
const REJAG_SECONDS: float = 0.06
## Lightning stops dancing after this, so the fading bolt can be read.
const DANCE_SECONDS: float = 0.3
const BUFF_SECONDS: float = 0.8
const FLIGHT_SHARE: float = 0.4
const GROUND_SQUASH: float = 0.8
const CHEST_PX: float = 26.0
const VOLLEY_SHOTS: int = 5
const ZONE_MARKS: int = 16
const WHIRL_TURN_SPEED: float = 13.0
const WHIRL_BLADE_ANGLE: float = 1.9
const LIGHTNING_EDGE: Color = Color(0.5, 0.27, 0.05)
const DARK: Color = Color(0.12, 0.08, 0.07)
const PALE: Color = Color(1.0, 0.98, 0.9)
const STEEL: Color = Color(0.86, 0.9, 1.0)
const FLAME: Color = Color(1.0, 0.45, 0.12)
const FLAME_MID: Color = Color(1.0, 0.76, 0.25)
const HEAL: Color = Color(0.5, 0.95, 0.55)
const SHIELD: Color = Color(0.5, 0.8, 1.0)

var _data: HeroSkillEffectResource = null
var _color: Color = Color.WHITE
var _aim: Vector2 = Vector2.ZERO
var _radius: float = 0.0
var _cell: float = 64.0
var _time: float = 0.0
var _life: float = LIFE_SECONDS
var _still: bool = false
var _painted: bool = false
var _feet: Callable = Callable()
var _shielded: Callable = Callable()
var _bolt: PackedVector2Array = PackedVector2Array()
var _forks: Array[PackedVector2Array] = []
var _since_jag: float = 0.0
var _flight: float = 0.0
var _has_landed: bool = false
## Ice crystals, far ones first: {at: Vector2, row: float, size: float, lean: float}.
var _crystals: Array[Dictionary] = []


## Starts the effect at this node's position (the cast's origin). `aim` is the
## aimed spot relative to it. `feet` returns the hero's feet on screen, for the
## looks that follow the hero; `shielded` tells whether the cast's shield holds.
## Example: fx.setup(skill.effect_data, Vector2(128, 0), 64.0, _hero_feet_on_screen, func() -> bool: return false)
func setup(data: HeroSkillEffectResource, aim: Vector2, cell: float, feet: Callable, shielded: Callable) -> void:
	_data = data
	_aim = aim
	_cell = cell
	_radius = data.reach_cells * cell
	_feet = feet
	_shielded = shielded
	_color = color_for(data)
	_still = ReduceMotion.enabled()
	z_index = 7
	if data.delivery == "channel" and data.damage_type != "":
		_life = data.zone_duration + 0.2
	elif data.damage_type == "":
		_life = maxf(BUFF_SECONDS, data.buff_duration if data.cast_shield > 0.0 else 0.0)
	elif data.delivery == "aoe_zone":
		if data.zone_at_target and not _still:
			_flight = FALL_SECONDS if data.falls_from_sky else THROW_SECONDS
		if data.damage_type == "ice":
			_grow_crystals()
		_life = _flight + (ICE_SECONDS if data.damage_type == "ice" else LIFE_SECONDS)
	if data.delivery == "beam":
		_build_bolt()
	if data.delivery != "aoe_zone":  # a zone bursts where and when it lands
		_painted = _play_painted()
	queue_redraw()


## The painted part of the look. Reach rings, flying shots, the beam and the
## channel's whirl stay drawn: they show exact lines and distances.
func _play_painted() -> bool:
	var host: Node = get_parent()
	if _data.damage_type == "":
		return PaintedVfx.play(self, &"Blessing", Vector2.ZERO, _cell, _color) != null
	match _data.delivery:
		"melee_arc":
			return PaintedVfx.play(host, &"Slash", position, _radius, _color, _aim.angle() + PI * 0.5, z_index) != null
		"beam":
			return PaintedVfx.play_element(host, _data.damage_type, position + _aim - Vector2(0.0, CHEST_PX), 40.0, _color,
					z_index) != null
		"aoe_zone" when _data.damage_type != "ice":  # ice grows its own crystals
			var at: Vector2 = position + (_aim if _data.zone_at_target else Vector2.ZERO)
			if _data.damage_type == "physical":
				return PaintedVfx.play(host, &"Ground_Slam", at, _radius, Color.WHITE, 0.0, z_index) != null
			return PaintedVfx.play_element(host, _data.damage_type, at, _radius * 0.8, _color, z_index) != null
	return false


## The colour a skill is drawn in: its element, steel for physical blows, green
## for heals, blue for shields and gold for the other buffs.
static func color_for(data: HeroSkillEffectResource) -> Color:
	match data.damage_type:
		"physical":
			return STEEL
		"fire":
			return FLAME
		"ice":
			return ProjectileVisual.ELEMENT_COLORS["frost"]
		"":
			if data.cast_heal > 0.0:
				return HEAL
			return SHIELD if data.cast_shield > 0.0 else ProjectileVisual.ARCHETYPE_COLORS["support"]
	return ProjectileVisual.ELEMENT_COLORS.get(data.damage_type, Color.WHITE)


## The mark the cast leaves on the ground where it lands, ShotMarks.Kind.NONE for
## none: zones mark their middle, lightning the spot it strikes.
static func mark_kind(data: HeroSkillEffectResource) -> ShotMarks.Kind:
	if data.damage_type == "" or not (data.delivery == "aoe_zone" or (data.delivery == "beam" and data.damage_type == "lightning")):
		return ShotMarks.Kind.NONE
	if data.damage_type == "physical":
		return ShotMarks.Kind.HOLE
	return ShotMarks.kind_of(AttackStyle.MAGIC, "frost" if data.damage_type == "ice" else data.damage_type)


## Radius of that mark in px, for cells of `cell` px: a cell at most, however wide the zone.
static func mark_radius(data: HeroSkillEffectResource, cell: float) -> float:
	return cell * (0.3 if data.delivery == "beam" else minf(data.reach_cells * 0.45, 1.0))


func _process(delta: float) -> void:
	_time += delta
	if not _has_landed and _time >= _flight:
		_has_landed = true
		if _data.delivery == "aoe_zone" and _data.damage_type != "":
			_painted = _play_painted()
		landed.emit()
	if not _still and not _bolt.is_empty() and _time < DANCE_SECONDS:
		_since_jag += delta
		if _since_jag >= REJAG_SECONDS:
			_since_jag = 0.0
			_build_bolt()
	var follows: bool = _data.delivery == "channel" or _data.damage_type == ""
	if follows and _feet.is_valid():
		global_position = _feet.call()
	# A shield broken early ends its bubble; the cast ring still plays out.
	if _time >= _life or (_time > BUFF_SECONDS and _data.damage_type == "" and not _shielded.call()):
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _data == null:
		return
	var t: float = clampf(_time / _life, 0.0, 1.0)
	if _data.damage_type == "":
		_draw_buff()
		return
	match _data.delivery:
		"melee_arc":
			_draw_swing(t)
		"projectile_pierce":
			_draw_shot(_aim.normalized() * _radius, t, 1.0)
		"projectile_spread":
			for i: int in VOLLEY_SHOTS:
				var share: float = float(i) / float(VOLLEY_SHOTS - 1) * 2.0 - 1.0
				_draw_shot(_aim.normalized().rotated(share * HeroSkillShape.SPREAD_HALF_ANGLE) * _radius, t, 0.7)
		"beam":
			_draw_bolt(t)
		"aoe_zone":
			_draw_cast_zone()
		"channel":
			_draw_whirl(t)


## A crescent sweeping across the struck arc, over a wash of the arc itself.
func _draw_swing(t: float) -> void:
	var fade: float = 1.0 - t
	var from: float = _aim.angle() - HeroSkillShape.ARC_HALF_ANGLE
	var sweep: float = HeroSkillShape.ARC_HALF_ANGLE * 2.0 * (1.0 if _still else clampf(t / FLIGHT_SHARE, 0.05, 1.0))
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i: int in 19:
		var share: float = float(i) / 18.0
		var way := Vector2.from_angle(from + sweep * share)
		outer.append(way * _radius)
		inner.append(way * _radius * (1.0 - 0.34 * sin(share * PI) - 0.02))
	inner.reverse()
	var wash := outer.duplicate()
	wash.append(Vector2.ZERO)
	draw_colored_polygon(wash, Color(_color, 0.16 * fade))
	if _painted:
		return
	outer.append_array(inner)
	draw_colored_polygon(outer, Color(_color, 0.85 * fade))
	draw_polyline(outer, Color(DARK, 0.7 * fade), 2.0, true)


## A bolt running down `line` with a tapering trail.
func _draw_shot(line: Vector2, t: float, thickness: float) -> void:
	var lift := Vector2(0.0, -CHEST_PX)
	var head: float = 1.0 if _still else clampf(t / FLIGHT_SHARE, 0.0, 1.0)
	var fade: float = 1.0 - clampf((t - FLIGHT_SHARE) / (1.0 - FLIGHT_SHARE), 0.0, 1.0)
	var tail: float = 0.0 if _still else maxf(0.0, head - 0.55)
	var side: Vector2 = line.orthogonal().normalized() * 7.0 * thickness
	var tip: Vector2 = line * head + lift
	var back: Vector2 = line * tail + lift
	if tip.distance_to(back) < 4.0:
		return
	draw_colored_polygon(PackedVector2Array([back, tip + side, tip - side]), Color(_color, 0.7 * fade))
	draw_line(back, tip, Color(PALE, 0.9 * fade), 2.5 * thickness, true)
	draw_circle(tip, 9.0 * thickness, Color(DARK, 0.55 * fade))
	draw_circle(tip, 7.0 * thickness, Color(_color, fade))
	draw_circle(tip, 3.5 * thickness, Color(PALE, fade))


func _build_bolt() -> void:
	var lift := Vector2(0.0, -CHEST_PX)
	_bolt = ChainLightningVfx.jagged(lift, _aim + lift, 12.0)
	if _data.damage_type == "lightning":
		_forks = ChainLightningVfx.forks(_bolt)


func _draw_bolt(t: float) -> void:
	if _aim.length() < 1.0:
		return
	var fade: float = 1.0 - t
	var batch := ShapeBatch.new()
	if _data.damage_type == "lightning":  # a dark edge, or it is lost on a pale road
		var edge := Color(LIGHTNING_EDGE, 0.75 * fade)
		batch.polyline(_bolt, edge, 11.0)
		ChainLightningVfx.draw_forks(batch, _forks, edge, edge)
	ChainLightningVfx.draw_forks(batch, _forks, Color(_color, 0.6 * fade), Color(PALE, fade))
	batch.polyline(_bolt, Color(_color, 0.35 * fade), 13.0)
	batch.polyline(_bolt, Color(_color, 0.95 * fade), 6.0)
	batch.polyline(_bolt, Color(PALE, fade), 2.5)
	var end: Vector2 = _bolt[-1]
	if _data.damage_type == "lightning":
		for i: int in 7:  # sparks thrown off the struck monster
			var way := Vector2.from_angle(float(i) * TAU / 7.0 + 0.4)
			var out: float = 1.0 if _still else minf(t * 4.0, 1.0)
			batch.line(end + way * 12.0 * out, end + way * (18.0 + 6.0 * float(i % 3)) * out, Color(_color.lightened(0.3), fade), 3.0)
	if not _painted:
		batch.circle(end, 14.0 * fade, Color(PALE, 0.8 * fade))
	batch.flush(self)


## A zone: first the ball on its way (if one is thrown), then the burst.
func _draw_cast_zone() -> void:
	var at: Vector2 = _aim if _data.zone_at_target else Vector2.ZERO
	if _time >= _flight:
		var t: float = clampf((_time - _flight) / (_life - _flight), 0.0, 1.0)
		if _data.damage_type == "ice":
			_draw_ice_wave(at, t)
		else:
			_draw_zone(at, t)
	elif _data.falls_from_sky:  # its shadow closes in on the spot
		var k: float = _time / _flight
		draw_circle(at, _radius * lerpf(0.9, 0.3, k), Color(DARK, 0.4 * k))
	if _flight > 0.0:
		_draw_trail(at)
		if _time < _flight:
			_draw_ball(_ball_at(at, _time / _flight), _time / _flight)


## Where the thrown ball is, `k` (0 to 1) of the way to `at`.
func _ball_at(at: Vector2, k: float) -> Vector2:
	if _data.falls_from_sky:
		return at + SKY * (1.0 - k)
	return Vector2(0.0, -CHEST_PX).lerp(at, k) - Vector2(0.0, THROW_ARC_PX * 4.0 * k * (1.0 - k))


func _ball_size() -> float:
	return METEOR_PX if _data.falls_from_sky else BALL_PX


## Puffs hanging where the ball flew by, each burning down from yellow over
## orange to smoke while it rises. They outlive the ball.
func _draw_trail(at: Vector2) -> void:
	var burns: bool = _data.damage_type == "fire"
	for i: int in TRAIL_PUFFS:
		var k: float = float(i) / TRAIL_PUFFS
		var age: float = (_time - k * _flight) / TRAIL_SECONDS
		if age <= 0.0 or age >= 1.0:
			continue
		var side := Vector2.from_angle(float(i) * 2.4) * _ball_size() * 0.5 * age
		var spot: Vector2 = _ball_at(at, k) + side - Vector2(0.0, 16.0 * age)
		var size: float = _ball_size() * (1.0 - age) * (0.75 + 0.25 * float(i % 3) / 2.0)
		if not burns:
			draw_circle(spot, size * 0.7, Color(STEEL.darkened(0.35), 0.45 * (1.0 - age)))
			continue
		draw_circle(spot, size * 1.15, Color(DARK.lerp(_color, 0.45), 0.4 * (1.0 - age)))
		draw_circle(spot, size, Color(FLAME_MID.lerp(_color.darkened(0.15), minf(age * 2.0, 1.0)), 0.9 * (1.0 - age * age)))
		if age < 0.45:
			draw_circle(spot, size * 0.5, Color(PALE, 0.8 * (1.0 - age / 0.45)))
		if i % 2 == 0:  # an ember shaken loose, falling
			draw_circle(spot + side * 2.4 + Vector2(0.0, 40.0 * age * age), 2.6 * (1.0 - age) + 0.6, Color(FLAME_MID, 1.0 - age))


## The ball itself: dark rim, flame licking back, white-hot front.
func _draw_ball(at: Vector2, k: float) -> void:
	var size: float = _ball_size()
	if _data.damage_type != "fire":
		draw_circle(at, size * 0.62, DARK)
		draw_circle(at + Vector2(-1.5, -2.0), size * 0.3, STEEL)
		return
	var way: Vector2 = (_ball_at(_aim, minf(k + 0.05, 1.0)) - _ball_at(_aim, maxf(k - 0.05, 0.0))).normalized()
	for layer: Array in [[1.2, DARK.lerp(_color, 0.35)], [1.0, _color], [0.72, FLAME_MID], [0.42, PALE]]:
		var r: float = size * float(layer[0])
		var side: Vector2 = way.orthogonal() * r * 0.92
		draw_colored_polygon(PackedVector2Array([at + side, at - way * r * 2.6, at - side]), layer[1])
		draw_circle(at, r, layer[1])


func _grow_crystals() -> void:
	for row: Vector2 in ICE_ROWS:
		var turn: float = randf() * TAU
		for i: int in int(row.y):
			var way := Vector2.from_angle(turn + (float(i) + randf_range(-0.25, 0.25)) * TAU / row.y)
			_crystals.append({"at": way * _radius * row.x * randf_range(0.93, 1.04), "row": row.x,
					"size": randf_range(0.75, 1.2) * lerpf(0.75, 1.15, row.x), "lean": way.x * 0.45})
	_crystals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["at"] as Vector2).y < (b["at"] as Vector2).y)


## Ice zones: a wave runs outwards, crystals shoot up behind it, stand for a
## moment and then burst all at once into splinters.
func _draw_ice_wave(at: Vector2, t: float) -> void:
	var fade: float = 1.0 - t
	var wave: float = 1.0 if _still else 1.0 - pow(1.0 - clampf(t / WAVE_SHARE, 0.0, 1.0), 2.0)
	draw_circle(at, _radius * wave, Color(_color, 0.3 * fade))
	draw_arc(at, _radius * wave, 0.0, TAU, 64, Color(DARK, 0.4 * fade), 9.0, true)
	draw_arc(at, _radius * wave, 0.0, TAU, 64, Color(ICE_WHITE.lerp(_color, 0.4), fade), 5.0, true)
	var burst: float = clampf((t - SHATTER_AT) / (1.0 - SHATTER_AT), 0.0, 1.0)
	if burst > 0.0 and not _still:  # the crack that breaks them runs out as a second ring
		draw_arc(at, _radius * (0.35 + 0.75 * sqrt(burst)), 0.0, TAU, 64, Color(ICE_WHITE, 0.8 * (1.0 - burst)), 7.0 * (1.0 - burst) + 0.5, true)
	for c: Dictionary in _crystals:
		var foot: Vector2 = at + (c["at"] as Vector2)
		var high: float = ICE_HEIGHT_PX * float(c["size"])
		if _still or burst <= 0.0:
			# Up with a little overshoot from the moment the wave reaches its row.
			var reached: float = WAVE_SHARE * (1.0 - sqrt(1.0 - float(c["row"])))
			var up: float = 1.0 if _still else clampf((t - reached) / RISE_SHARE, 0.0, 1.2)
			if up > 0.05:
				_draw_crystal(foot, high * minf(up, 2.2 - up), float(c["lean"]), 1.0 if burst <= 0.0 else 1.0 - burst)
		else:
			_draw_splinters(foot, high, float(c["lean"]), burst)


## A standing crystal: dark rim, a lit and a shaded face, a white ridge.
func _draw_crystal(foot: Vector2, high: float, lean: float, alpha: float) -> void:
	var half: float = high * 0.2
	var tip: Vector2 = foot + Vector2(lean * high, -high)
	var left: Vector2 = foot + Vector2(-half + lean * high * 0.55, -high * 0.6)
	var right: Vector2 = foot + Vector2(half + lean * high * 0.55, -high * 0.6)
	var ridge: Vector2 = foot + Vector2(-half * 0.15 + lean * high * 0.5, -high * 0.5)
	var base_l: Vector2 = foot + Vector2(-half * 0.8, 0.0)
	var base_r: Vector2 = foot + Vector2(half * 0.8, 0.0)
	draw_colored_polygon(PackedVector2Array([base_l, left, tip, ridge, foot]), Color(_color.lightened(0.45), alpha))
	draw_colored_polygon(PackedVector2Array([foot, ridge, tip, right, base_r]), Color(_color.darkened(0.3), alpha))
	draw_polyline(PackedVector2Array([base_l, left, tip, right, base_r]), Color(0.12, 0.2, 0.36, 0.8 * alpha), 1.8, true)
	draw_line(ridge, tip, Color(ICE_WHITE, alpha), 1.5, true)


## What a crystal leaves when it bursts: four splinters thrown out and up, tumbling.
func _draw_splinters(foot: Vector2, high: float, lean: float, k: float) -> void:
	for i: int in 4:
		var own: float = fposmod(foot.x * 0.37 + foot.y * 0.61 + float(i) * 0.618, 1.0)
		var out := Vector2((own - 0.5) * 70.0 + lean * 90.0, -30.0 - 40.0 * own) * k + Vector2(0.0, 95.0 * k * k)
		var spot: Vector2 = foot + Vector2(lean * high, -high) * (0.2 + 0.22 * float(i)) + out
		var way := Vector2.from_angle(own * TAU + k * 9.0 * (own - 0.5)) * high * 0.24 * (1.0 - 0.6 * k)
		var side: Vector2 = way.orthogonal() * 0.38
		draw_colored_polygon(PackedVector2Array([spot - way, spot + side, spot + way, spot - side]),
				Color(ICE_WHITE.lerp(_color.darkened(0.25), own), 1.0 - k * k))


## A burst rolling out to the zone's edge, with the element rising inside it.
func _draw_zone(at: Vector2, t: float) -> void:
	var grow: float = 1.0 if _still else 1.0 - pow(1.0 - clampf(t / FLIGHT_SHARE, 0.0, 1.0), 2.0)
	var fade: float = 1.0 - t * t
	draw_circle(at, _radius * grow, Color(_color, 0.32 * fade))
	draw_circle(at, _radius * grow * 0.6, Color(_color.lightened(0.35), 0.3 * fade))
	draw_arc(at, _radius * grow, 0.0, TAU, 56, Color(DARK, 0.45 * fade), 10.0, true)
	draw_arc(at, _radius * grow, 0.0, TAU, 56, Color(_color.lightened(0.2), fade), 6.0, true)
	if _painted:
		return
	var height: float = 1.0 if _still else sin(clampf(t * 1.1 + 0.12, 0.0, 1.0) * PI)
	for i: int in ZONE_MARKS:
		# Golden-angle spiral, back to front so the near marks overlap the far ones.
		var spot: Vector2 = Vector2.from_angle(float(i) * 2.4) * _radius * grow * 0.92 * sqrt((float(i) + 0.5) / ZONE_MARKS)
		_draw_mark(at + spot, height * (0.75 + 0.35 * float(i % 3)), fade)


## One flame, ice shard, poison bubble, spark or puff of dust, `size` about 0-1.4.
func _draw_mark(at: Vector2, size: float, alpha: float) -> void:
	if size < 0.1:
		return
	match _data.damage_type:
		"fire":
			_draw_blade(at, 15.0 * size, 58.0 * size, Color(_color.darkened(0.2), 0.9 * alpha))
			_draw_blade(at, 10.0 * size, 42.0 * size, Color(FLAME_MID, alpha))
			_draw_blade(at, 5.0 * size, 24.0 * size, Color(PALE, alpha))
		"ice":
			_draw_blade(at, 9.0 * size, 52.0 * size, Color(_color.darkened(0.25), 0.95 * alpha))
			_draw_blade(at, 4.0 * size, 44.0 * size, Color(PALE, 0.9 * alpha))
		"lightning":
			var top := at + Vector2(6.0, -46.0 * size)
			var bend := at + Vector2(-8.0, -22.0 * size)
			draw_polyline(PackedVector2Array([top, bend, at + Vector2(5.0, -20.0 * size), at]), Color(_color, alpha), 5.0, true)
			draw_polyline(PackedVector2Array([top, bend, at + Vector2(5.0, -20.0 * size), at]), Color(PALE, alpha), 2.0, true)
		_:
			var lift := Vector2(0.0, -20.0 * size)
			draw_circle(at + lift, 11.0 * size, Color(_color.darkened(0.3), 0.75 * alpha))
			draw_circle(at + lift, 8.5 * size, Color(_color, 0.85 * alpha))
			draw_circle(at + lift + Vector2(-3.0, -3.0) * size, 2.8 * size, Color(PALE, 0.9 * alpha))


## A pointed leaf standing on `at`, widest a quarter of the way up.
func _draw_blade(at: Vector2, half_width: float, height: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at, at + Vector2(-half_width, -height * 0.25), at + Vector2(0.0, -height),
			at + Vector2(half_width, -height * 0.25)]), color)


## Two tapering blades of colour circling the hero, and a ring on every strike.
func _draw_whirl(t: float) -> void:
	var fade: float = clampf((1.0 - t) * 6.0, 0.0, 1.0)
	draw_circle(Vector2.ZERO, _radius, Color(_color, 0.12 * fade))
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 56, Color(_color, 0.5 * fade), 2.0, true)
	var beat: float = fmod(_time, _data.zone_pulse_interval) / _data.zone_pulse_interval
	draw_arc(Vector2.ZERO, _radius * (1.0 if _still else beat), 0.0, TAU, 56, Color(PALE, 0.6 * (1.0 - beat) * fade), 4.0, true)
	if _still:
		return
	for blade: int in 2:
		var lead: float = _time * WHIRL_TURN_SPEED + blade * PI
		var edge := PackedVector2Array()
		var inner := PackedVector2Array()
		for i: int in 15:
			var share: float = float(i) / 14.0  # 0 = the leading tip, 1 = the tail
			var way := Vector2.from_angle(lead - share * WHIRL_BLADE_ANGLE)
			var thick: float = 0.34 * sin(pow(share, 0.6) * PI) + 0.01
			edge.append(way * _radius * 0.95)
			inner.append(way * _radius * (0.95 - thick))
		inner.reverse()
		edge.append_array(inner)
		draw_colored_polygon(edge, Color(_color, 0.75 * fade))
		edge.append(edge[0])
		draw_polyline(edge, Color(PALE, 0.7 * fade), 1.5, true)


## A ring of light out to the buff's reach, motes climbing, and the shield bubble.
func _draw_buff() -> void:
	var t: float = clampf(_time / BUFF_SECONDS, 0.0, 1.0)
	var reach: float = _radius if _radius > 0.0 else _cell
	if t < 1.0:
		var ring: float = reach * (1.0 if _still else 1.0 - pow(1.0 - t, 3.0))
		draw_circle(Vector2.ZERO, ring, Color(_color, 0.14 * (1.0 - t)))
		draw_arc(Vector2.ZERO, ring, 0.0, TAU, 56, Color(_color, 1.0 - t), 5.0, true)
		for i: int in 0 if _painted else 10:
			var foot: Vector2 = Vector2.from_angle(float(i) * 2.4) * _cell * (0.3 + 0.07 * i) * Vector2(1.0, GROUND_SQUASH)
			var climb: float = 0.5 if _still else t
			draw_circle(foot + Vector2(0.0, -70.0 * climb), 3.5, Color(_color.lightened(0.4), 1.0 - t))
	if _data.cast_shield > 0.0 and _shielded.call():
		var shell: float = clampf((_life - _time) / 0.4, 0.0, 1.0)
		draw_circle(Vector2(0.0, -CHEST_PX), 40.0, Color(SHIELD, 0.14 * shell))
		draw_arc(Vector2(0.0, -CHEST_PX), 40.0, 0.0, TAU, 40, Color(SHIELD, 0.8 * shell), 2.5, true)
		draw_arc(Vector2(0.0, -CHEST_PX), 34.0, PI * 1.1, PI * 1.45, 12, Color(PALE, 0.8 * shell), 3.0, true)

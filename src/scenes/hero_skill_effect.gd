class_name HeroSkillEffect
extends Node2D

## The look of one hero skill cast (2026-12-23, GDD hero.md Rule 12a). The
## skill's delivery picks the shape and its damage type the colour: a swing
## throws a crescent, shots fly down their line, a volley fans out, a beam forks
## like lightning, zones burst outwards, a channel whirls around the hero and a
## buff sends a ring of light out to its reach (plus a bubble while it shields).
## Placed by MissionScene on GEventBus.hero_skill_cast; frees itself.
## Reduce Motion: the struck area lights up and fades, nothing flies or spins.

const LIFE_SECONDS: float = 0.5
const BUFF_SECONDS: float = 0.8
const FLIGHT_SHARE: float = 0.4
const GROUND_SQUASH: float = 0.8
const CHEST_PX: float = 26.0
const VOLLEY_SHOTS: int = 5
const ZONE_MARKS: int = 16
const WHIRL_TURN_SPEED: float = 13.0
const WHIRL_BLADE_ANGLE: float = 1.9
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
	if data.delivery == "beam":
		_build_bolt()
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
		"aoe_zone":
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


func _process(delta: float) -> void:
	_time += delta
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
			_draw_zone(_aim if _data.zone_at_target else Vector2.ZERO, t)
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
	var rng := RandomNumberGenerator.new()
	var steps: int = maxi(3, roundi(_aim.length() / 26.0))
	var side: Vector2 = _aim.orthogonal().normalized()
	for i: int in steps + 1:
		var ends: bool = i == 0 or i == steps
		_bolt.append(_aim * (float(i) / steps) + Vector2(0.0, -CHEST_PX)
				+ side * (0.0 if ends else rng.randf_range(-11.0, 11.0)))


func _draw_bolt(t: float) -> void:
	if _aim.length() < 1.0:
		return
	var fade: float = 1.0 - t
	draw_polyline(_bolt, Color(_color, 0.35 * fade), 13.0, true)
	draw_polyline(_bolt, Color(_color, 0.95 * fade), 6.0, true)
	draw_polyline(_bolt, Color(PALE, fade), 2.5, true)
	if not _painted:
		draw_circle(_bolt[_bolt.size() - 1], 14.0 * fade, Color(PALE, 0.8 * fade))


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

class_name LootBurst
extends Node2D

## Loot (2026-12-10): what the player sees of one kill drop. Placed by
## MissionScene on GEventBus.loot_dropped; the material is already in the
## inventory, so this is cosmetic only.
##   1. Burst: GEM_COUNT gems pop out of the corpse on random arcs under
##      gravity and bounce up to BOUNCES times, each bounce smaller.
##   2. Rest: they sit and glint until REST_UNTIL (staggered per gem).
##   3. Fly: each accelerates to the hero (target_source), leaving a short
##      trail; on arrival it flashes, emits GEventBus.loot_picked_up (the
##      pickup chime) and disappears. The node frees itself when all are gone.
## If the target is unavailable (target_source returns Vector2.INF, e.g. the
## hero is down) the resting gems fade where they lie instead.
## Reduce Motion: no bounces; gems slide out flat, then fly as normal.

const GRAVITY: float = 900.0
const LAUNCH_UP_MIN: float = 190.0
const LAUNCH_UP_MAX: float = 260.0
const LAUNCH_OUT_MIN: float = 40.0
const LAUNCH_OUT_MAX: float = 90.0
const BOUNCES: int = 2
const BOUNCE_KEEP: float = 0.42
const REST_UNTIL: float = 0.75
const REST_STAGGER: float = 0.07
const FLY_START_SPEED: float = 120.0
const FLY_ACCEL: float = 1600.0
const FLY_MAX_SECONDS: float = 1.4
const ARRIVE_DISTANCE: float = 14.0
const FADE_SECONDS: float = 0.35
const FLASH_SECONDS: float = 0.22
## Gems per drop: one per unit of quantity, at most this many.
const MAX_GEMS: int = 3
## Gems alive across every burst; past this, new bursts show a single gem.
const LIVE_GEM_SOFT_CAP: int = 48
## Whole-effect scale: gems must read at the fitted mission zoom (~0.7).
const DRAW_SCALE: float = 1.9
const OUTLINE: Color = Color(0.1, 0.07, 0.06)
const RARITY_COLORS: Dictionary[String, Color] = {
	"": Color(0.82, 0.86, 0.9),
	"Common": Color(0.82, 0.86, 0.9),
	"Uncommon": Color(0.45, 0.9, 0.45),
	"Rare": Color(0.4, 0.7, 1.0),
	"Legendary": Color(1.0, 0.68, 0.22),
}
const LURE_COLOR: Color = Color(0.95, 0.5, 0.95)

enum Phase { AIR, REST, FLY, FLASH, FADE, GONE }

static var _live_gems: int = 0

var _material_id: StringName = &""
var _color: Color = Color.WHITE
var _target_source: Callable = Callable()
var _still: bool = false
var _time: float = 0.0
var _gems: Array[Dictionary] = []


## Number of loot gems alive across all bursts (soft cap bookkeeping).
static func live_gem_count() -> int:
	return _live_gems


## Gem colour for a material: lure pink, else its rarity colour (Common grey).
## Example: LootBurst.color_for(&"ore_common") -> pale steel.
static func color_for(material_id: StringName) -> Color:
	if material_id == &"menagerie_lure":
		return LURE_COLOR
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(material_id)
	var rarity: String = definition.rarity if definition != null else ""
	return RARITY_COLORS.get(rarity, RARITY_COLORS[""])


## How many gems a drop of `quantity` shows, given the gems already alive.
## Example: gem_count_for(5, 0) -> 3; gem_count_for(5, 60) -> 1.
static func gem_count_for(quantity: int, live: int, max_gems: int = MAX_GEMS) -> int:
	if live >= LIVE_GEM_SOFT_CAP:
		return 1
	return clampi(quantity, 1, max_gems)


## Starts the burst at this node's position. `target_source` returns the
## hero's on-screen chest point (global), or Vector2.INF when there is none.
## Example: fx.setup(&"ore_common", 2, func() -> Vector2: return hero_point)
func setup(material_id: StringName, quantity: int, target_source: Callable, rng_seed: int = 0,
		max_gems: int = MAX_GEMS) -> void:
	_material_id = material_id
	_color = color_for(material_id)
	_target_source = target_source
	_still = ReduceMotion.enabled()
	var rng := RandomNumberGenerator.new()
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	var count: int = gem_count_for(quantity, _live_gems, max_gems)
	for i: int in count:
		var angle: float = rng.randf_range(0.0, TAU)
		var out: float = rng.randf_range(LAUNCH_OUT_MIN, LAUNCH_OUT_MAX)
		_gems.append({
			&"ground": Vector2.ZERO,
			&"z": 0.0,
			&"vel": Vector2.from_angle(angle) * out * Vector2(1.0, 0.6),
			&"vz": 0.0 if _still else rng.randf_range(LAUNCH_UP_MIN, LAUNCH_UP_MAX),
			&"bounces": 0,
			&"phase": Phase.AIR,
			&"rest_until": REST_UNTIL + REST_STAGGER * i,
			&"phase_time": 0.0,
			&"fly_speed": FLY_START_SPEED,
			&"world": Vector2.ZERO,
			&"trail": [] as Array[Vector2],
			&"spin": rng.randf_range(0.0, TAU),
		})
	_live_gems += count


## Launches the gems from `height` px above the ground, `power` times as hard
## (a chest's mouth rather than a corpse). Call right after setup().
## Example: fx.launch_from(30.0, 1.4)
func launch_from(height: float, power: float) -> void:
	for gem: Dictionary in _gems:
		gem[&"vel"] = (gem[&"vel"] as Vector2) * power
		if not _still:
			gem[&"z"] = height
			gem[&"vz"] = float(gem[&"vz"]) * power


## Gems still on screen (any phase but GONE).
func gem_count() -> int:
	var n: int = 0
	for gem: Dictionary in _gems:
		if gem[&"phase"] != Phase.GONE:
			n += 1
	return n


func _exit_tree() -> void:
	_live_gems = maxi(0, _live_gems - gem_count())
	for gem: Dictionary in _gems:
		gem[&"phase"] = Phase.GONE


func _process(delta: float) -> void:
	_time += delta
	var target: Vector2 = _target()
	for gem: Dictionary in _gems:
		_step_gem(gem, delta, target)
	if gem_count() == 0:
		queue_free()
	queue_redraw()


func _target() -> Vector2:
	if not _target_source.is_valid():
		return Vector2.INF
	return _target_source.call()


func _step_gem(gem: Dictionary, delta: float, target: Vector2) -> void:
	gem[&"phase_time"] = float(gem[&"phase_time"]) + delta
	match gem[&"phase"]:
		Phase.AIR:
			_step_air(gem, delta)
		Phase.REST:
			if _time >= float(gem[&"rest_until"]):
				_set_phase(gem, Phase.FLY if target != Vector2.INF else Phase.FADE)
				gem[&"world"] = global_position + gem[&"ground"]
		Phase.FLY:
			if target == Vector2.INF:
				_set_phase(gem, Phase.FADE)
				return
			_step_fly(gem, delta, target)
		Phase.FLASH:
			if float(gem[&"phase_time"]) >= FLASH_SECONDS:
				_retire(gem)
		Phase.FADE:
			if float(gem[&"phase_time"]) >= FADE_SECONDS:
				_retire(gem)


func _step_air(gem: Dictionary, delta: float) -> void:
	var vel: Vector2 = gem[&"vel"]
	gem[&"ground"] = (gem[&"ground"] as Vector2) + vel * delta
	if _still:
		gem[&"vel"] = vel * maxf(0.0, 1.0 - 6.0 * delta)
		if float(gem[&"phase_time"]) >= 0.3:
			_set_phase(gem, Phase.REST)
		return
	var vz: float = float(gem[&"vz"]) - GRAVITY * delta
	var z: float = float(gem[&"z"]) + vz * delta
	if z <= 0.0 and vz < 0.0:
		z = 0.0
		var bounces: int = int(gem[&"bounces"]) + 1
		gem[&"bounces"] = bounces
		if bounces > BOUNCES:
			vz = 0.0
			gem[&"vel"] = Vector2.ZERO
			_set_phase(gem, Phase.REST)
		else:
			vz = -vz * BOUNCE_KEEP
			gem[&"vel"] = vel * 0.55
	gem[&"z"] = z
	gem[&"vz"] = vz


func _step_fly(gem: Dictionary, delta: float, target: Vector2) -> void:
	var speed: float = float(gem[&"fly_speed"]) + FLY_ACCEL * delta
	gem[&"fly_speed"] = speed
	var world: Vector2 = gem[&"world"]
	var trail: Array[Vector2] = gem[&"trail"]
	trail.push_front(world)
	if trail.size() > 4:
		trail.pop_back()
	var to_target: Vector2 = target - world
	var step: float = speed * delta
	if to_target.length() <= maxf(ARRIVE_DISTANCE, step) or float(gem[&"phase_time"]) >= FLY_MAX_SECONDS:
		gem[&"world"] = target
		_set_phase(gem, Phase.FLASH)
		GEventBus.loot_picked_up.emit(_material_id)
		return
	gem[&"world"] = world + to_target.normalized() * step


func _set_phase(gem: Dictionary, phase: Phase) -> void:
	gem[&"phase"] = phase
	gem[&"phase_time"] = 0.0


func _retire(gem: Dictionary) -> void:
	gem[&"phase"] = Phase.GONE
	_live_gems = maxi(0, _live_gems - 1)


func _draw() -> void:
	for gem: Dictionary in _gems:
		_draw_gem(gem)


func _draw_gem(gem: Dictionary) -> void:
	var phase: Phase = gem[&"phase"]
	if phase == Phase.GONE:
		return
	var size: float = 6.0 * DRAW_SCALE
	var spin: float = float(gem[&"spin"]) + _time * 2.5
	if phase == Phase.FLY or phase == Phase.FLASH:
		var local: Vector2 = to_local(gem[&"world"])
		if phase == Phase.FLASH:
			var k: float = clampf(float(gem[&"phase_time"]) / FLASH_SECONDS, 0.0, 1.0)
			var ring := Color(_color.lightened(0.5), 1.0 - k)
			draw_arc(local, size * (0.8 + 1.6 * k), 0.0, TAU, 20, ring, 2.5)
			_draw_star(local, size * (1.0 - 0.6 * k), Color(1, 1, 1, 1.0 - k))
			return
		var trail: Array[Vector2] = gem[&"trail"]
		for i: int in trail.size():
			var a: float = 0.45 * (1.0 - float(i + 1) / (trail.size() + 1))
			draw_circle(to_local(trail[i]), size * (0.7 - 0.12 * i), Color(_color, a))
		_draw_diamond(local, size, spin, 1.0)
		return
	var ground: Vector2 = gem[&"ground"]
	var z: float = float(gem[&"z"])
	var alpha: float = 1.0
	if phase == Phase.FADE:
		alpha = 1.0 - clampf(float(gem[&"phase_time"]) / FADE_SECONDS, 0.0, 1.0)
	var shadow_scale: float = clampf(1.0 - z / 160.0, 0.45, 1.0)
	_draw_ellipse(ground + Vector2(0.0, 2.0), Vector2(size, size * 0.4) * shadow_scale, Color(0, 0, 0, 0.3 * alpha))
	var pos: Vector2 = ground - Vector2(0.0, z + size * 0.9)
	if phase == Phase.REST:
		pos.y -= 2.0 * sin(_time * 5.0 + float(gem[&"spin"]))
	_draw_diamond(pos, size, spin, alpha)
	if phase == Phase.REST and fmod(_time + float(gem[&"spin"]), 0.9) < 0.18:
		_draw_star(pos + Vector2(size * 0.4, -size * 0.5), size * 0.6, Color(1, 1, 1, 0.85 * alpha))


func _draw_diamond(center: Vector2, size: float, spin: float, alpha: float) -> void:
	var w: float = size * (0.55 + 0.35 * absf(cos(spin)))
	var pts := PackedVector2Array([
		center + Vector2(0.0, -size), center + Vector2(w, 0.0),
		center + Vector2(0.0, size), center + Vector2(-w, 0.0)])
	draw_circle(center, size * 1.25, Color(_color.lightened(0.3), 0.22 * alpha))
	draw_colored_polygon(pts, Color(_color, alpha))
	var lit := PackedVector2Array([pts[0], pts[1], center, pts[3]])
	draw_colored_polygon(lit, Color(_color.lightened(0.45), alpha))
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, Color(OUTLINE, alpha), 1.6)
	draw_circle(center + Vector2(-w * 0.3, -size * 0.45), size * 0.15, Color(1, 1, 1, 0.9 * alpha))


func _draw_star(center: Vector2, size: float, color: Color) -> void:
	draw_line(center - Vector2(size, 0.0), center + Vector2(size, 0.0), color, 1.6)
	draw_line(center - Vector2(0.0, size), center + Vector2(0.0, size), color, 1.6)


func _draw_ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i: int in 16:
		var a: float = TAU * i / 16.0
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(pts, color)

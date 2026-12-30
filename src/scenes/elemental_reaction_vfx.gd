class_name ElementalReactionVfx
extends Node2D

## Elemental reactions (backlog 2026-12-13): the burst drawn where two
## statuses combined on a monster. Placed by MissionScene on
## elemental_reaction at the monster's world position.
## - Combust (burn + poison): a flash, then an orange fire ring with a toxic
##   green rim swelling out to the splash radius, with flame tongues.
## - Shatter (heavy hit on a chilled monster): a white-blue flash and ice
##   shards flying outward, spinning as they go.
## - Scald (burn on a chilled monster): a hot flash, a pale steam ring out to
##   the splash radius and soft steam puffs billowing up and outward.
## The effect fades out and frees itself after LIFETIME. Reduce Motion: the
## ring and shards stay at a fixed size instead of flying out.
##
## [codeblock]
## var fx := ElementalReactionVfx.new()
## root.add_child(fx)
## fx.position = monster_world_position
## fx.setup(MonsterManager.REACTION_COMBUST)
## [/codeblock]

const LIFETIME: float = 0.5           ## seconds on screen
const SHARD_COUNT: int = 8
const FLAME_COUNT: int = 10
const SHATTER_REACH: float = 58.0     ## world px the ice shards fly
const COMBUST_FIRE: Color = Color(1.0, 0.55, 0.15)
const COMBUST_TOXIC: Color = Color(0.5, 0.9, 0.3)
const SHATTER_ICE: Color = Color(0.62, 0.86, 1.0)
const SCALD_STEAM: Color = Color(0.93, 0.96, 1.0)
const SCALD_HEAT: Color = Color(1.0, 0.72, 0.45)
const PUFF_COUNT: int = 9
const PUFF_RISE: float = 34.0         ## world px the steam puffs float up
const FLASH_COLOR: Color = Color(1.0, 1.0, 0.92)

var _reaction: StringName = &""
var _time: float = 0.0
var _still: bool = false
var _painted: bool = false
## Per-shard / per-flame random angle offsets, fixed at setup.
var _jitter: PackedFloat32Array = PackedFloat32Array()


## Starts the burst. reaction: MonsterManager.REACTION_COMBUST, REACTION_SHATTER or REACTION_SCALD.
func setup(reaction: StringName) -> void:
	_reaction = reaction
	_still = ReduceMotion.enabled()
	z_index = 3
	match reaction:
		MonsterManager.REACTION_SHATTER:
			_painted = PaintedVfx.play(get_parent(), &"Frost_Impact", position, SHATTER_REACH, Color.WHITE, 0.0, z_index) != null
		MonsterManager.REACTION_SCALD:
			_painted = PaintedVfx.play(get_parent(), &"Scald", position,
					PaintedVfx.area_radius(MonsterManager.SCALD_RADIUS_CELLS * MonsterManager.CELL_SIZE), PaintedVfx.AREA_TINT, 0.0, z_index) != null
		_:
			_painted = PaintedVfx.play(get_parent(), &"Combust", position, PaintedVfx.area_radius(combust_radius()), PaintedVfx.AREA_TINT, 0.0, z_index) != null
	var count: int = maxi(maxi(SHARD_COUNT, FLAME_COUNT), PUFF_COUNT)
	_jitter.resize(count)
	for i: int in range(count):
		_jitter[i] = randf_range(-0.25, 0.25)
	queue_redraw()


## The reaction this burst shows.
func get_reaction() -> StringName:
	return _reaction


## Display colour of `reaction` (also used for its name note).
static func color_for(reaction: StringName) -> Color:
	match reaction:
		MonsterManager.REACTION_SHATTER:
			return SHATTER_ICE
		MonsterManager.REACTION_SCALD:
			return SCALD_STEAM
	return COMBUST_FIRE


## World px the Combust ring reaches: the splash radius.
static func combust_radius() -> float:
	return MonsterManager.COMBUST_RADIUS_CELLS * MonsterManager.CELL_SIZE


func _process(delta: float) -> void:
	_time += delta
	if _time >= LIFETIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t: float = clampf(_time / LIFETIME, 0.0, 1.0)
	var grow: float = 0.7 if _still else ease(t, 0.35)
	var fade: float = 1.0 - t * t
	# Shared opening flash.
	if t < 0.3:
		draw_circle(Vector2.ZERO, 22.0 * (1.0 - t), Color(FLASH_COLOR, 0.85 * (1.0 - t / 0.3)))
	if _reaction == MonsterManager.REACTION_SHATTER:
		_draw_shatter(grow, fade, t)
	elif _reaction == MonsterManager.REACTION_SCALD:
		_draw_scald(grow, fade)
	else:
		_draw_combust(grow, fade)


func _draw_combust(grow: float, fade: float) -> void:
	var r: float = combust_radius() * grow
	draw_circle(Vector2.ZERO, r, Color(COMBUST_FIRE, 0.22 * fade))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(COMBUST_TOXIC, 0.8 * fade), 5.0, true)
	draw_arc(Vector2.ZERO, r * 0.82, 0.0, TAU, 40, Color(COMBUST_FIRE, 0.9 * fade), 3.0, true)
	if _painted:
		return
	for i: int in range(FLAME_COUNT):
		var a: float = TAU * float(i) / float(FLAME_COUNT) + _jitter[i]
		var dir := Vector2.from_angle(a)
		var side := dir.orthogonal() * 7.0
		var base: Vector2 = dir * r * 0.55
		var tip: Vector2 = dir * r * (1.05 + absf(_jitter[i]))
		draw_colored_polygon(PackedVector2Array([base + side, tip, base - side]),
				Color(COMBUST_FIRE.lerp(Color(1.0, 0.85, 0.3), 0.4), 0.85 * fade))


func _draw_shatter(grow: float, fade: float, t: float) -> void:
	if _painted:
		return
	draw_arc(Vector2.ZERO, 18.0 + 26.0 * grow, 0.0, TAU, 32, Color(SHATTER_ICE, 0.8 * fade), 4.0, true)
	for i: int in range(SHARD_COUNT):
		var a: float = TAU * float(i) / float(SHARD_COUNT) + _jitter[i]
		var dir := Vector2.from_angle(a)
		var center: Vector2 = dir * SHATTER_REACH * grow
		var spin: float = a + (0.0 if _still else t * 7.0 * signf(_jitter[i] + 0.001))
		var long := Vector2.from_angle(spin) * 13.0
		var wide := Vector2.from_angle(spin).orthogonal() * 5.0
		var shard := PackedVector2Array([center + long, center + wide, center - long, center - wide])
		draw_colored_polygon(shard, Color(SHATTER_ICE, 0.95 * fade))
		draw_polyline(PackedVector2Array([center + long, center + wide, center - long, center - wide, center + long]),
				Color(1.0, 1.0, 1.0, 0.8 * fade), 1.2, true)


func _draw_scald(grow: float, fade: float) -> void:
	var r: float = MonsterManager.SCALD_RADIUS_CELLS * MonsterManager.CELL_SIZE * grow
	draw_circle(Vector2.ZERO, r, Color(SCALD_HEAT, 0.16 * fade))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(SCALD_STEAM, 0.85 * fade), 4.0, true)
	if _painted:
		return
	for i: int in range(PUFF_COUNT):
		var a: float = TAU * float(i) / float(PUFF_COUNT) + _jitter[i]
		var spread: Vector2 = Vector2.from_angle(a) * r * (0.45 + absf(_jitter[i]))
		var rise := Vector2(0.0, -PUFF_RISE * grow * (0.6 + absf(_jitter[i]) * 1.6))
		var puff_r: float = 9.0 + 9.0 * grow + _jitter[i] * 8.0
		var centre: Vector2 = spread + rise
		draw_circle(centre, puff_r, Color(SCALD_STEAM, 0.55 * fade))
		draw_circle(centre + Vector2(-puff_r * 0.3, -puff_r * 0.3), puff_r * 0.5, Color(1.0, 1.0, 1.0, 0.5 * fade))

class_name ShadowBondVisual
extends Node2D

## The strands between monsters a Duskbinder has tied together (boss-blueprints
## spec 2026-12-27): a pool of shadow under each and dark ropes from one to the
## next, along which a light runs out from the one that was hit. It only reads its
## ShadowBond, which MonsterManager keeps. MissionScene places it at the root's
## origin; it frees itself once the bond is broken and has faded.
## Reduce Motion: the ropes hang still, and brighten all at once on a hit.
## Example: fx.setup(bond, _monster_foot_on_screen)

const SHADOW: Color = Color(0.13, 0.09, 0.27)
const ROPE: Color = Color(0.42, 0.34, 0.8)
const LIGHT: Color = Color(0.66, 1.0, 0.9)
const POOL_RADIUS: float = 23.0
const POINTS: int = 14
const SWAY_PX: float = 6.0
const GROW_SECONDS: float = 0.25
const FADE_SECONDS: float = 0.35
const FLASH_SECONDS: float = 0.4

var _bond: ShadowBond = null
## (entity id) -> Vector2, where its feet are on screen; Vector2.INF when gone.
var _foot_source: Callable
## Entity id -> where it was last seen, so the ropes fade in place.
var _feet: Dictionary[int, Vector2] = {}
var _age: float = 0.0
var _fade: float = 1.0
var _seen_echoes: int = 0
var _flash: float = 0.0
var _hit_id: int = -1
var _still: bool = false


func setup(bond: ShadowBond, foot_source: Callable) -> void:
	_bond = bond
	_foot_source = foot_source
	_seen_echoes = bond.echoes
	_still = ReduceMotion.enabled()
	z_index = 1
	_look()


## How strongly the light of the last hit still shows, 0..1.
func flash_left() -> float:
	return _flash


func _process(delta: float) -> void:
	if _bond == null:
		queue_free()
		return
	_age += delta
	_flash = maxf(0.0, _flash - delta / FLASH_SECONDS)
	if _bond.echoes != _seen_echoes:
		_seen_echoes = _bond.echoes
		_flash = 1.0
		_hit_id = _bond.last_hit_id
	if _bond.broken:
		_fade -= delta / FADE_SECONDS
		if _fade <= 0.0:
			queue_free()
			return
	_look()
	queue_redraw()


## Follows the monsters. One that left the bond is forgotten; when the whole bond
## breaks the last picture stays while it fades.
func _look() -> void:
	if _bond.broken:
		return
	for entity_id: int in _feet.keys():
		if entity_id not in _bond.ids:
			_feet.erase(entity_id)
	for entity_id: int in _bond.ids:
		var foot: Vector2 = _foot_source.call(entity_id)
		if foot != Vector2.INF:
			_feet[entity_id] = foot


## Every monster with the nearest one before it, so the ropes make one short web.
func ropes() -> Array[PackedInt32Array]:
	var pairs: Array[PackedInt32Array] = []
	var ids: Array[int] = _feet.keys()
	for i: int in range(1, ids.size()):
		var nearest: int = ids[0]
		for j: int in range(1, i):
			if _feet[ids[i]].distance_to(_feet[ids[j]]) < _feet[ids[i]].distance_to(_feet[nearest]):
				nearest = ids[j]
		pairs.append(PackedInt32Array([nearest, ids[i]]))
	return pairs


func _draw() -> void:
	var grown: float = 1.0 if _still else clampf(_age / GROW_SECONDS, 0.0, 1.0)
	for entity_id: int in _feet:
		draw_set_transform(_feet[entity_id], 0.0, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, POOL_RADIUS * grown, Color(SHADOW, 0.5 * _fade))
		var lit: float = _flash if entity_id != _hit_id else _flash * 0.4
		draw_arc(Vector2.ZERO, POOL_RADIUS * grown, 0.0, TAU, 24, Color(ROPE.lerp(LIGHT, lit), 0.9 * _fade), 2.5 + 1.5 * lit, true)
	draw_set_transform(Vector2.ZERO)
	for pair: PackedInt32Array in ropes():
		_draw_rope(_feet[pair[0]], _feet[pair[1]], grown, pair[1] == _hit_id)


func _draw_rope(from: Vector2, to: Vector2, grown: float, from_far_end: bool) -> void:
	var line := PackedVector2Array()
	var side: Vector2 = (to - from).normalized().orthogonal()
	for i: int in POINTS + 1:
		var t: float = float(i) / POINTS * grown
		var sway: float = 0.0 if _still else sin(t * 9.0 + _age * 5.0) * SWAY_PX * sin(PI * float(i) / POINTS)
		line.append(from.lerp(to, t) + side * sway)
	draw_polyline(line, Color(SHADOW, 0.85 * _fade), 9.0, true)
	draw_polyline(line, Color(ROPE.lerp(LIGHT, _flash if _still else _flash * 0.5), _fade), 3.5, true)
	if _flash > 0.0 and not _still:
		var way: float = _flash if from_far_end else 1.0 - _flash
		var spot: Vector2 = line[roundi(way * POINTS)]
		draw_circle(spot, 8.0, Color(LIGHT, 0.35 * _fade))
		draw_circle(spot, 4.0, Color(LIGHT, _fade))

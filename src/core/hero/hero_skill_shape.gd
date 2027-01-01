class_name HeroSkillShape
extends RefCounted

## Which spots a hero skill strikes (GDD hero.md Rule 12a, 2026-12-23). Pure
## geometry, no state: Hero passes the result to _strike_monsters(). Sizes come
## from the skill's own reach_cells; only the shapes' proportions live here.

## Half the opening angle of a melee swing and of a volley, in radians.
const ARC_HALF_ANGLE: float = deg_to_rad(75.0)
const SPREAD_HALF_ANGLE: float = deg_to_rad(24.0)
## A piercing shot strikes monsters this close to its line, in cells.
const PIERCE_HALF_WIDTH_CELLS: float = 0.6
## How far away a zone may be dropped on a monster (zone_at_target), in cells.
const ZONE_CAST_RANGE_CELLS: float = 6.0

## Deliveries that are refused (no cooldown spent) with nothing to hit.
const NEEDS_TARGET: Array[String] = ["melee_arc", "projectile_pierce", "projectile_spread", "beam", "aoe_zone", "dash"]


## True for skills that hurt monsters; the others only buff.
static func strikes(data: HeroSkillEffectResource) -> bool:
	return data.damage_type != ""


## True when a cast is one shot at one monster, so more shots can go to others.
## The rest already strike everything in their reach.
static func is_aimed(data: HeroSkillEffectResource) -> bool:
	return strikes(data) and (data.zone_at_target or data.delivery in ["projectile_pierce", "beam"])


## How far from the hero a monster may stand to be aimed at, in cells.
static func aim_range_cells(data: HeroSkillEffectResource) -> float:
	return ZONE_CAST_RANGE_CELLS if data.zone_at_target else data.reach_cells


## A test `func(world_pos: Vector2) -> bool` for the area one cast strikes, from
## `origin` towards `aim`; `cell` is the size of a grid cell in world units.
## Example: _strike_monsters(data, id, HeroSkillShape.area(data, hero_pos, target_pos, 64.0))
static func area(data: HeroSkillEffectResource, origin: Vector2, aim: Vector2, cell: float) -> Callable:
	var reach: float = data.reach_cells * cell
	match data.delivery:
		"melee_arc":
			return _cone(origin, aim, reach, ARC_HALF_ANGLE)
		"projectile_spread":
			return _cone(origin, aim, reach, SPREAD_HALF_ANGLE)
		"projectile_pierce":
			var end: Vector2 = origin + origin.direction_to(aim) * reach
			return func(at: Vector2) -> bool:
				return Geometry2D.get_closest_point_to_segment(at, origin, end).distance_to(at) <= PIERCE_HALF_WIDTH_CELLS * cell
	var centre: Vector2 = aim if data.zone_at_target else origin
	return func(at: Vector2) -> bool: return centre.distance_to(at) <= reach


## A monster on top of the origin counts whatever its angle.
static func _cone(origin: Vector2, aim: Vector2, reach: float, half_angle: float) -> Callable:
	var facing: Vector2 = origin.direction_to(aim)
	return func(at: Vector2) -> bool:
		var to: Vector2 = at - origin
		return to.length() <= reach and (to.length() < 1.0 or facing == Vector2.ZERO or absf(facing.angle_to(to)) <= half_angle)

class_name RollingBoulderResource
extends Resource

## Numbers of the rolling boulders map hazard (map-hazards spec 2026-12-25).
## Read by RollingBoulders from assets/data/mission_events/rolling_boulder.tres.
##
## Example:
##   var boulder: RollingBoulderResource = load(RollingBoulders.BOULDER_PATH)
##   var share: float = boulder.damage_share_for_tier(0)

## First wave with boulders (wave 1 is for setting up).
@export var first_wave: int = 2
## Seconds from the wave's start to its first warning.
@export var first_delay: float = 9.0
## Seconds between a boulder breaking up and the next warning.
@export var interval_min: float = 14.0
@export var interval_max: float = 20.0
## Seconds the lane is marked before the boulder starts to roll.
@export var warning_seconds: float = 2.6
## Cells per second along the lane.
@export var speed_cells: float = 4.5
## The boulder hits everything on the ground within this many cells of its centre.
@export var hit_radius_cells: float = 0.7
## Shortest straight stretch of lane it rolls on, and the most it covers.
@export var min_run_cells: int = 3
@export var max_run_cells: int = 8
## Share of max HP an ordinary monster / elite / boss loses.
@export var damage_share_standard: float = 0.35
@export var damage_share_elite: float = 0.15
@export var damage_share_boss: float = 0.03
## Stun and shove back toward the portal. Never on bosses: a free stun would
## break their tower blows and Wrath.
@export var stun_seconds: float = 0.7
@export var knockback_cells: float = 1.0
## Share of the hero's max HP a hit costs (before armour); a dodge roll avoids it.
@export var hero_damage_share: float = 0.18


## Share of max HP a monster of `tier` (MonsterResource.tier) loses.
## Example: damage_share_for_tier(2) == 0.03
func damage_share_for_tier(tier: int) -> float:
	match tier:
		0:
			return damage_share_standard
		1:
			return damage_share_elite
	return damage_share_boss

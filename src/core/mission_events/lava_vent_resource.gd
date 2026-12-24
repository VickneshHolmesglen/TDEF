class_name LavaVentResource
extends Resource

## Numbers of the lava vents map hazard (map-hazards spec 2026-12-25).
## Read by LavaVents from assets/data/mission_events/lava_vent.tres.
##
## Example:
##   var vent: LavaVentResource = load(LavaVents.VENT_PATH)
##   var share: float = vent.burst_share_for_tier(0)

## First wave with eruptions (wave 1 is for setting up).
@export var first_wave: int = 2
## Vents on the map, shared between its lanes, and the least distance between two.
@export var vent_count: int = 4
@export var min_spacing_cells: float = 3.0
## How many of them erupt together.
@export var vents_per_eruption: int = 2
## Seconds from the wave's start to its first warning.
@export var first_delay: float = 8.0
## Seconds between the lava cooling and the next warning.
@export var interval_min: float = 9.0
@export var interval_max: float = 14.0
## Seconds a vent glows before it erupts.
@export var warning_seconds: float = 2.4
## Seconds the lava keeps burning on the ground after an eruption.
@export var pool_seconds: float = 5.0
## The eruption and the lava reach this many cells from the vent's centre.
@export var radius_cells: float = 1.1
## Share of max HP the eruption takes from an ordinary monster / elite / boss.
@export var burst_share_standard: float = 0.25
@export var burst_share_elite: float = 0.12
@export var burst_share_boss: float = 0.03
## Share of max HP the burn takes over burn_seconds, once per monster and eruption.
@export var burn_share_standard: float = 0.16
@export var burn_share_elite: float = 0.08
@export var burn_share_boss: float = 0.02
@export var burn_seconds: float = 4.0
## Share of the hero's max HP (before fire resistance): the eruption, and each
## hero_tick_seconds spent standing in the lava. A dodge roll avoids both.
@export var hero_burst_share: float = 0.16
@export var hero_tick_share: float = 0.03
@export var hero_tick_seconds: float = 0.5


## Share of max HP the eruption takes from a monster of `tier` (2+ = boss).
## Example: vent.burst_share_for_tier(0) == 0.25
func burst_share_for_tier(tier: int) -> float:
	return burst_share_boss if tier >= 2 else (burst_share_elite if tier == 1 else burst_share_standard)


## Share of max HP the burn takes from a monster of `tier` (2+ = boss).
## Example: vent.burn_share_for_tier(1) == 0.08
func burn_share_for_tier(tier: int) -> float:
	return burn_share_boss if tier >= 2 else (burn_share_elite if tier == 1 else burn_share_standard)

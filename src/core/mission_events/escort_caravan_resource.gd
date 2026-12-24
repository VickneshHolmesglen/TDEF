class_name EscortCaravanResource
extends Resource

## Numbers of escort missions (escort-mission spec 2026-12-25).
## Read by EscortCaravan from assets/data/mission_events/escort_caravan.tres.
##
## Example:
##   var numbers: EscortCaravanResource = load(EscortCaravan.NUMBERS_PATH)

## Blows the caravan takes before it is lost.
@export var strength: int = 40
## Where on the lane it starts and ends, as a share of the lane from the gate.
@export_range(0.0, 1.0) var start_share: float = 0.06
@export_range(0.0, 1.0) var end_share: float = 0.7
## Cells per second during a wave, and between waves with nobody about.
@export var speed_cells: float = 0.5
@export var rest_speed_cells: float = 1.5
## Monsters this near strike it, one blow each every `blow_interval_s`.
@export var reach_cells: float = 0.9
@export var blow_interval_s: float = 1.2
@export var blow_standard: int = 1
@export var blow_elite: int = 3
@export var blow_boss: int = 4
## Share of its strength mended when a wave is over.
@export_range(0.0, 1.0) var camp_repair_share: float = 0.2
## Strength one hammer blow of the hero gives back.
@export var hammer_points: int = 1
## Its lantern in night missions, in cells.
@export var lantern_cells: float = 1.5
## Hero XP and material drops of an escort mission, times this.
@export var reward_mult: float = 1.25


## Strength lost to one blow of a monster of `tier` (0 standard, 1 elite, 2 boss).
## Example: numbers.blow_for_tier(1) == 3
func blow_for_tier(tier: int) -> int:
	match tier:
		1: return blow_elite
		2: return blow_boss
	return blow_standard

class_name RubbleResource
extends Resource

## Numbers of the rubble piles (rubble-piles spec 2026-12-25). What building on
## an uncovered foundation costs is in TerrainTuning.old_foundation_cost_mult.
## Read by RubblePiles from assets/data/mission_events/rubble.tres.
##
## Example:
##   var rubble: RubbleResource = load(RubblePiles.RUBBLE_PATH)

## Hammer blows that clear a pile (HeroTuning.repair_blow_s each).
@export var blows: int = 10
## How close the hero must stand to a pile's centre, in cells: close enough to
## touch it.
@export var reach_cells: float = 1.25
## Least distance between two piles, in cells.
@export var spacing_cells: float = 3.5
## The same for the piles that found no room at spacing_cells.
@export var tight_spacing_cells: float = 2.0
## Least distance from every gate and portal, in cells.
@export var gate_margin_cells: float = 2.5
## A cell is worth more the more lane lies within this many cells of it.
@export var lane_reach_cells: float = 2.5

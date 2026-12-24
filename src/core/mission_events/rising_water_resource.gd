class_name RisingWaterResource
extends Resource

## Numbers of the rising water map hazard (map-hazards spec 2026-12-25). What
## wading does to walkers, swimmers and lightning is in TerrainTuning.
## Read by RisingWater from assets/data/mission_events/rising_water.tres.
##
## Example:
##   var water: RisingWaterResource = load(RisingWater.WATER_PATH)

## First wave with a flood (wave 1 is for setting up).
@export var first_wave: int = 2
## Seconds from the wave's start to its first warning.
@export var first_delay: float = 8.0
## Seconds between the water withdrawing and the next warning.
@export var interval_min: float = 12.0
@export var interval_max: float = 17.0
## Seconds the water creeps up to the marked line before the flood counts.
@export var warning_seconds: float = 3.0
## Seconds the flood stands.
@export var flood_seconds: float = 10.0

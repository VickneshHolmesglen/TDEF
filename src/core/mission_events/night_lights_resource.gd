class_name NightLightsResource
extends Resource

## Numbers of night missions (night-missions spec 2026-12-25).
## Read by NightLights from assets/data/mission_events/night_lights.tres.
##
## Example:
##   var numbers: NightLightsResource = load(NightLights.NUMBERS_PATH)

## Light radii in cells (WorldRange circles, like every range in the game).
@export var hero_cells: float = 2.0
@export var tower_cells: float = 1.25
## Support (AURA) towers are the lamps: they carry the biggest light.
@export var support_cells: float = 3.0
@export var gate_cells: float = 1.0
## A burning monster lights itself and whoever walks beside it.
@export var burning_cells: float = 0.75
## Hero XP and material drops of a night mission, times this.
@export var reward_mult: float = 1.2

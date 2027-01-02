class_name CaptiveResource
extends Resource

## Numbers of the captives (captives spec 2027-01-03).
## Read by Captives from assets/data/mission_events/captives.tres.
##
## Example:
##   var numbers: CaptiveResource = load(Captives.NUMBERS_PATH)

## The first wave that brings a captive, and the waves from one to the next. War
## totems take the even waves, so captives come in the odd ones, or in the next wave
## with a monster that takes captives.
@export var first_wave: int = 3
@export var wave_step: int = 2
## The captor's health and walking speed, as multiples of its kind's.
@export var captor_hp_mult: float = 1.6
@export var captor_speed_mult: float = 0.85
## How far behind its captor the captive is dragged, in cells.
@export var rope_cells: float = 0.8
## How fast a freed villager runs to a tower, in cells per second.
@export var run_speed_cells: float = 3.0
## Share of attack speed a villager adds to the tower they man.
@export var crew_haste: float = 0.25

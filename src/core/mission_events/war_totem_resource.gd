class_name WarTotemResource
extends Resource

## Numbers of the war totems (war-totems spec 2027-01-03).
## Read by WarTotems from assets/data/mission_events/war_totem.tres.
##
## Example:
##   var numbers: WarTotemResource = load(WarTotems.NUMBERS_PATH)

## The first wave with a totem, and the waves from one to the next. Dares come
## before the odd waves, so totems take the even ones.
@export var first_wave: int = 4
@export var wave_step: int = 2
## From this wave on, totems come as a bound pair.
@export var pair_from_wave: int = 8
## Seconds into the wave before it breaks out of the ground, and how long it
## rises before its power starts.
@export var delay_s: float = 2.0
@export var rise_s: float = 2.0
## How far its power reaches from its centre, in cells.
@export var reach_cells: float = 2.75
## Share of the lane (by cells, from the portal) beside which it may rise.
@export_range(0.0, 1.0) var lane_from: float = 0.25
@export_range(0.0, 1.0) var lane_to: float = 0.8
## Towers this close draw it: it rises where the defence is thickest.
@export var tower_draw_cells: float = 3.5
## It picks at random among this many best places.
@export var choices: int = 4
## A bound pair stands this far apart, in cells: a short walk, rings just touching.
@export var pair_min_cells: float = 3.5
@export var pair_max_cells: float = 5.5
## Seconds the first of a pair lies fallen before it rises again.
@export var bound_window_s: float = 10.0
## Hammer blows that break it (HeroTuning.repair_blow_s each).
@export var blows: int = 7
## How close the hero must stand to its centre, in cells.
@export var hammer_reach_cells: float = 1.3
## Seconds between two pulses, and how long haste and stone skin last after one.
@export var pulse_s: float = 0.5
@export var linger_s: float = 0.8
## Fury: walking speed of the monsters in reach.
@export var fury_speed_multiplier: float = 1.4
## Mending: share of a monster's health that grows back per second.
@export var mending_share_per_s: float = 0.03
## Stone: share of tower damage that is turned away.
@export var stone_reduction: float = 0.35
## Ember: share of its health the nearest tower in reach loses per second.
@export var ember_share_per_s: float = 0.04
## Frost: share of their attack speed the towers in reach lose.
@export var frost_slow: float = 0.3
## Mire: how many slimelets a monster that falls in reach leaves, and the share of
## its health each one has.
@export var mire_slimelets: int = 2
@export var mire_slimelet_hp_share: float = 0.2
## Gold for breaking one: gold_base + gold_per_wave * wave.
@export var gold_base: int = 8
@export var gold_per_wave: int = 2

class_name EndlessTuning
extends Resource

## Numbers of Endless mode (design/quick-specs/endless-mode-2026-12-24.md).
## Read from assets/data/endless/endless_tuning.tres.
##
## Example:
##   var tuning: EndlessTuning = load(EndlessTuning.PATH)
##   tuning.leak_cost(2)  # what a boss reaching the gate costs

const PATH: String = "res://assets/data/endless/endless_tuning.tres"

## The gate's strength at the start of every mission, Endless or not; the mission is
## lost when it reaches 0.
@export var gate_strength: int = 25
## Gate strength lost per leaked monster, by tier (standard, elite, boss).
@export var leak_costs: Array[int] = [1, 3, 10]
## Swarm members count for less: this many through the gate cost one leak.
@export var swarmlings_per_point: int = 3
## Monster HP factor per wave past the map's own waves, compounding, on top of
## the normal per-wave growth.
@export var hp_growth: float = 1.08
## Extra standard monsters per completed cycle (0.25 = a quarter more each).
@export var count_growth: float = 0.25
## Most a standard entry can be multiplied by.
@export var count_max: float = 2.5
## Spawn gaps shrink by this factor per cycle, down to `delay_min`.
@export var delay_factor: float = 0.9
@export var delay_min: float = 0.5
## Gold and drops (reward scalar) and hero XP per endless wave, so that farming
## endless waves pays about as much as playing the map again.
@export var reward_mult: float = 0.5
@export var xp_mult: float = 0.6
## Every `milestone_waves` waves past the map's own pays `milestone_shards`
## Ascendant Shards, once ever per map and difficulty.
@export var milestone_waves: int = 5
@export var milestone_shards: int = 3


## Gate strength a leaked monster of `tier` costs (unknown tiers cost the least).
## Example: with the shipped numbers leak_cost(1) == 3
func leak_cost(tier: int) -> int:
	return leak_costs[tier] if tier >= 0 and tier < leak_costs.size() else 1


## Extra HP factor for a wave `waves_past` waves past the map's own (0 = none).
## Example: hp_multiplier(0) == 1.0; hp_multiplier(10) is about 2.16
func hp_multiplier(waves_past: int) -> float:
	return pow(hp_growth, float(maxi(0, waves_past)))


## Milestone shards newly earned when the best goes from `best_before` to `best`
## on a map with `own_waves` waves of its own.
## Example: 8 own waves, best 12 -> 18 passes 13 and 18: 6 shards
func shards_between(best_before: int, best: int, own_waves: int) -> int:
	var before: int = maxi(0, best_before - own_waves) / milestone_waves
	var after: int = maxi(0, best - own_waves) / milestone_waves
	return maxi(0, after - before) * milestone_shards

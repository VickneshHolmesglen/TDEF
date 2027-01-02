class_name TwoGatesResource
extends Resource

## Numbers of two-gate missions (two-gates spec 2026-12-26).
## Read by TwoGates from assets/data/mission_events/two_gates.tres.
##
## Example:
##   var numbers: TwoGatesResource = load(TwoGates.NUMBERS_PATH)

## Strength each gate starts with; the mission is lost when either reaches 0.
@export var strength: int = 15
## Strength lost per monster that gets through, by tier (standard, elite, boss).
@export var leak_costs: Array[int] = [1, 3, 10]
## Swarm members count for less: this many through a gate cost one leak (as in EndlessTuning).
@export var swarmlings_per_point: int = 3
## Strength each gate gets back after a wave.
@export var mend_points: int = 2
## One monster in this many goes for the gate that is not marked.
@export_range(2, 10) var stray_every: int = 4
## Most waves in a row that mark the same gate.
@export var max_same_in_a_row: int = 2
## Hero XP and material drops of a two-gate mission, times this.
@export var reward_mult: float = 1.25


## Strength a gate loses to one monster of `tier`.
## Example: numbers.leak_cost(1) == 3
func leak_cost(tier: int) -> int:
	return leak_costs[tier] if tier >= 0 and tier < leak_costs.size() else 1

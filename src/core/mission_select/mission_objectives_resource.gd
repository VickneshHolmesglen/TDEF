class_name MissionObjectivesResource
extends Resource

## Numbers of the bonus objectives (mission-objectives spec 2026-12-26).
## Read from assets/data/mission_objectives/mission_objectives.tres.
##
## Example:
##   var numbers: MissionObjectivesResource = load(MissionObjectives.NUMBERS_PATH)
##   numbers.kind_for(1, 0)  # &"hero_kills": The Gap's first objective
##   numbers.reward_for(2)   # gold on Hard

## The objectives in the order a map goes through them (MissionObjectives kinds).
## Map N of the campaign starts at the Nth.
@export var kinds: Array[StringName] = []
## Target number of each kind: a limit for some, a goal for others.
@export var targets: Dictionary[StringName, int] = {}
## Sanctuary gold for an objective met on Normal, and the extra per difficulty above.
@export var reward_gold: int = 60
@export var reward_gold_per_tier: int = 30


## The objective a map offers after `completed` of its objectives were met.
## Example: kind_for(2, 1) is the third kind.
func kind_for(campaign_order: int, completed: int) -> StringName:
	if kinds.is_empty():
		return &""
	return kinds[(maxi(campaign_order - 1, 0) + maxi(completed, 0)) % kinds.size()]


## Example: target_for(&"few_towers") == 5
func target_for(kind: StringName) -> int:
	return targets.get(kind, 0)


## Sanctuary gold paid on `tier` (1 = Normal).
## Example: reward_for(1) == 60; reward_for(3) == 120
func reward_for(tier: int) -> int:
	return reward_gold + reward_gold_per_tier * (maxi(tier, 1) - 1)

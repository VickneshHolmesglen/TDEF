class_name BossBlueprints
extends RefCounted

## The towers that bosses give up (boss-blueprints spec 2026-12-27). A blueprint
## with TowerBlueprintData.dropped_by can only be built once that boss was beaten,
## in any mission, won or lost. Nothing of its own is saved: BossTrophies knows
## which bosses were beaten, also on saves from before this existed.
##
## Example:
##   if BossBlueprints.is_owned(blueprint, GAchievements, GMissionSelect):
##       add_build_tile(blueprint)


## Whether the player may build this tower.
static func is_owned(blueprint: TowerBlueprintData, achievements: Achievements, mission_select: MissionSelect) -> bool:
	return blueprint.dropped_by == &"" \
			or BossTrophies.new(achievements, mission_select).defeats(blueprint.dropped_by) > 0


## The blueprint this boss holds, or null.
static func held_by(boss: StringName) -> TowerBlueprintData:
	for blueprint: TowerBlueprintData in GGameDataRegistry.get_all_tower_blueprints().values():
		if blueprint.dropped_by == boss and boss != &"":
			return blueprint
	return null


## The tower id a boss gives up if it is beaten now: &"" when it holds none or
## was beaten before. Ask before the defeat is counted.
static func won_by_beating(boss: StringName, achievements: Achievements, mission_select: MissionSelect) -> StringName:
	var blueprint: TowerBlueprintData = held_by(boss)
	if blueprint == null or is_owned(blueprint, achievements, mission_select):
		return &""
	return blueprint.tower_id

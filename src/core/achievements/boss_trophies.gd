class_name BossTrophies
extends RefCounted

## Which bosses have a statue in the Sanctuary's Trophy Court, and of what metal
## (trophy-court spec 2026-12-27). Counts nothing itself: defeats are the
## Achievements' FOE_KILLS tally, and the bosses with their maps come from the
## bounty catalog's WANTED notices, one per map in campaign order.
##
## Example:
##   var trophies := BossTrophies.new(GAchievements, GMissionSelect)
##   trophies.metal(&"goblin_warlord_boss")   # 0 none, 1 bronze, 2 silver, 3 gold
##   for boss: StringName in trophies.fresh():  # won or improved since the last look
##       trophies.mark_shown(boss)

## Defeats a bronze, a silver and a gold statue take.
const MARKS: Array[int] = [1, 3, 8]

var _achievements: Achievements = null
var _mission_select: MissionSelect = null
## Boss id -> the id of its map.
var _maps: Dictionary[StringName, String] = {}


func _init(achievements: Achievements, mission_select: MissionSelect) -> void:
	_achievements = achievements
	_mission_select = mission_select
	var catalog: BountyCatalog = load(BountyBoard.CATALOG_PATH) as BountyCatalog
	for bounty: BountyResource in catalog.bounties:
		if bounty.group == BountyResource.Group.WANTED:
			_maps[bounty.monster_ids[0]] = bounty.from_map


## Every boss, in campaign order.
func bosses() -> Array[StringName]:
	return _maps.keys()


## The boss of a map, &"" when it has none.
func boss_of(mission_id: String) -> StringName:
	for boss: StringName in _maps:
		if _maps[boss] == mission_id:
			return boss
	return &""


## How often this boss was beaten. A map cleared before defeats were counted
## stands for one.
func defeats(boss: StringName) -> int:
	var counted: int = _achievements.get_tally(Achievements.FOE_KILLS, boss)
	if counted > 0 or _achievements.get_tally(Achievements.MAP_WINS, StringName(_maps[boss])) > 0:
		return counted
	return mini(1, _mission_select.get_highest_completed_tier(_maps[boss]))


## The statue's metal: 0 none, 1 bronze, 2 silver, 3 gold. Never less than the
## statue already standing.
func metal(boss: StringName) -> int:
	var beaten: int = defeats(boss)
	var won: int = MARKS.filter(func(mark: int) -> bool: return beaten >= mark).size()
	return maxi(won, shown(boss))


## The metal the player last saw go up in the court.
func shown(boss: StringName) -> int:
	return mini(_achievements.get_tally(Achievements.TROPHY_SHOWN, boss), MARKS.size())


## Bosses whose statue is new or of a better metal than the one last seen.
func fresh() -> Array[StringName]:
	return bosses().filter(func(boss: StringName) -> bool: return metal(boss) > shown(boss))


## The court now shows the boss's present metal.
func mark_shown(boss: StringName) -> void:
	_achievements.note_trophy_shown(boss, metal(boss))


## One line about the plinth.
## Example: "Goblin Warlord · Bronze statue · Defeated: 2 · Silver at 3 · Gave up: Headsman's Axe"
func info(boss: StringName) -> String:
	var standing: int = metal(boss)
	if standing == 0:
		var entry: MissionEntry = GGameDataRegistry.get_mission_entry(_maps[boss])
		var none: String = tr("TROPHY_INFO_NONE") % (entry.display_name if entry != null else _maps[boss])
		return none + " " + tr("TROPHY_INFO_HOLDS_BLUEPRINT") if BossBlueprints.held_by(boss) != null else none
	var monster: MonsterResource = GGameDataRegistry.get_monster_resource(boss)
	var title: String = monster.display_name if monster != null else String(boss)
	var beaten: int = maxi(defeats(boss), MARKS[standing - 1])
	var gift: TowerBlueprintData = BossBlueprints.held_by(boss)
	return _standing_info(standing, title, beaten) \
			+ (tr("TROPHY_INFO_BLUEPRINT") % gift.display_name if gift != null else "")


func _standing_info(standing: int, title: String, beaten: int) -> String:
	if standing == 1:
		return tr("TROPHY_INFO_BRONZE") % [title, beaten, MARKS[1]]
	if standing == 2:
		return tr("TROPHY_INFO_SILVER") % [title, beaten, MARKS[2]]
	return tr("TROPHY_INFO_GOLD") % [title, beaten]

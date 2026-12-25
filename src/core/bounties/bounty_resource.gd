class_name BountyResource
extends Resource

## One bounty the Sanctuary's board can offer (bounty-board spec 2026-12-26).
## All of them live in assets/data/bounties/bounty_catalog.tres.

## What kind of notice it is; the board always shows one of each.
enum Group { HUNT, WANTED, FEAT }

@export var bounty_id: StringName = &""
@export var group: Group = Group.HUNT
## What moves it forward, one of BountyBoard's KILLS, HERO_KILLS, ...
@export var counts: StringName = &"kills"
## KILLS only: the monsters that count.
@export var monster_ids: Array[StringName] = []
@export var target: int = 1
## Offered once this map is open, and `min_tier` can be played on it.
@export var from_map: String = "the_gap"
@export var min_tier: int = 1
@export var gold: int = 50
@export var material_id: StringName = &""
@export var material_quantity: int = 0
## Item whose icon stands for it; bounties on monsters show the first monster.
@export var icon_item_id: StringName = &""


## Load-time validation (registry convention: returns error strings).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if bounty_id == &"":
		errors.append("bounty_id must not be empty")
	if target < 1:
		errors.append("%s: target must be at least 1" % bounty_id)
	if gold < 0 or material_quantity < 0:
		errors.append("%s: rewards must not be negative" % bounty_id)
	if (material_id == &"") != (material_quantity == 0):
		errors.append("%s: material and quantity go together" % bounty_id)
	if counts == BountyBoard.KILLS and monster_ids.is_empty():
		errors.append("%s: a hunt needs monsters" % bounty_id)
	return errors


## The notice's headline, in the player's language.
## Example: "Goblin Raiders", or "Wanted: Goblin Warlord"
func title() -> String:
	if group == Group.WANTED:
		return TranslationServer.translate("BOUNTY_WANTED_TITLE") % _monster_name()
	return TranslationServer.translate("BOUNTY_%s_TITLE" % String(bounty_id).to_upper())


## What it asks for. Example: "Defeat 40 goblins of any kind"
func task() -> String:
	if group == Group.WANTED:
		var entry: MissionEntry = GGameDataRegistry.get_mission_entry(from_map)
		return TranslationServer.translate("BOUNTY_WANTED_TASK") % (entry.display_name if entry != null else from_map)
	var text: String = TranslationServer.translate("BOUNTY_%s_TASK" % String(bounty_id).to_upper())
	return text % target if text.contains("%d") else text


func _monster_name() -> String:
	var monster: MonsterResource = GGameDataRegistry.get_monster_resource(monster_ids[0]) if not monster_ids.is_empty() else null
	return monster.display_name if monster != null else ""

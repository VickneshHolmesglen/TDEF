class_name MapLore
extends RefCounted

## The three story pages of each campaign map (map-lore spec 2026-12-28): what
## opens them, their Encyclopedia ids and their texts. The Encyclopedia keeps
## which are found; every rule here reads Mission Select's own records.
##
## Example:
##   GEncyclopedia.is_discovered(MapLore.CATEGORY, MapLore.page_id("the_gap", MapLore.Page.LOG))

enum Page {
	PLACE,  ## The map itself: any win.
	BOSS,   ## Its boss: a win with every star.
	LOG,    ## The old Wardens' log: a win on Hard or above.
}

const CATEGORY: String = "lore"
const PAGE_NAMES: Array[String] = ["place", "boss", "log"]
const LOG_TIER: int = 2


## The Encyclopedia's entry id of a page. Example: page_id("the_gap", Page.LOG) == "the_gap/log"
static func page_id(mission_id: String, page: Page) -> String:
	return "%s/%s" % [mission_id, PAGE_NAMES[page]]


## Campaign maps in the order they are played.
static func maps() -> Array[MissionEntry]:
	var entries: Array[MissionEntry] = []
	for entry: MissionEntry in GGameDataRegistry.get_all_mission_entries().values():
		if entry.campaign_order > 0:
			entries.append(entry)
	entries.sort_custom(func(a: MissionEntry, b: MissionEntry) -> bool: return a.campaign_order < b.campaign_order)
	return entries


## Whether the player's records have opened this page.
static func is_earned(mission_select: MissionSelect, mission_id: String, page: Page) -> bool:
	match page:
		Page.PLACE:
			return mission_select.get_highest_completed_tier(mission_id) > 0
		Page.LOG:
			return mission_select.get_highest_completed_tier(mission_id) >= LOG_TIER
	for tier: int in range(1, DifficultyRewards.MAX_TIER + 1):
		if mission_select.get_best_stars(mission_id, tier) >= MissionRating.MAX_STARS:
			return true
	return false


## The page's heading. Example: title("the_gap/place") == "The Last Mile"
static func title(entry_id: String) -> String:
	return TranslationServer.translate(_key(entry_id, "TITLE"))


## The page's story.
static func text(entry_id: String) -> String:
	return TranslationServer.translate(_key(entry_id, "TEXT"))


## What the player has to do to find the page.
## Example: how(gap_entry, Page.LOG) == "Win The Gap on Hard to find this page."
static func how(entry: MissionEntry, page: Page) -> String:
	return TranslationServer.translate("LORE_HOW_%s" % PAGE_NAMES[page].to_upper()) % entry.display_name


static func _key(entry_id: String, part: String) -> String:
	return "LORE_%s_%s" % [entry_id.to_upper().replace("/", "_"), part]

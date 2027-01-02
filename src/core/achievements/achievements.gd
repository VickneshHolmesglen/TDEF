class_name Achievements
extends Node

## Lifetime achievements (achievements spec 2026-12-26). Keeps one total per
## stat for the whole save; each AchievementResource wins a bronze, silver and
## gold medal as its total passes three marks. A medal waits in the Castle's
## Hall of Deeds until it is collected for Sanctuary gold.
##
## Autoload GAchievements (save key "achievements"). Some totals are read from
## other systems, so an older save finds the medals for its maps, creatures and
## buildings waiting; kills and other events count from the first mission after.
##
## It also keeps the numbers no medal follows, for the hall's Records tab
## (records spec 2026-12-27), and tallies per tower, monster and map.
##
## Usage:
## [codeblock]
## GAchievements.get_medals(achievement)   # 0 to 3
## GAchievements.collect_all()             # pays every waiting medal, returns the gold
## GAchievements.favourite(Achievements.TOWER_KILLS)   # e.g. &"storm_turret"
## [/codeblock]

## One more was counted for a tower, monster or map. Key subscribers: TowerSkins.
signal tally_counted(tally: StringName, id: StringName)

const CATALOG_PATH: String = "res://assets/data/achievements/achievement_catalog.tres"
## After every system _read_standing() asks (the last is Encyclopedia, 35).
const RESTORE_ORDER: int = 40
const MEDAL_COUNT: int = 3
const MEDAL_KEYS: Array[String] = ["ACHV_MEDAL_BRONZE", "ACHV_MEDAL_SILVER", "ACHV_MEDAL_GOLD"]
const REWARD_SOURCE: StringName = &"achievement"

## Counted as they happen.
const KILLS: StringName = &"kills"
const BOSS_KILLS: StringName = &"boss_kills"
const CAPTAINS: StringName = &"captains"
const REACTIONS: StringName = &"reactions"
const VETERANS: StringName = &"veterans"            ## Towers raised to the highest veterancy rank.
const WAVES: StringName = &"waves"                  ## Waves cleared.
const HERO_KILLS: StringName = &"hero_kills"
const DODGES: StringName = &"dodges"                ## Blows rolled through.
const ULTIMATES: StringName = &"ultimates"
const BIG_BLASTS: StringName = &"big_blasts"        ## Bombs that hit BIG_BLAST_HITS or more.
const WRATHS_BROKEN: StringName = &"wraths_broken"  ## Boss Wraths interrupted.
const SPECIAL_WINS: StringName = &"special_wins"    ## Night, Escort or Two Gates missions won.
const BOUNTIES: StringName = &"bounties"            ## Bounties collected.
const CRAFTED: StringName = &"crafted"              ## Tower parts and hero gear made.
const DARES_WON: StringName = &"dares_won"          ## Wave dares won, great ones included.
const TOTEMS_BROKEN: StringName = &"totems_broken"  ## War totems broken by hammer or bomb; a bound pair is two.
const CAPTIVES_FREED: StringName = &"captives_freed"  ## Villagers whose captor fell before the gate.
## Read from the system that owns them; only the best is kept.
const HERO_LEVEL: StringName = &"hero_level"
const MAPS: StringName = &"maps"                    ## Maps cleared.
const HARD_MAPS: StringName = &"hard_maps"          ## Maps cleared on Hard or above.
const NIGHTMARE_MAPS: StringName = &"nightmare_maps"
const STARS: StringName = &"stars"                  ## On Normal, Hard and Nightmare together.
const ENDLESS_WAVE: StringName = &"endless_wave"
const OBJECTIVES: StringName = &"objectives"        ## Bonus objectives met.
const SPECIES: StringName = &"species"
const KEEP_WORKS: StringName = &"keep_works"        ## Techs and structures of the Keep.
const DISCOVERIES: StringName = &"discoveries"      ## Encyclopedia entries.
## Shown on the Records tab only.
const BATTLE_SECONDS: StringName = &"battle_seconds"  ## From the first wave to the end, pauses left out.
const MISSIONS: StringName = &"missions"            ## Missions that got as far as their first wave.
const WINS: StringName = &"wins"
const GOLD_EARNED: StringName = &"gold_earned"      ## In missions; see GOLD_NOT_EARNED.
const TOWERS_BUILT: StringName = &"towers_built"    ## Placed and still standing when a wave began.
const LEAKS: StringName = &"leaks"                  ## Monsters that got through a gate.
const DARES_FOUGHT: StringName = &"dares_fought"    ## Accepted and still so when the wave began.
const GREAT_DARES_WON: StringName = &"great_dares_won"
const CONSTELLATIONS: StringName = &"constellations"  ## Formed and still whole when a wave began.

## Tallies: one total per tower, monster or map, kept as "<tally>:<id>".
const TOWER_KILLS: StringName = &"tower_kills"      ## By blueprint id.
const TOWER_BUILDS: StringName = &"tower_builds"
const FOE_KILLS: StringName = &"foe_kills"          ## By monster id.
const MAP_MISSIONS: StringName = &"map_missions"    ## By mission id.
const MAP_WINS: StringName = &"map_wins"
## By boss id: the metal of the statue last seen in the Trophy Court (BossTrophies).
const TROPHY_SHOWN: StringName = &"trophy_shown"
## By villager (see _person): how often they were freed, and how many of those they have
## thanked the player for in the town (TownVillagerTouch).
const VILLAGER_FREED: StringName = &"villager_freed"
const VILLAGER_THANKED: StringName = &"villager_thanked"

const STATS: Array[StringName] = [
	KILLS, BOSS_KILLS, CAPTAINS, REACTIONS, VETERANS, WAVES, HERO_KILLS, DODGES, ULTIMATES, BIG_BLASTS,
	WRATHS_BROKEN, SPECIAL_WINS, BOUNTIES, CRAFTED, HERO_LEVEL, MAPS, HARD_MAPS, NIGHTMARE_MAPS, STARS,
	ENDLESS_WAVE, OBJECTIVES, SPECIES, KEEP_WORKS, DISCOVERIES, BATTLE_SECONDS, MISSIONS, WINS, GOLD_EARNED,
	TOWERS_BUILT, LEAKS, DARES_WON, DARES_FOUGHT, GREAT_DARES_WON,
	CONSTELLATIONS, TOTEMS_BROKEN, CAPTIVES_FREED,
]

## Gold the player starts with or gets back rather than earns.
const GOLD_NOT_EARNED: Array[StringName] = [
	ResourceEconomy.SCOUT_GRANT_SOURCE, TowerSystem.SOLD_SOURCE, MonsterManager.THIEF_RECOVERED_SOURCE,
]

const BIG_BLAST_HITS: int = 3
const BOSS_TIER: int = 2
const HARD_TIER: int = 2
const NIGHTMARE_TIER: int = 3
const SPECIAL_MODES: Array[StringName] = [NightLights.MODIFIER_ID, EscortCaravan.MODIFIER_ID, TwoGates.MODIFIER_ID]

## Default to the autoloads; tests inject their own.
var mission_select: MissionSelect = null
var sanctuary_gold: SanctuaryGold = null
var encyclopedia: Encyclopedia = null
var defense_building: DefenseBuilding = null

var _catalog: AchievementCatalog = preload(CATALOG_PATH)
var _totals: Dictionary[StringName, int] = {}
## Medals already paid per achievement id.
var _collected: Dictionary[StringName, int] = {}
var _special_run: bool = false
var _mission_id: String = ""
## Blueprint id of every tower placed this mission; a sold one can still win a
## kill with its last shot.
var _tower_blueprints: Dictionary[int, StringName] = {}
## Placed since the last wave began: a full refund can still take them back.
var _new_towers: Array[int] = []
## Constellations of this mission by pattern id, true once counted.
var _constellations: Dictionary[String, bool] = {}
## Seconds of battle not yet added to the total; only runs in a mission.
var _clock: float = 0.0


func _ready() -> void:
	if mission_select == null:
		mission_select = GMissionSelect
	if sanctuary_gold == null:
		sanctuary_gold = GSanctuaryGold
	if encyclopedia == null:
		encyclopedia = GEncyclopedia
	if defense_building == null:
		defense_building = GDefenseBuilding
	for achievement: AchievementResource in _catalog.achievements:
		for error: String in achievement.validate():
			push_error("[Achievements] %s" % error)
	GSavePersistence.register(self, RESTORE_ORDER)
	_connect_events()
	set_process(false)


func _exit_tree() -> void:
	GSavePersistence.unregister(self)


## The battle clock. The tree pauses it with the game.
func _process(delta: float) -> void:
	_clock += delta
	if _clock >= 1.0:
		var seconds: int = floori(_clock)
		_clock -= seconds
		_count(BATTLE_SECONDS, seconds)


## Godot drops these connections with the node.
func _connect_events() -> void:
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.captain_slain.connect(func(_id: int, _name: StringName) -> void: _count(CAPTAINS))
	GEventBus.elemental_reaction.connect(func(_kind: StringName, _at: Vector2, _id: int) -> void: _count(REACTIONS))
	GEventBus.tower_ranked_up.connect(_on_tower_ranked_up)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.wave_dare_changed.connect(_on_wave_dare_changed)
	GEventBus.tower_placed.connect(_on_tower_placed)
	GEventBus.tower_removed.connect(_on_tower_removed)
	GEventBus.constellation_activated.connect(_on_constellation_activated)
	GEventBus.constellation_deactivated.connect(_on_constellation_deactivated)
	GEventBus.monster_breached.connect(func(_id: int, _monster: StringName, _tier: int) -> void: _count(LEAKS))
	GEventBus.resources_changed.connect(_on_resources_changed)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.scene_transition_started.connect(func(_target: String, _mission: String) -> void: set_process(false))
	GEventBus.hero_dodged_blow.connect(func(_id: int) -> void: _count(DODGES))
	GEventBus.hero_ultimate_unleashed.connect(func(_id: StringName, _at: Vector2, _radius: float) -> void: _count(ULTIMATES))
	GEventBus.hero_bomb_exploded.connect(_on_hero_bomb_exploded)
	GEventBus.boss_wrath_ended.connect(_on_boss_wrath_ended)
	GEventBus.war_totem_ended.connect(_on_war_totem_ended)
	GEventBus.captive_freed.connect(_on_captive_freed)
	GEventBus.hero_xp_progress_changed.connect(func(level: int, _xp: int, _needed: int) -> void: _raise(HERO_LEVEL, level))
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.mission_completion_recorded.connect(_on_mission_completion_recorded)
	GEventBus.mission_objective_paid.connect(func(_gold: int) -> void: _read_standing())
	GEventBus.bounty_collected.connect(func(_id: StringName) -> void: _count(BOUNTIES))
	GEventBus.component_crafted.connect(func(_id: String, _type: String, _tier: int) -> void: _count(CRAFTED))
	GEventBus.hero_equipment_crafted.connect(func(_id: String, _type: String, _tier: int) -> void: _count(CRAFTED))
	GEventBus.encyclopedia_entry_added.connect(func(_category: String, _id: String) -> void: _read_standing())
	GEventBus.sanctuary_structure_built.connect(func(_id: String, _type: String) -> void: _read_standing())
	GEventBus.sanctuary_state_restored.connect(func(_slot: int) -> void: _read_standing(false))


func get_catalog() -> AchievementCatalog:
	return _catalog


## The lifetime total of a stat (a constant above).
func get_total(stat: StringName) -> int:
	return _totals.get(stat, 0)


## The lifetime tally of one tower, monster or map.
## Example: get_tally(FOE_KILLS, &"goblin_runner")
func get_tally(tally: StringName, id: StringName) -> int:
	return get_total(_tally_key(tally, id))


## The Trophy Court now shows this boss in `metal` (1 bronze to 3 gold).
func note_trophy_shown(boss: StringName, metal: int) -> void:
	_raise(_tally_key(TROPHY_SHOWN, boss), metal)


## True while this villager was freed and has not thanked the player for it yet.
## Example: owes_thanks(&"villager_smith")
func owes_thanks(villager: StringName) -> bool:
	return get_tally(VILLAGER_FREED, _person(villager)) > get_tally(VILLAGER_THANKED, _person(villager))


## The villager has said thank you, for every time they were freed so far.
func note_thanked(villager: StringName) -> void:
	_raise(_tally_key(VILLAGER_THANKED, _person(villager)), get_tally(VILLAGER_FREED, _person(villager)))


## The id with the highest tally, or &"" when nothing was counted. `exists` can
## skip ids that no longer mean anything (a tower the player took apart). A tie
## goes to the one counted first.
func favourite(tally: StringName, exists: Callable = Callable()) -> StringName:
	var prefix: String = "%s:" % tally
	var best: StringName = &""
	var best_count: int = 0
	for key: StringName in _totals:
		if _totals[key] <= best_count or not key.begins_with(prefix):
			continue
		var id := StringName(key.trim_prefix(prefix))
		if exists.is_valid() and not exists.call(id):
			continue
		best = id
		best_count = _totals[key]
	return best


## Medals won so far, 0 to 3. Never below what was already paid, should a
## rebalance raise a mark.
func get_medals(achievement: AchievementResource) -> int:
	return maxi(achievement.medals_for(get_total(achievement.counts)), get_collected(achievement))


## Medals already paid.
func get_collected(achievement: AchievementResource) -> int:
	return _collected.get(achievement.achievement_id, 0)


## All medals won, or those of one tab.
func medal_count(category: int = -1) -> int:
	return _sum(get_medals, category)


## How many won medals wait to be collected, in all or in one tab.
func waiting_count(category: int = -1) -> int:
	return _sum(func(achievement: AchievementResource) -> int: return get_medals(achievement) - get_collected(achievement), category)


## The gold the waiting medals pay.
func waiting_gold() -> int:
	return _sum(func(achievement: AchievementResource) -> int:
			var gold: int = 0
			for medal: int in range(get_collected(achievement), get_medals(achievement)):
				gold += _catalog.medal_gold[medal]
			return gold)


## Pays every waiting medal and returns the gold; 0 when none waits.
func collect_all() -> int:
	var gold: int = waiting_gold()
	if gold == 0:
		return 0
	for achievement: AchievementResource in _catalog.achievements:
		_collected[achievement.achievement_id] = get_medals(achievement)
	sanctuary_gold.add(gold, REWARD_SOURCE)
	GEventBus.achievements_collected.emit(gold)
	return gold


## The line for a medal just won. Example: "Silver medal: Giant Killer"
func medal_line(achievement_id: StringName, medal: int) -> String:
	return tr("ACHV_MEDAL_LINE") % [tr(MEDAL_KEYS[medal]), _catalog.find(achievement_id).title()]


func _sum(of: Callable, category: int = -1) -> int:
	var total: int = 0
	for achievement: AchievementResource in _catalog.achievements:
		if category < 0 or achievement.category == category:
			total += of.call(achievement)
	return total


func _count(stat: StringName, amount: int = 1) -> void:
	_set_total(stat, get_total(stat) + amount)


func _count_tally(tally: StringName, id: StringName) -> void:
	if id != &"":
		_count(_tally_key(tally, id))
		tally_counted.emit(tally, id)


## The two farmers, and the two goodwives, speak for each other: the second one of each
## only lives in a grown town.
static func _person(villager: StringName) -> StringName:
	return StringName(String(villager).trim_suffix("_b"))


static func _tally_key(tally: StringName, id: StringName) -> StringName:
	return StringName("%s:%s" % [tally, id])


## Keeps the best value seen: selling or losing something takes no medal back.
func _raise(stat: StringName, value: int, announce: bool = true) -> void:
	if value > get_total(stat):
		_set_total(stat, value, announce)


func _set_total(stat: StringName, value: int, announce: bool = true) -> void:
	var before: int = get_total(stat)
	_totals[stat] = value
	if not announce:
		return
	for achievement: AchievementResource in _catalog.achievements:
		if achievement.counts == stat:
			for medal: int in range(maxi(achievement.medals_for(before), get_collected(achievement)), achievement.medals_for(value)):
				GEventBus.achievement_medal_won.emit(achievement.achievement_id, medal)


## Reads the totals other systems own. Quiet after a load: an older save may
## win a dozen medals at once, and the Castle's badge says so.
func _read_standing(announce: bool = true) -> void:
	var maps: int = 0
	var hard_maps: int = 0
	var nightmare_maps: int = 0
	var stars: int = 0
	var endless: int = 0
	var objectives: int = 0
	for mission_id: String in GGameDataRegistry.get_all_mission_entries():
		var highest: int = mission_select.get_highest_completed_tier(mission_id)
		maps += int(highest >= 1)
		hard_maps += int(highest >= HARD_TIER)
		nightmare_maps += int(highest >= NIGHTMARE_TIER)
		objectives += mission_select.get_objectives_met(mission_id)
		for tier: int in range(1, DifficultyRewards.MAX_TIER + 1):
			endless = maxi(endless, mission_select.get_endless_best(mission_id, tier))
			if tier <= NIGHTMARE_TIER:
				stars += mission_select.get_best_stars(mission_id, tier)
	_raise(MAPS, maps, announce)
	_raise(HARD_MAPS, hard_maps, announce)
	_raise(NIGHTMARE_MAPS, nightmare_maps, announce)
	_raise(STARS, stars, announce)
	_raise(ENDLESS_WAVE, endless, announce)
	_raise(OBJECTIVES, objectives, announce)
	_raise(SPECIES, encyclopedia.get_category_count("creature"), announce)
	# Map stories come from wins, which have achievements of their own.
	_raise(DISCOVERIES, encyclopedia.get_entries().size() - encyclopedia.get_category_count(MapLore.CATEGORY), announce)
	var works: int = 0
	for tech_id: StringName in GGameDataRegistry.get_all_tech_nodes():
		works += int(defense_building.is_tech_unlocked(tech_id))
	for structure_id: StringName in GGameDataRegistry.get_all_structures():
		works += int(defense_building.is_structure_built(structure_id))
	_raise(KEEP_WORKS, works, announce)


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	if payload.kill_source == "wave_end":
		return  # swept away, not killed
	_count(KILLS)
	var won_blueprint: StringName = &""
	if payload.tier == BOSS_TIER:
		_count(BOSS_KILLS)
		won_blueprint = BossBlueprints.won_by_beating(payload.monster_id, self, mission_select)
	if payload.kill_source == "hero":
		_count(HERO_KILLS)
	_count_tally(FOE_KILLS, payload.monster_id)
	_count_tally(TOWER_KILLS, _tower_blueprints.get(payload.killer_tower_id, &""))
	if won_blueprint != &"":
		GEventBus.boss_blueprint_won.emit(won_blueprint)


## More than a handful of deaths in one frame come only this way.
func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_on_monster_died(payload)


func _on_tower_ranked_up(_tower_id: int, rank: int) -> void:
	if rank == TowerSystem.VETERANCY_KILL_THRESHOLDS.size():
		_count(VETERANS)


func _on_tower_placed(payload: TowerPlacedEvent) -> void:
	_tower_blueprints[payload.tower_id] = payload.blueprint_id
	_new_towers.append(payload.tower_id)


func _on_tower_removed(tower_id: int, _cell: Vector2i, _archetype: String, _tag: String) -> void:
	_new_towers.erase(tower_id)


func _on_constellation_activated(pattern_id: String, _cell: Vector2i, _type: String, _value: float) -> void:
	if not _constellations.has(pattern_id):
		_constellations[pattern_id] = false


## One that was counted stays known, so that building it again counts nothing.
func _on_constellation_deactivated(pattern_id: String, _reason: String) -> void:
	if not _constellations.get(pattern_id, true):
		_constellations.erase(pattern_id)


func _on_wave_started(wave: int, _total_waves: int, _difficulty: float) -> void:
	set_process(true)
	if wave == 1:
		_count(MISSIONS)
		_count_tally(MAP_MISSIONS, StringName(_mission_id))
	for tower_id: int in _new_towers:
		_count(TOWERS_BUILT)
		_count_tally(TOWER_BUILDS, _tower_blueprints[tower_id])
	_new_towers.clear()
	for pattern_id: String in _constellations:
		if not _constellations[pattern_id]:
			_constellations[pattern_id] = true
			_count(CONSTELLATIONS)


func _on_resources_changed(gold: int, source: StringName) -> void:
	if gold > 0 and not GOLD_NOT_EARNED.has(source):
		_count(GOLD_EARNED, gold)


func _on_mission_phase_changed(_previous: String, phase: String, _timestamp: float) -> void:
	if phase == "MISSION_COMPLETE" or phase == "DEFEAT":
		set_process(false)


## A wave that ended because the boss got through is not cleared.
func _on_wave_completed(_wave: int, _remaining: int, was_boss_breached: bool) -> void:
	if not was_boss_breached:
		_count(WAVES)
	_read_standing()  # a new Endless best


func _on_wave_dare_changed(dare_id: StringName, state: WaveDares.State) -> void:
	if state == WaveDares.State.RUNNING:
		_count(DARES_FOUGHT)
	elif state == WaveDares.State.WON:
		_count(DARES_WON)
		if WaveDares.is_great(dare_id):
			_count(GREAT_DARES_WON)


func _on_hero_bomb_exploded(_at: Vector2, _radius: float, hits: int) -> void:
	if hits >= BIG_BLAST_HITS:
		_count(BIG_BLASTS)


func _on_boss_wrath_ended(_entity_id: int, broken: bool) -> void:
	if broken:
		_count(WRATHS_BROKEN)


func _on_war_totem_ended(_at: Vector2, broken: bool, _gold: int) -> void:
	if broken:
		_count(TOTEMS_BROKEN)


func _on_captive_freed(_at: Vector2, villager: StringName) -> void:
	_count(CAPTIVES_FREED)
	_count_tally(VILLAGER_FREED, _person(villager))


func _on_mission_launched(mission_id: String, modifiers: PackedStringArray, _tier: int) -> void:
	_mission_id = mission_id
	_forget_mission()
	_special_run = SPECIAL_MODES.any(func(mode: StringName) -> bool: return modifiers.has(mode))


func _on_mission_completion_recorded(mission_id: String, _tier: int) -> void:
	_count(WINS)
	_count_tally(MAP_WINS, StringName(mission_id))
	if _special_run:
		_count(SPECIAL_WINS)
	_read_standing()


func get_save_key() -> String:
	return "achievements"


## Totals and paid medals only: marks and rewards stay with the catalog.
func get_save_data() -> Dictionary:
	return {"totals": _to_plain(_totals), "collected": _to_plain(_collected)}


## False on malformed data so SavePersistence falls back to
## reset_to_defaults().
func restore_save_data(data: Dictionary) -> bool:
	for key: String in ["totals", "collected"]:
		if not (data.get(key) is Dictionary):
			return false
		for id: Variant in data[key]:
			if not (id is String) or not (data[key][id] is int) or data[key][id] < 0:
				return false
	reset_to_defaults()
	for id: String in data["totals"]:
		_totals[StringName(id)] = data["totals"][id]
	for id: String in data["collected"]:
		_collected[StringName(id)] = mini(data["collected"][id], MEDAL_COUNT)
	return true


func reset_to_defaults() -> void:
	_totals.clear()
	_collected.clear()
	_special_run = false
	_forget_mission()


## Tower ids start again with every mission.
func _forget_mission() -> void:
	set_process(false)
	_clock = 0.0
	_tower_blueprints.clear()
	_new_towers.clear()
	_constellations.clear()


func _to_plain(from: Dictionary[StringName, int]) -> Dictionary:
	var plain: Dictionary = {}
	for id: StringName in from:
		plain[String(id)] = from[id]
	return plain

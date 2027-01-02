class_name BountyBoard
extends Node

## The Sanctuary's bounty board (bounty-board spec 2026-12-26): three open
## bounties, one of each BountyResource.Group. They fill up by playing any
## mission, won or lost; a finished one is collected at the board and another of
## its group takes the place. One unfinished bounty may be swapped after each
## mission.
##
## Autoload GBountyBoard: progress runs across missions and saves (key
## "bounty_board"). A save from before the board gets three fresh bounties.
##
## Usage:
## [codeblock]
## var bounty: BountyResource = GBountyBoard.get_bounty(0)
## if GBountyBoard.is_done(0) and GBountyBoard.collect(0): ...  # paid, replaced
## [/codeblock]

const CATALOG_PATH: String = "res://assets/data/bounties/bounty_catalog.tres"
## After Mission Select (11), whose open maps decide what may be offered.
const RESTORE_ORDER: int = 39
const SLOT_COUNT: int = 3
const REWARD_SOURCE: StringName = &"bounty"

## What a bounty can count (BountyResource.counts).
const KILLS: StringName = &"kills"              ## Listed monsters killed by anyone.
const HERO_KILLS: StringName = &"hero_kills"    ## Monsters killed by the hero.
const CAPTAINS: StringName = &"captains"        ## Captains slain.
const REACTIONS: StringName = &"reactions"      ## Elemental reactions set off.
const EARLY_CALLS: StringName = &"early_calls"  ## Waves called early.
const CACHES: StringName = &"caches"            ## Supply caches picked up.
const TOTEMS: StringName = &"totems"            ## War totems broken.
const CAPTIVES: StringName = &"captives"        ## Captives freed from their captors.
const WINS: StringName = &"wins"                ## Missions won.
const HARD_WINS: StringName = &"hard_wins"      ## Missions won on Hard or above.
const PERFECT_WINS: StringName = &"perfect_wins"  ## Missions won with three stars.

const PERFECT_STARS: int = 3

## Default to the autoloads; tests inject their own.
var mission_select: MissionSelect = null
var sanctuary_gold: SanctuaryGold = null
var inventory: Inventory = null

var _catalog: BountyCatalog = preload(CATALOG_PATH)
## The open bounty and its progress per slot; a slot's index is its Group.
var _open: Array[BountyResource] = [null, null, null]
var _progress: Array[int] = [0, 0, 0]
var _swap_ready: bool = true
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if mission_select == null:
		mission_select = GMissionSelect
	if sanctuary_gold == null:
		sanctuary_gold = GSanctuaryGold
	if inventory == null:
		inventory = GInventory
	for bounty: BountyResource in _catalog.bounties:
		for error: String in bounty.validate():
			push_error("[BountyBoard] %s" % error)
	reset_to_defaults()
	GSavePersistence.register(self, RESTORE_ORDER)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.captain_slain.connect(_on_captain_slain)
	GEventBus.elemental_reaction.connect(_on_elemental_reaction)
	GEventBus.wave_called_early.connect(_on_wave_called_early)
	GEventBus.supply_cache_collected.connect(_on_supply_cache_collected)
	GEventBus.war_totem_ended.connect(_on_war_totem_ended)
	GEventBus.captive_freed.connect(_on_captive_freed)
	GEventBus.mission_completion_recorded.connect(_on_mission_completion_recorded)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GSavePersistence.unregister(self)
	GEventBus.monster_died.disconnect(_on_monster_died)
	GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)
	GEventBus.captain_slain.disconnect(_on_captain_slain)
	GEventBus.elemental_reaction.disconnect(_on_elemental_reaction)
	GEventBus.wave_called_early.disconnect(_on_wave_called_early)
	GEventBus.supply_cache_collected.disconnect(_on_supply_cache_collected)
	GEventBus.war_totem_ended.disconnect(_on_war_totem_ended)
	GEventBus.captive_freed.disconnect(_on_captive_freed)
	GEventBus.mission_completion_recorded.disconnect(_on_mission_completion_recorded)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


func get_bounty(slot: int) -> BountyResource:
	return _open[slot]


## The headline of any bounty. Example: title_of(&"rift_pack") == "The Rift Pack"
func title_of(bounty_id: StringName) -> String:
	return _catalog.find(bounty_id).title()


func get_progress(slot: int) -> int:
	return _progress[slot]


## True when the bounty in `slot` is finished and waits to be collected.
func is_done(slot: int) -> bool:
	return _progress[slot] >= _open[slot].target


## How many finished bounties wait at the board.
func done_count() -> int:
	return range(SLOT_COUNT).filter(is_done).size()


## True while the swap earned by the last mission is unspent.
func is_swap_ready() -> bool:
	return _swap_ready


## True when the bag has room for the material `slot` pays.
func has_room_for_reward(slot: int) -> bool:
	var bounty: BountyResource = _open[slot]
	return bounty.material_quantity == 0 or inventory.stackable_room(
			GGameDataRegistry.get_item_definition(bounty.material_id)) >= bounty.material_quantity


## One line per open bounty, for lists. Example: "Goblin Raiders: Defeat 40
## goblins of any kind (12 / 40)"
func summary_lines() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for slot: int in SLOT_COUNT:
		var state: String = tr("BOUNTY_DONE") if is_done(slot) else tr("BOUNTY_PROGRESS") % [_progress[slot], _open[slot].target]
		lines.append("%s: %s (%s)" % [_open[slot].title(), _open[slot].task(), state])
	return lines


## Pays the finished bounty in `slot` and pins up another of its group. False,
## with nothing paid, while it is unfinished or the bag has no room.
func collect(slot: int) -> bool:
	if not is_done(slot) or not has_room_for_reward(slot):
		return false
	var bounty: BountyResource = _open[slot]
	_draw(slot)
	sanctuary_gold.add(bounty.gold, REWARD_SOURCE)
	if bounty.material_quantity > 0:
		inventory.add_stackable(GGameDataRegistry.get_item_definition(bounty.material_id), bounty.material_quantity)
	GEventBus.bounty_collected.emit(bounty.bounty_id)
	return true


## Swaps the unfinished bounty in `slot` for another of its group, dropping its
## progress. Once per mission played; false when that is spent, or when the
## group has nothing else to offer yet.
func swap(slot: int) -> bool:
	if not _swap_ready or is_done(slot) or not can_offer_another(slot):
		return false
	_swap_ready = false
	_draw(slot)
	return true


## True when the group of `slot` has another bounty the player could be offered.
func can_offer_another(slot: int) -> bool:
	return candidates(slot as BountyResource.Group).any(func(bounty: BountyResource) -> bool: return bounty != _open[slot])


## The bounties of a group whose map (and difficulty) the player can play.
func candidates(group: BountyResource.Group) -> Array[BountyResource]:
	return _catalog.bounties.filter(func(bounty: BountyResource) -> bool:
			return bounty.group == group and mission_select.is_tier_unlocked(bounty.from_map, bounty.min_tier))


## Pins a random bounty in `slot`, not the one that just hung there unless the
## group has no other.
func _draw(slot: int) -> void:
	var pool: Array[BountyResource] = candidates(slot as BountyResource.Group)
	if pool.size() > 1:
		pool.erase(_open[slot])
	_open[slot] = pool[_rng.randi_range(0, pool.size() - 1)]
	_progress[slot] = 0


## Moves every open bounty counting `counts` one step on.
func _count(counts: StringName, monster_id: StringName = &"") -> void:
	for slot: int in SLOT_COUNT:
		var bounty: BountyResource = _open[slot]
		if bounty.counts != counts or is_done(slot):
			continue
		if counts == KILLS and not bounty.monster_ids.has(monster_id):
			continue
		_progress[slot] += 1
		if is_done(slot):
			GEventBus.bounty_completed.emit(bounty.bounty_id)


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	if payload.kill_source == "wave_end":
		return  # swept away, not killed
	_count(KILLS, payload.monster_id)
	if payload.kill_source == "hero":
		_count(HERO_KILLS)


## More than a handful of deaths in one frame come only this way.
func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_on_monster_died(payload)


func _on_captain_slain(_entity_id: int, _name_key: StringName) -> void:
	_count(CAPTAINS)


func _on_elemental_reaction(_reaction: StringName, _position: Vector2, _entity_id: int) -> void:
	_count(REACTIONS)


func _on_wave_called_early(_wave: int, _seconds_skipped: float, _scalar: float) -> void:
	_count(EARLY_CALLS)


func _on_supply_cache_collected(_cache_id: int, _position: Vector2, _gold: int, _heal: int) -> void:
	_count(CACHES)


func _on_war_totem_ended(_at: Vector2, broken: bool, _gold: int) -> void:
	if broken:
		_count(TOTEMS)


func _on_captive_freed(_at: Vector2, _villager: StringName) -> void:
	_count(CAPTIVES)


func _on_mission_completion_recorded(_mission_id: String, tier: int) -> void:
	_count(WINS)
	if tier >= 2:
		_count(HARD_WINS)
	if mission_select.get_last_stars() >= PERFECT_STARS:
		_count(PERFECT_WINS)


func _on_mission_phase_changed(_previous: String, new_phase: String, _timestamp: float) -> void:
	if new_phase == "MISSION_COMPLETE" or new_phase == "DEFEAT":
		_swap_ready = true


func get_save_key() -> String:
	return "bounty_board"


## Only ids and progress: targets and rewards stay with the catalog, so
## rebalancing reaches bounties that already hang on the board.
func get_save_data() -> Dictionary:
	var slots: Array[Dictionary] = []
	for slot: int in SLOT_COUNT:
		slots.append({"id": String(_open[slot].bounty_id), "progress": _progress[slot]})
	return {"slots": slots, "swap_ready": _swap_ready}


## False on malformed data so SavePersistence falls back to
## reset_to_defaults(). A bounty that no longer exists is replaced.
func restore_save_data(data: Dictionary) -> bool:
	var slots: Variant = data.get("slots")
	var swap_ready: Variant = data.get("swap_ready")
	if not (slots is Array) or (slots as Array).size() != SLOT_COUNT or not (swap_ready is bool):
		return false
	for raw: Variant in slots as Array:
		if not (raw is Dictionary) or not (raw.get("id") is String) or not (raw.get("progress") is int):
			return false
	for slot: int in SLOT_COUNT:
		var bounty: BountyResource = _catalog.find(StringName(slots[slot]["id"]))
		if bounty == null or bounty.group != slot:
			_draw(slot)
			continue
		_open[slot] = bounty
		_progress[slot] = clampi(slots[slot]["progress"], 0, bounty.target)
	_swap_ready = swap_ready
	return true


## Three fresh bounties.
func reset_to_defaults() -> void:
	_swap_ready = true
	for slot: int in SLOT_COUNT:
		_draw(slot)

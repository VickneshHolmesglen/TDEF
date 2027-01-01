class_name MissionBoons
extends Node

## Between-wave boons (design/quick-specs/wave-boons-2026-12-07.md): after
## every wave but the last, the player picks 1 of 3 boons that last for the
## rest of the mission. Offers queue up if the player doesn't pick right away
## (nothing is lost); they are dropped when the mission ends.
##
## Mission-scoped: MissionScene creates one in _ready() and hands it to
## TowerSystem (tower damage/speed/range/crit) and is handed the Hero (hero
## boons go on as one effect modifier under HERO_MODIFIER_KEY). Joins GROUP_NAME so the HUD's
## BoonPickPanel can find it (same pattern as GameSpeed). Gold boons pay
## through resources_changed, the single gold write path (ADR-0018).
## Nothing is saved: boons are mission-runtime state, reset on mission_launched.
##
## Usage:
## Each offered card has a rarity that scales that pick (BoonCatalog), and
## the player gets FREE_REROLLS rerolls of the open offer per mission.
##
## [codeblock]
## var boons := MissionBoons.find(get_tree())
## boons.reroll()  # once per mission
## boons.pick(0)  # take the first boon of the open offer
## var mult: float = boons.damage_mult()
## [/codeblock]

const GROUP_NAME: StringName = &"mission_boons"
const OFFER_SIZE: int = 3
const END_PHASES: Array[String] = ["MISSION_COMPLETE", "DEFEAT", "SANCTUARY"]
const BOUNTY_SOURCE: StringName = &"boon_bounty"
const WAR_CHEST_SOURCE: StringName = &"boon_war_chest"
## kill_source of wave-end force-clears: not a real kill, pays no bounty.
const KILL_SOURCE_WAVE_END: String = "wave_end"
## Hero effect-modifier key the hero boons are folded under.
const HERO_MODIFIER_KEY: StringName = &"mission_boons"
## Free rerolls of the open offer per mission (slice 3); each great dare won adds one.
const FREE_REROLLS: int = 1

## The mission's Hero (hero boons). Injected by MissionScene; null in tests
## that only cover tower boons.
var hero: Hero = null

## boon_id -> stacks taken this mission.
var _stacks: Dictionary[StringName, int] = {}
## boon_id -> summed rarity multipliers of its picks (Common 1, Rare 1.5, Epic 2).
var _power: Dictionary[StringName, float] = {}
## The open offer (empty when nothing to pick).
var _offer: Array[StringName] = []
## Rarity of each card of the open offer (BoonCatalog.COMMON/RARE/EPIC).
var _offer_rarity: Array[int] = []
var _rerolls_left: int = FREE_REROLLS
## Daily Challenge twists (RunTwists) of this launch, and their summed effects:
## they add to the boon totals, and can lower them.
var _twist_ids: Array[StringName] = []
var _twist_totals: Dictionary[StringName, float] = {}
## Offers waiting, the open one included.
var _pending: int = 0
## The lowest rarity of each prize of a won dare among them; prizes open last.
var _prizes: Array[int] = []
## The open offer's lowest rarity; above Common it is such a prize.
var _offer_lowest: int = BoonCatalog.COMMON
var _total_waves: int = 0
var _rng := RandomNumberGenerator.new()


## The mission's MissionBoons, or null outside a mission.
static func find(tree: SceneTree) -> MissionBoons:
	return tree.get_first_node_in_group(GROUP_NAME) as MissionBoons


func _ready() -> void:
	add_to_group(GROUP_NAME)
	_rng.randomize()
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.hero_died.connect(_on_hero_died)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.monster_died.disconnect(_on_monster_died)
	GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)
	GEventBus.hero_died.disconnect(_on_hero_died)


## Seeds the offer roll (tests; a mission seeds randomly in _ready()).
func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## Clears every pick and offer (mission launch / Retry).
func reset() -> void:
	_stacks.clear()
	_power.clear()
	_offer.clear()
	_offer_rarity.clear()
	_rerolls_left = FREE_REROLLS
	_pending = 0
	_prizes.clear()
	_offer_lowest = BoonCatalog.COMMON
	_total_waves = 0
	_apply_hero_boons()
	_emit_offer()


## Queues one offer, as after a cleared wave. Opens it if none is open.
## A prize (WaveDares) has nothing below [param lowest] rarity; an Epic one
## brings a reroll along.
func queue_offer(lowest: int = BoonCatalog.COMMON) -> void:
	_pending += 1
	if lowest > BoonCatalog.COMMON:
		_prizes.append(lowest)
	if lowest == BoonCatalog.EPIC:
		_rerolls_left += 1
	if _offer.is_empty():
		_open_next_offer()
	_emit_offer()


## The open offer's boon ids (a copy; empty when nothing to pick).
func get_offer() -> Array[StringName]:
	return _offer.duplicate()


## Rarities of the open offer's cards, matching get_offer() (a copy).
func get_offer_rarities() -> Array[int]:
	return _offer_rarity.duplicate()


## True while the open offer is the prize of a won dare.
func is_prize_offer() -> bool:
	return _offer_lowest > BoonCatalog.COMMON and not _offer.is_empty()


## Free rerolls left this mission.
func get_rerolls_left() -> int:
	return _rerolls_left


## Re-rolls the open offer (new boons and rarities), spending a free reroll.
## Returns false with no open offer or no rerolls left.
func reroll() -> bool:
	if _offer.is_empty() or _rerolls_left <= 0:
		return false
	_rerolls_left -= 1
	_roll_offer()
	_emit_offer()
	return true


## Boons taken this mission, in the order first taken.
func get_held() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_stacks.keys())
	return out


## The Daily Challenge twists of this mission (a copy; empty in normal runs).
func get_twists() -> Array[StringName]:
	return _twist_ids.duplicate()


## Total value of [param boon_id] this mission (rarity included).
## Example: one Rare Sharpened Steel -> 0.18.
func boon_total(boon_id: StringName) -> float:
	return BoonCatalog.value(boon_id) * _power.get(boon_id, 0.0)


## Adds [param count] stacks of [param boon_id] at [param rarity] (pick() and tests).
func grant(boon_id: StringName, rarity: int = BoonCatalog.COMMON, count: int = 1) -> void:
	_stacks[boon_id] = get_stacks(boon_id) + count
	_power[boon_id] = _power.get(boon_id, 0.0) + BoonCatalog.RARITY_MULT[rarity] * count


## Offers waiting, the open one included.
func get_pending() -> int:
	return _pending


## Stacks of [param boon_id] taken this mission.
func get_stacks(boon_id: StringName) -> int:
	return _stacks.get(boon_id, 0)


## Takes boon [param index] of the open offer. Returns false when there is no
## such choice. Opens the next queued offer, if any.
func pick(index: int) -> bool:
	if index < 0 or index >= _offer.size():
		return false
	var boon_id: StringName = _offer[index]
	var rarity: int = _offer_rarity[index]
	grant(boon_id, rarity)
	_pending -= 1
	if _offer_lowest > BoonCatalog.COMMON:
		_prizes.pop_front()
	_offer.clear()
	_offer_rarity.clear()
	if BoonCatalog.effect(boon_id) == &"gold_now":
		GEventBus.resources_changed.emit(roundi(BoonCatalog.scaled_value(boon_id, rarity)), WAR_CHEST_SOURCE)
	_apply_hero_boons()
	GEventBus.boon_picked.emit(boon_id, _stacks[boon_id])
	if _pending > 0:
		_open_next_offer()
	_emit_offer()
	return true


## Multiplier on every tower hit's damage. Example: 2 x Sharpened Steel -> 1.24.
func damage_mult() -> float:
	return 1.0 + _total(&"tower_damage")


## Damage multiplier for a tower whose weapon has [param element] ("" =
## physical): the global boons plus Honed Edges (physical) or Elemental Surge.
## Example: Sharpened Steel + Honed Edges -> 1.32 for "", 1.12 for "fire".
func tower_damage_mult(element: String) -> float:
	var family: StringName = &"physical_tower_damage" if element == "" else &"elemental_tower_damage"
	return damage_mult() + _total(family)


## Share added to the Hero's physical and magic attack.
func hero_attack_bonus() -> float:
	return _total(&"hero_attack")


## Share added to the Hero's move speed.
func hero_move_speed_bonus() -> float:
	return _total(&"hero_move_speed")


## Multiplier on every tower's attack speed.
func attack_speed_mult() -> float:
	return 1.0 + _total(&"tower_attack_speed")


## Cells added to every tower's attack range.
func range_bonus_cells() -> int:
	return roundi(_total(&"tower_range"))


## Crit chance added to every tower attack.
func crit_bonus() -> float:
	return _total(&"tower_crit")


## Gold paid per monster killed.
func kill_gold() -> int:
	return roundi(_total(&"kill_gold"))


func _total(effect_id: StringName) -> float:
	var sum: float = _twist_totals.get(effect_id, 0.0)
	for boon_id: StringName in _power:
		if BoonCatalog.effect(boon_id) == effect_id:
			sum += boon_total(boon_id)
	return sum


func _open_next_offer() -> void:
	_offer_lowest = _prizes[0] if _prizes.size() >= _pending else BoonCatalog.COMMON
	_roll_offer()


## Rolls OFFER_SIZE distinct boons that aren't at their cap. Fewer remain
## near the end of a long mission; with none left the queue is dropped. A prize
## leaves out the boons that only come as Common, unless nothing else remains.
func _roll_offer() -> void:
	var pool: Array[StringName] = []
	for boon_id: StringName in BoonCatalog.ids():
		if get_stacks(boon_id) < BoonCatalog.max_stacks(boon_id):
			pool.append(boon_id)
	if _offer_lowest > BoonCatalog.COMMON:
		var finer: Array[StringName] = pool.filter(func(id: StringName) -> bool: return not BoonCatalog.effect(id) in BoonCatalog.FIXED_EFFECTS)
		if not finer.is_empty():
			pool = finer
	_offer.clear()
	_offer_rarity.clear()
	while _offer.size() < OFFER_SIZE and not pool.is_empty():
		var boon_id: StringName = pool.pop_at(_rng.randi_range(0, pool.size() - 1))
		_offer.append(boon_id)
		_offer_rarity.append(BoonCatalog.roll_rarity(boon_id, _rng, _offer_lowest))
	if _offer.is_empty():
		_pending = 0
		_prizes.clear()


## Folds the hero boons into one Hero effect modifier (cleared when none).
func _apply_hero_boons() -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var attack: float = hero_attack_bonus()
	var speed: float = hero_move_speed_bonus()
	if attack <= 0.0 and speed <= 0.0:
		hero.clear_effect_modifier(HERO_MODIFIER_KEY)
		return
	hero.set_effect_modifier(HERO_MODIFIER_KEY, {
		&"physical_attack": attack, &"magic_attack": attack, &"move_speed": speed,
	})


## Set effects clear every Hero modifier on death; put the boons back after.
func _on_hero_died() -> void:
	_apply_hero_boons.call_deferred()


func _emit_offer() -> void:
	GEventBus.boon_offer_changed.emit(get_offer(), _pending)


func _on_mission_launched(_mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	var twists: RunTwists = RunTwists.load_default()
	_twist_ids = twists.ids_in(modifiers)
	_twist_totals = twists.totals(modifiers)
	reset()


func _on_wave_started(_wave_number: int, total_waves: int, _wave_difficulty: float) -> void:
	_total_waves = total_waves


## Every wave but the last earns an offer (the last one ends the mission).
func _on_wave_completed(wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	if _total_waves > 0 and wave_number >= _total_waves:
		return
	queue_offer()


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase in END_PHASES and _pending > 0:
		_offer.clear()
		_offer_rarity.clear()
		_pending = 0
		_prizes.clear()
		_emit_offer()


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	var gold: int = kill_gold()
	if gold > 0 and payload.kill_source != KILL_SOURCE_WAVE_END:
		GEventBus.resources_changed.emit(gold, BOUNTY_SOURCE)


func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_on_monster_died(payload)

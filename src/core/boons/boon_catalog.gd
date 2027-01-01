class_name BoonCatalog
extends RefCounted

## Between-wave boons (design/quick-specs/wave-boons-2026-12-07.md): the
## mission-long bonuses the player picks 1 of 3 after each wave. Static table;
## MissionBoons owns the picks, TowerSystem / ResourceEconomy-side hooks read
## the totals through MissionBoons.
##
## Each entry: effect = what it changes, value = per stack, max = stack cap.
## Effects:
##   tower_damage      +value share of every tower hit's damage
##   tower_attack_speed +value share of every tower's attack speed
##   tower_range       +value cells on every tower's attack range
##   tower_crit        +value crit chance on every tower attack
##   kill_gold         +value gold per monster killed
##   gold_now          +value gold once, on pick
##   physical_tower_damage  +value damage share for towers with no element
##   elemental_tower_damage +value damage share for fire/frost/lightning/poison/arcane towers
##   hero_attack       +value share of the Hero's physical and magic attack
##   hero_move_speed   +value share of the Hero's move speed
##
## Rarity (slice 3): each offered card rolls Common / Rare / Epic
## (RARITY_WEIGHTS), which scales that pick's value (RARITY_MULT). Effects in
## FIXED_EFFECTS are whole numbers (range cells, gold per kill) and always
## roll Common. A pick is still one stack toward the cap whatever its rarity.
##
## Usage: BoonCatalog.value(&"sharpened_steel")  # 0.12
##        BoonCatalog.scaled_value(&"sharpened_steel", BoonCatalog.RARE)  # 0.18

const BOONS: Dictionary[StringName, Dictionary] = {
	&"sharpened_steel": {&"effect": &"tower_damage", &"value": 0.12, &"max": 3},
	&"quick_hands": {&"effect": &"tower_attack_speed", &"value": 0.10, &"max": 3},
	&"eagle_eye": {&"effect": &"tower_range", &"value": 1.0, &"max": 1},
	&"keen_sight": {&"effect": &"tower_crit", &"value": 0.05, &"max": 2},
	&"bounty": {&"effect": &"kill_gold", &"value": 1.0, &"max": 2},
	&"war_chest": {&"effect": &"gold_now", &"value": 40.0, &"max": 2},
	&"honed_edges": {&"effect": &"physical_tower_damage", &"value": 0.20, &"max": 2},
	&"elemental_surge": {&"effect": &"elemental_tower_damage", &"value": 0.20, &"max": 2},
	&"heroic_might": {&"effect": &"hero_attack", &"value": 0.15, &"max": 3},
	&"fleet_foot": {&"effect": &"hero_move_speed", &"value": 0.12, &"max": 2},
}

const COMMON: int = 0
const RARE: int = 1
const EPIC: int = 2
## Roll weights per rarity (Common, Rare, Epic), out of 100.
const RARITY_WEIGHTS: Array[int] = [70, 24, 6]
## Value multiplier per rarity.
const RARITY_MULT: Array[float] = [1.0, 1.5, 2.0]
## Effects that never roll above Common (whole-number values).
const FIXED_EFFECTS: Array[StringName] = [&"tower_range", &"kill_gold"]
## Effects whose description value is a flat number, not a percent.
const FLAT_EFFECTS: Array[StringName] = [&"tower_range", &"kill_gold", &"gold_now"]


## Every boon id, in table order.
## Example: BoonCatalog.ids().size() == 10
static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(BOONS.keys())
	return out


## Effect id of [param boon_id] (&"" when unknown).
static func effect(boon_id: StringName) -> StringName:
	return BOONS.get(boon_id, {}).get(&"effect", &"") as StringName


## Per-stack value of [param boon_id] (0.0 when unknown).
static func value(boon_id: StringName) -> float:
	return float(BOONS.get(boon_id, {}).get(&"value", 0.0))


## Stack cap of [param boon_id] (0 when unknown).
static func max_stacks(boon_id: StringName) -> int:
	return int(BOONS.get(boon_id, {}).get(&"max", 0))


## Localization key of the boon's name, e.g. BOON_SHARPENED_STEEL_NAME.
static func name_key(boon_id: StringName) -> String:
	return "BOON_%s_NAME" % String(boon_id).to_upper()


## Localization key of the boon's one-line effect text.
static func desc_key(boon_id: StringName) -> String:
	return "BOON_%s_DESC" % String(boon_id).to_upper()


## Rolls a rarity for one offered card of [param boon_id] with [param rng].
## Nothing below [param lowest] comes up (a dare's prize).
## Example: BoonCatalog.roll_rarity(&"eagle_eye", rng) == BoonCatalog.COMMON
static func roll_rarity(boon_id: StringName, rng: RandomNumberGenerator, lowest: int = COMMON) -> int:
	if effect(boon_id) in FIXED_EFFECTS:
		return COMMON
	var roll: int = rng.randi_range(0, 99)
	for rarity: int in RARITY_WEIGHTS.size():
		roll -= RARITY_WEIGHTS[rarity]
		if roll < 0:
			return maxi(rarity, lowest)
	return lowest


## Value of one pick of [param boon_id] at [param rarity].
## Example: BoonCatalog.scaled_value(&"war_chest", BoonCatalog.EPIC) == 80.0
static func scaled_value(boon_id: StringName, rarity: int) -> float:
	return value(boon_id) * RARITY_MULT[clampi(rarity, COMMON, EPIC)]


## Localization key of a rarity's name, e.g. BOON_RARITY_RARE.
static func rarity_key(rarity: int) -> String:
	return ["BOON_RARITY_COMMON", "BOON_RARITY_RARE", "BOON_RARITY_EPIC"][clampi(rarity, COMMON, EPIC)]


## The boon's effect line with [param amount] filled in (a share for percent
## effects, a count for flat ones).
## Example: BoonCatalog.describe(&"sharpened_steel", 0.18) == "All towers deal +18% damage"
static func describe(boon_id: StringName, amount: float) -> String:
	var shown: float = amount if effect(boon_id) in FLAT_EFFECTS else amount * 100.0
	shown = snappedf(shown, 0.1)
	var text: String = str(roundi(shown)) if is_equal_approx(shown, roundf(shown)) else String.num(shown, 1)
	return TranslationServer.translate(desc_key(boon_id)) % text

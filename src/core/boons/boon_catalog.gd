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
## Usage: BoonCatalog.value(&"sharpened_steel")  # 0.12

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

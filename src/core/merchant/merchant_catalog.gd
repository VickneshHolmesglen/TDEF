class_name MerchantCatalog
extends Resource

## What the travelling merchant can carry, what he asks and how often he comes
## (travelling-merchant spec 2026-12-28), read from
## assets/data/merchant/merchant_catalog.tres.

@export var wares: Array[MerchantWareResource] = []
## Missions he stays for, and missions he is away between two visits.
@export var missions_here: int = 2
@export var missions_away: int = 1
## Pieces of hero gear on the stall.
@export var gear_count: int = 2
## Maps that must be open before he carries gear of quality tier 1, 2, 3 ...
@export var gear_tier_maps: PackedInt32Array = []
## Gear costs its Forge price and materials together, times this.
@export var gear_markup: float = 1.25
## What a piece of any material of a rarity counts for in a gear price.
@export var rarity_worth: Dictionary[StringName, float] = {}
## Gold for a skill modifier; he brings one per visit.
@export var modifier_price: int = 400
## Share of the price taken off the visit's bargain.
@export_range(0.0, 0.9) var bargain_cut: float = 0.4
## A trade asks for materials worth this share of what he gives.
@export var trade_share: float = 0.75


## The bundle of `item_id`, or null.
func find(item_id: StringName) -> MerchantWareResource:
	for ware: MerchantWareResource in wares:
		if ware.item_id == item_id:
			return ware
	return null


## What one piece of a recipe's cost key is worth in gold: a material's own price, or
## its rarity's. Example: worth_of(&"Uncommon") -> 5.0
func worth_of(cost_key: StringName) -> float:
	var ware: MerchantWareResource = find(cost_key)
	return ware.unit_price() if ware != null else rarity_worth.get(cost_key, 1.0)

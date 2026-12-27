class_name MerchantWareResource
extends Resource

## One bundle of materials the travelling merchant can carry (travelling-merchant
## spec 2026-12-28). All of them live in assets/data/merchant/merchant_catalog.tres.

## Where on the stall it lies; every visit fills one place per shelf.
enum Shelf { COMMON, UNCOMMON, RARE, LURES }

@export var item_id: StringName = &""
@export var shelf: Shelf = Shelf.COMMON
@export var quantity: int = 1
## Sanctuary gold for the whole bundle.
@export var price: int = 10
## Carried once this map is open.
@export var from_map: String = "the_gap"


## Gold one piece is worth. Example: 60 hides for 60 gold -> 1.0
func unit_price() -> float:
	return float(price) / float(quantity)


## Load-time validation (registry convention: returns error strings).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if item_id == &"":
		errors.append("item_id must not be empty")
	if quantity < 1:
		errors.append("%s: quantity must be at least 1" % item_id)
	if price < 1:
		errors.append("%s: price must be at least 1" % item_id)
	return errors

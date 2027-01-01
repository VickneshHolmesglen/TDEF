class_name TravellingMerchant
extends Node

## The merchant whose wagon calls at the Sanctuary (travelling-merchant spec
## 2026-12-28). He rolls in after a mission, stays for a few and moves on; every visit
## brings a new stall: four bundles of materials, two pieces of gear the hero doesn't
## own, a modifier for one of the hero's skills, one of them all at a bargain price,
## and one trade, material for material.
##
## Autoload GMerchant: the visits run across missions and saves (key
## "travelling_merchant"). A save from before him gets his first visit after the next
## mission.
##
## Usage:
## [codeblock]
## if GMerchant.is_here() and GMerchant.can_buy(0) == TravellingMerchant.Deal.OK:
##     GMerchant.buy(0)   # paid, in the bag, sold out until his next visit
## [/codeblock]

const CATALOG_PATH: String = "res://assets/data/merchant/merchant_catalog.tres"
## After Mission Select (11), whose open maps decide what he carries.
const RESTORE_ORDER: int = 42
const SPEND_SOURCE: StringName = &"merchant"
## Prices are round numbers.
const PRICE_STEP: int = 10
const TRADE_STEP: int = 5

## Whether a deal can be struck, and if not, why.
enum Deal { OK, SOLD, NO_GOLD, NO_ROOM, NO_GOODS }

## Default to the autoloads; tests inject their own.
var mission_select: MissionSelect = null
var inventory: Inventory = null
var hero_skill_build: HeroSkillBuild = null

var _catalog: MerchantCatalog = preload(CATALOG_PATH)
var _here: bool = false
## Missions until he leaves (while here) or comes back.
var _missions_left: int = 1
## True until the player has looked at this visit's stall.
var _unseen: bool = false
## Item ids on the stall, and which of them are sold.
var _stock: Array[StringName] = []
var _sold: Array[bool] = []
var _bargain: int = 0
## The trade: he gives the bundle of `_gives` for `_wants` material. &"" while away.
var _gives: StringName = &""
var _wants: StringName = &""
var _traded: bool = false
var _mission_running: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if mission_select == null:
		mission_select = GMissionSelect
	if inventory == null:
		inventory = GInventory
	if hero_skill_build == null:
		hero_skill_build = GHeroSkillBuild
	for ware: MerchantWareResource in _catalog.wares:
		for error: String in ware.validate():
			push_error("[TravellingMerchant] %s" % error)
	GSavePersistence.register(self, RESTORE_ORDER)
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GSavePersistence.unregister(self)
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## True while his wagon stands in the Sanctuary.
func is_here() -> bool:
	return _here


## Missions until he leaves, or until he is back while he is away.
func missions_left() -> int:
	return _missions_left


## True while he has brought goods the player hasn't looked at.
func has_news() -> bool:
	return _here and _unseen


## The player looked at the stall.
func mark_seen() -> void:
	_unseen = false


func ware_count() -> int:
	return _stock.size()


func get_item(slot: int) -> ItemDefinitionResource:
	return GGameDataRegistry.get_item_definition(_stock[slot])


## Pieces in the bundle; 1 for gear.
func get_quantity(slot: int) -> int:
	var ware: MerchantWareResource = _catalog.find(_stock[slot])
	return ware.quantity if ware != null else 1


func is_sold(slot: int) -> bool:
	return _sold[slot]


func is_bargain(slot: int) -> bool:
	return slot == _bargain


## The quality tier of a piece of gear, 0 for materials.
func get_quality(item_id: StringName) -> int:
	var recipe: EquipmentRecipeResource = _recipe_for(item_id)
	return recipe.quality_tier if recipe != null else 0


## Gold for the ware in `slot` without a bargain.
func full_price(slot: int) -> int:
	var ware: MerchantWareResource = _catalog.find(_stock[slot])
	if get_item(slot).skill_modifier != null:
		return _catalog.modifier_price
	return ware.price if ware != null else gear_price(_recipe_for(_stock[slot]))


## Gold for the ware in `slot` today.
func get_price(slot: int) -> int:
	var price: int = full_price(slot)
	return _round_to(price * (1.0 - _catalog.bargain_cut), PRICE_STEP) if is_bargain(slot) else price


## Gold for the gear `recipe` makes: more than the Forge asks for gold and materials together.
func gear_price(recipe: EquipmentRecipeResource) -> int:
	var worth: float = SanctuaryGold.craft_cost(recipe.quality_tier)
	for key: StringName in recipe.inputs:
		worth += _catalog.worth_of(key) * recipe.inputs[key]
	return _round_to(worth * _catalog.gear_markup, PRICE_STEP)


func can_buy(slot: int) -> Deal:
	if not _here or _sold[slot]:
		return Deal.SOLD
	if not GSanctuaryGold.can_afford(get_price(slot)):
		return Deal.NO_GOLD
	return Deal.OK if inventory.can_exchange({}, get_item(slot), get_quantity(slot)) else Deal.NO_ROOM


## Pays for the ware in `slot` and puts it in the bag. False, with nothing
## paid, when can_buy() isn't OK.
func buy(slot: int) -> bool:
	if can_buy(slot) != Deal.OK:
		return false
	var recipe: EquipmentRecipeResource = _recipe_for(_stock[slot])
	if not inventory.exchange({}, get_item(slot), get_quantity(slot), {},
			recipe.rune_slot_count if recipe != null else 0, get_price(slot), SPEND_SOURCE):
		return false
	_sold[slot] = true
	GEventBus.merchant_dealt.emit(_stock[slot])
	return true


## What he gives in this visit's trade.
func trade_gives() -> ItemDefinitionResource:
	return GGameDataRegistry.get_item_definition(_gives)


func trade_gives_quantity() -> int:
	return _catalog.find(_gives).quantity


## What he wants for it.
func trade_wants() -> ItemDefinitionResource:
	return GGameDataRegistry.get_item_definition(_wants)


func trade_wants_quantity() -> int:
	return maxi(TRADE_STEP, _round_to(_catalog.find(_gives).price * _catalog.trade_share
			/ _catalog.find(_wants).unit_price(), TRADE_STEP))


func can_trade() -> Deal:
	if not _here or _traded:
		return Deal.SOLD
	if inventory.count_by_material_id(_wants) < trade_wants_quantity():
		return Deal.NO_GOODS
	return Deal.OK if inventory.can_exchange({_wants: trade_wants_quantity()}, trade_gives(),
			trade_gives_quantity()) else Deal.NO_ROOM


## Swaps the materials, once a visit. False, with nothing taken, when can_trade() isn't OK.
func trade() -> bool:
	if can_trade() != Deal.OK or not inventory.exchange({_wants: trade_wants_quantity()}, trade_gives(), trade_gives_quantity()):
		return false
	_traded = true
	GEventBus.merchant_dealt.emit(_gives)
	return true


## Maps the player can play.
func _open_map_count() -> int:
	return GGameDataRegistry.get_all_mission_entries().keys().filter(mission_select.is_mission_unlocked).size()


## The bundles for `shelf` from maps the player can play.
func candidates(shelf: MerchantWareResource.Shelf) -> Array[MerchantWareResource]:
	return _catalog.wares.filter(func(ware: MerchantWareResource) -> bool:
			return ware.shelf == shelf and mission_select.is_mission_unlocked(ware.from_map))


## Gear he could bring now: nothing the hero owns, nothing above the tier the open
## maps allow, no Ascendant pieces. Sorted by item id.
func gear_candidates() -> Array[EquipmentRecipeResource]:
	var open_maps: int = _open_map_count()
	var out: Array[EquipmentRecipeResource] = []
	for recipe: EquipmentRecipeResource in GGameDataRegistry.get_all_equipment_recipes().values():
		var tier: int = recipe.quality_tier
		if tier <= _catalog.gear_tier_maps.size() and open_maps >= _catalog.gear_tier_maps[tier - 1] \
				and not inventory.has_specific_item(recipe.output_item_id):
			out.append(recipe)
	out.sort_custom(func(a: EquipmentRecipeResource, b: EquipmentRecipeResource) -> bool:
			return String(a.output_item_id) < String(b.output_item_id))
	return out


## Skill modifiers he could bring now: none the player owns, only ones that fit a
## skill the hero has learned. Sorted by item id.
func modifier_candidates() -> Array[StringName]:
	var learned: Array[String] = hero_skill_build.get_assignable_skills()
	var fitted: Array[String] = hero_skill_build.get_fitted_modifiers()
	var out: Array[StringName] = []
	for item_id: StringName in GGameDataRegistry.get_all_item_definitions():
		if GGameDataRegistry.get_item_definition(item_id).skill_modifier == null \
				or inventory.has_specific_item(item_id) or fitted.has(String(item_id)):
			continue
		if learned.any(func(skill_id: String) -> bool: return hero_skill_build.is_modifier_compatible(
				String(item_id), GGameDataRegistry.get_skill_definition(StringName(skill_id)))):
			out.append(item_id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## Sets up a new stall, not with the same bundles as last time where there is a choice.
func _restock() -> void:
	var last: Array[StringName] = _stock
	_stock = []
	for shelf: int in MerchantWareResource.Shelf.size():
		_stock.append(_pick(candidates(shelf as MerchantWareResource.Shelf), last).item_id)
	var gear: Array[EquipmentRecipeResource] = gear_candidates()
	for place: int in _catalog.gear_count:
		if gear.is_empty():
			break
		# The better half of what he could bring: old scrap stays on the wagon.
		gear.sort_custom(func(a: EquipmentRecipeResource, b: EquipmentRecipeResource) -> bool:
				return a.quality_tier > b.quality_tier)
		var found: EquipmentRecipeResource = gear[_rng.randi_range(0, (gear.size() - 1) / 2)]
		_stock.append(found.output_item_id)
		gear = gear.filter(func(other: EquipmentRecipeResource) -> bool: return other.output_slot != found.output_slot)
	var modifiers: Array[StringName] = modifier_candidates()
	if not modifiers.is_empty():
		var fresh: Array[StringName] = modifiers.filter(func(id: StringName) -> bool: return not last.has(id))
		if not fresh.is_empty():
			modifiers = fresh
		_stock.append(modifiers[_rng.randi_range(0, modifiers.size() - 1)])
	_sold.resize(_stock.size())
	_sold.fill(false)
	_bargain = _rng.randi_range(0, _stock.size() - 1)
	_gives = _pick(candidates(MerchantWareResource.Shelf.RARE), _stock).item_id
	_wants = _pick(candidates(MerchantWareResource.Shelf.COMMON), _stock).item_id
	_traded = false


## A random ware of `pool`, one not in `but` while there is any.
func _pick(pool: Array[MerchantWareResource], but: Array[StringName]) -> MerchantWareResource:
	var fresh: Array[MerchantWareResource] = pool.filter(func(ware: MerchantWareResource) -> bool: return not but.has(ware.item_id))
	var from: Array[MerchantWareResource] = pool if fresh.is_empty() else fresh
	return from[_rng.randi_range(0, from.size() - 1)]


static func _round_to(value: float, step: int) -> int:
	return maxi(roundi(value / step), 1) * step


## The recipe behind a piece of gear on the stall; null for materials.
func _recipe_for(item_id: StringName) -> EquipmentRecipeResource:
	for recipe: EquipmentRecipeResource in GGameDataRegistry.get_all_equipment_recipes().values():
		if recipe.output_item_id == item_id:
			return recipe
	return null


## One mission played, won or lost.
func _pass_mission() -> void:
	_missions_left -= 1
	if _missions_left > 0:
		return
	_here = not _here
	_missions_left = _catalog.missions_here if _here else _catalog.missions_away
	_unseen = _here
	if _here:
		_restock()
		GEventBus.merchant_arrived.emit()


func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _tier: int) -> void:
	_mission_running = true


## The end phase may be sent twice; a mission counts once.
func _on_mission_phase_changed(_previous: String, new_phase: String, _timestamp: float) -> void:
	if _mission_running and (new_phase == "MISSION_COMPLETE" or new_phase == "DEFEAT"):
		_mission_running = false
		_pass_mission()


func get_save_key() -> String:
	return "travelling_merchant"


## Ids only: prices and quantities stay with the catalogue, so rebalancing reaches a
## stall that already stands.
func get_save_data() -> Dictionary:
	var stock: Array[Dictionary] = []
	for slot: int in _stock.size():
		stock.append({"id": String(_stock[slot]), "sold": _sold[slot]})
	return {"here": _here, "missions_left": _missions_left, "unseen": _unseen, "stock": stock, "bargain": _bargain,
			"gives": String(_gives), "wants": String(_wants), "traded": _traded}


## False on malformed data so SavePersistence falls back to reset_to_defaults(). A
## stall with goods that no longer exist is laid out anew.
func restore_save_data(data: Dictionary) -> bool:
	for key: String in ["here", "unseen", "traded"]:
		if not (data.get(key) is bool):
			return false
	for key: String in ["missions_left", "bargain"]:
		if not (data.get(key) is int):
			return false
	if not (data.get("gives") is String) or not (data.get("wants") is String) or not (data.get("stock") is Array):
		return false
	var stock: Array[StringName] = []
	var sold: Array[bool] = []
	for raw: Variant in data["stock"] as Array:
		if not (raw is Dictionary) or not (raw.get("id") is String) or not (raw.get("sold") is bool):
			return false
		stock.append(StringName(raw["id"]))
		sold.append(raw["sold"])
	_here = data["here"]
	_missions_left = clampi(data["missions_left"], 1, _catalog.missions_here if _here else _catalog.missions_away)
	_unseen = data["unseen"]
	_stock = stock
	_sold = sold
	_bargain = data["bargain"]
	_gives = StringName(data["gives"])
	_wants = StringName(data["wants"])
	_traded = data["traded"]
	if _here and (_stock.is_empty() or not _stock.all(_is_sellable) or _catalog.find(_gives) == null or _catalog.find(_wants) == null):
		_restock()
	return true


func _is_sellable(item_id: StringName) -> bool:
	var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(item_id)
	return item != null and (item.skill_modifier != null or _catalog.find(item_id) != null or _recipe_for(item_id) != null)


## Away, and here after the next mission.
func reset_to_defaults() -> void:
	_here = false
	_missions_left = 1
	_unseen = false
	_stock = []
	_sold = []
	_gives = &""
	_wants = &""
	_traded = false

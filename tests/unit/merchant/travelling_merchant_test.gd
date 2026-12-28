## The travelling merchant (design/quick-specs/travelling-merchant-2026-12-28.md): when he
## comes and goes, what he may carry, buying, trading and saving.
extends GdUnitTestSuite

const Deal = TravellingMerchant.Deal
const Shelf = MerchantWareResource.Shelf

var _select: MissionSelect
var _bag: Inventory
var _merchant: TravellingMerchant
var _build: HeroSkillBuild
var _gold_before: Dictionary


## Not in the tree: nodes stay off the real save system and event bus. Gold is the
## real autoload, which Inventory.exchange() pays from; it is put back.
func before_test() -> void:
	_gold_before = GSanctuaryGold.get_save_data()
	GSanctuaryGold.reset_to_defaults()
	_select = auto_free(MissionSelect.new())
	_bag = auto_free(Inventory.new())
	_bag.reset_to_defaults()
	_build = auto_free(HeroSkillBuild.new())
	_merchant = _make_merchant()


func after_test() -> void:
	GSanctuaryGold.restore_save_data(_gold_before)


func _make_merchant() -> TravellingMerchant:
	var merchant: TravellingMerchant = auto_free(TravellingMerchant.new())
	merchant.mission_select = _select
	merchant.inventory = _bag
	merchant.hero_skill_build = _build
	merchant._rng.seed = 7
	merchant.reset_to_defaults()
	return merchant


func _play(end: String = "MISSION_COMPLETE") -> void:
	_merchant._on_mission_launched("the_gap", PackedStringArray(), 1)
	_merchant._on_mission_phase_changed("WAVE_ACTIVE", end, 0.0)


func _open_all_maps() -> void:
	for mission_id: String in GGameDataRegistry.get_all_mission_entries():
		_select.record_completion(mission_id, 1, 60.0)


func _count(item_id: StringName) -> int:
	return _bag.count_by_material_id(item_id)


func test_merchant_catalog_is_valid_and_every_item_exists() -> void:
	var catalog: MerchantCatalog = load(TravellingMerchant.CATALOG_PATH)
	var seen: Dictionary[StringName, bool] = {}
	for ware: MerchantWareResource in catalog.wares:
		assert_array(ware.validate()).is_empty()
		assert_bool(seen.has(ware.item_id)).override_failure_message("twice: %s" % ware.item_id).is_false()
		seen[ware.item_id] = true
		var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(ware.item_id)
		assert_object(item).override_failure_message("no item %s" % ware.item_id).is_not_null()
		assert_bool(item.is_unique_instance).is_false()
		assert_object(item.icon).override_failure_message("no icon %s" % ware.item_id).is_not_null()
		assert_object(GGameDataRegistry.get_mission_entry(ware.from_map)).is_not_null()


func test_merchant_comes_after_one_mission_stays_two_and_is_away_for_one() -> void:
	var here: Array[bool] = []
	for mission: int in 7:
		here.append(_merchant.is_here())
		_play("DEFEAT" if mission % 2 == 1 else "MISSION_COMPLETE")
	assert_array(here).is_equal([false, true, true, false, true, true, false])


func test_merchant_counts_a_mission_once_however_often_its_end_is_sent() -> void:
	_play()
	assert_int(_merchant.missions_left()).is_equal(2)
	_merchant._on_mission_phase_changed("MISSION_COMPLETE", "MISSION_COMPLETE", 0.0)
	assert_int(_merchant.missions_left()).is_equal(2)


func test_merchant_news_lasts_until_seen() -> void:
	assert_bool(_merchant.has_news()).is_false()
	_play()
	assert_bool(_merchant.has_news()).is_true()
	_merchant.mark_seen()
	assert_bool(_merchant.has_news()).is_false()


func test_merchant_on_a_new_game_carries_only_what_the_gap_gives_and_first_gear() -> void:
	for visit: int in 20:
		_merchant._restock()
		assert_int(_merchant.ware_count()).is_equal(6)
		for slot: int in 4:
			var ware: MerchantWareResource = _merchant._catalog.find(_merchant._stock[slot])
			assert_int(ware.shelf).is_equal(slot)
			assert_str(ware.from_map).is_equal("the_gap")
		for slot: int in [4, 5]:
			assert_int(_merchant.get_quality(_merchant._stock[slot])).is_equal(1)
		assert_str(_merchant.get_item(4).equipment_category).is_not_equal(_merchant.get_item(5).equipment_category)
		assert_bool(_merchant._stock.has(_merchant._gives)).is_false()


func test_merchant_with_every_map_open_never_brings_ascendant_or_owned_gear() -> void:
	_open_all_maps()
	var owned: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"warlords_greatblade")
	_bag.add_unique_item(owned, {}, 2)
	var gear: Array[EquipmentRecipeResource] = _merchant.gear_candidates()
	assert_int(gear.size()).is_greater(40)
	var tiers: Array = gear.map(func(recipe: EquipmentRecipeResource) -> int: return recipe.quality_tier)
	assert_int(tiers.max()).is_equal(4)
	assert_bool(gear.any(func(recipe: EquipmentRecipeResource) -> bool: return recipe.output_item_id == owned.item_id)).is_false()


func test_merchant_gear_costs_more_than_the_forge_asks_in_gold() -> void:
	for recipe: EquipmentRecipeResource in GGameDataRegistry.get_all_equipment_recipes().values():
		if recipe.quality_tier <= 4:
			assert_int(_merchant.gear_price(recipe)).override_failure_message(String(recipe.recipe_id)) \
					.is_greater(SanctuaryGold.craft_cost(recipe.quality_tier) + 20)
	# 80 gold and 65 materials, times 1.25
	assert_int(_merchant.gear_price(GGameDataRegistry.get_equipment_recipe(&"recipe_iron_helm"))).is_equal(180)


func test_merchant_brings_a_modifier_for_a_skill_the_hero_has_learned() -> void:
	assert_array(_merchant.modifier_candidates()).is_empty()
	_build._equippable_skills["phys_dash_strike"] = true  # melee, nothing else
	var fitting: Array[StringName] = [&"sup_mod_faster_casting", &"sup_mod_fortify", &"sup_mod_ruthless"]
	assert_array(_merchant.modifier_candidates()).is_equal(fitting)
	_play()
	assert_int(_merchant.ware_count()).is_equal(7)
	assert_array(fitting).contains([_merchant._stock[6]])
	_merchant._bargain = 0
	assert_int(_merchant.get_price(6)).is_equal(400)
	GSanctuaryGold.add(400, &"test")
	assert_bool(_merchant.buy(6)).is_true()
	assert_bool(_bag.has_specific_item(_merchant._stock[6])).is_true()
	assert_int(_merchant.modifier_candidates().size()).is_equal(2)
	_build._passive_slots["phys_dash_strike"] = [String(_merchant.modifier_candidates()[0])]  # fitted counts as owned
	assert_int(_merchant.modifier_candidates().size()).is_equal(1)
	# The stall comes back from a save with the modifier on it.
	var stock: Array[StringName] = _merchant._stock.duplicate()
	assert_bool(_merchant.restore_save_data(_merchant.get_save_data())).is_true()
	assert_array(_merchant._stock).is_equal(stock)


func test_merchant_bargain_is_two_fifths_off() -> void:
	_play()
	_merchant._bargain = 0
	_merchant._stock[0] = &"goblin_hide"
	assert_int(_merchant.full_price(0)).is_equal(60)
	assert_int(_merchant.get_price(0)).is_equal(40)
	assert_int(_merchant.get_price(1)).is_equal(_merchant.full_price(1))


func test_merchant_sells_each_ware_once_for_its_price() -> void:
	_play()
	assert_int(_merchant.can_buy(0)).is_equal(Deal.NO_GOLD)
	assert_bool(_merchant.buy(0)).is_false()
	GSanctuaryGold.add(1000, &"test")
	var price: int = _merchant.get_price(0)
	assert_bool(_merchant.buy(0)).is_true()
	assert_int(GSanctuaryGold.get_balance()).is_equal(1000 - price)
	assert_int(_count(_merchant._stock[0])).is_equal(_merchant.get_quantity(0))
	assert_int(_merchant.can_buy(0)).is_equal(Deal.SOLD)
	assert_bool(_merchant.buy(0)).is_false()
	assert_int(GSanctuaryGold.get_balance()).is_equal(1000 - price)


func test_merchant_gear_comes_with_its_rune_slots() -> void:
	_play()
	GSanctuaryGold.add(5000, &"test")
	assert_bool(_merchant.buy(4)).is_true()
	assert_bool(_bag.has_specific_item(_merchant._stock[4])).is_true()
	var recipe: EquipmentRecipeResource = _merchant._recipe_for(_merchant._stock[4])
	for index: int in _bag.get_slot_count():
		var contents: Dictionary = _bag.get_slot_contents(index)
		if contents.get("item_id", "") == String(_merchant._stock[4]):
			assert_int(contents["rune_slot_count"]).is_equal(recipe.rune_slot_count)


func test_merchant_takes_nothing_when_the_bag_is_full() -> void:
	_play()
	GSanctuaryGold.add(5000, &"test")
	var filler: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"iron_sword")
	while _bag.has_room_for("Equipment"):
		_bag.add_unique_item(filler)
	assert_int(_merchant.can_buy(0)).is_equal(Deal.NO_ROOM)
	assert_int(_merchant.can_buy(4)).is_equal(Deal.NO_ROOM)
	assert_bool(_merchant.buy(4)).is_false()
	assert_int(GSanctuaryGold.get_balance()).is_equal(5000)


func test_merchant_trades_once_a_visit() -> void:
	_play()
	_merchant._gives = &"warlord_emblem"  # 3 for 80 gold
	_merchant._wants = &"goblin_hide"     # 1 gold each
	assert_int(_merchant.trade_wants_quantity()).is_equal(60)
	assert_int(_merchant.can_trade()).is_equal(Deal.NO_GOODS)
	_bag.add_stackable(GGameDataRegistry.get_item_definition(&"goblin_hide"), 70)
	assert_bool(_merchant.trade()).is_true()
	assert_int(_count(&"goblin_hide")).is_equal(10)
	assert_int(_count(&"warlord_emblem")).is_equal(3)
	assert_int(_merchant.can_trade()).is_equal(Deal.SOLD)


func test_merchant_trade_never_pays_back_in_gold_terms() -> void:
	_open_all_maps()
	for gives: MerchantWareResource in _merchant.candidates(Shelf.RARE):
		for wants: MerchantWareResource in _merchant.candidates(Shelf.COMMON):
			_merchant._gives = gives.item_id
			_merchant._wants = wants.item_id
			var asked: float = _merchant.trade_wants_quantity() * wants.unit_price()
			assert_float(asked / gives.price).override_failure_message("%s for %s" % [wants.item_id, gives.item_id]).is_between(0.6, 0.95)


func test_merchant_round_trips_through_a_save() -> void:
	_play()
	GSanctuaryGold.add(1000, &"test")
	_merchant.buy(2)
	_merchant.mark_seen()
	var data: Dictionary = _merchant.get_save_data()
	var other: TravellingMerchant = _make_merchant()
	assert_bool(other.restore_save_data(data)).is_true()
	assert_dict(other.get_save_data()).is_equal(data)
	assert_bool(other.is_sold(2)).is_true()
	assert_bool(other.has_news()).is_false()


func test_merchant_rejects_a_broken_save_and_restocks_goods_that_are_gone() -> void:
	assert_bool(_merchant.restore_save_data({})).is_false()
	_play()
	var data: Dictionary = _merchant.get_save_data()
	data["stock"][0]["id"] = "no_such_thing"
	assert_bool(_merchant.restore_save_data(data)).is_true()
	assert_object(_merchant.get_item(0)).is_not_null()
	data["missions_left"] = "two"
	assert_bool(_merchant.restore_save_data(data)).is_false()

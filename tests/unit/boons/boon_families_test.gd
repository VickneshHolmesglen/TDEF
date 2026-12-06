## Between-wave boons slice 2 (design/quick-specs/wave-boons-2026-12-07.md):
## family boons (Honed Edges for towers without an element, Elemental Surge for
## elemental towers) and hero boons (Heroic Might, Fleet Foot) folded into one
## Hero effect modifier. Handlers are called directly; the boons node never
## enters the tree.
extends GdUnitTestSuite

var _boons: MissionBoons
var _hero: Hero


func before_test() -> void:
	_boons = MissionBoons.new()
	_boons.set_seed(11)
	_hero = Hero.new()
	_hero._base_stats[&"physical_attack"] = 10.0
	_hero._base_stats[&"magic_attack"] = 20.0
	_hero._base_stats[&"move_speed"] = 100.0
	_boons.hero = _hero


func after_test() -> void:
	_boons.free()
	_hero.free()


## Forces the open offer to [param boon_id] and picks it.
func _take(boon_id: StringName) -> void:
	_boons._pending += 1
	_boons._offer.assign([boon_id])
	_boons._offer_rarity.assign([BoonCatalog.COMMON])
	_boons.pick(0)


func test_boon_families_catalog_lists_ten_boons_with_names() -> void:
	assert_int(BoonCatalog.ids().size()).is_equal(10)
	for boon_id: StringName in [&"honed_edges", &"elemental_surge", &"heroic_might", &"fleet_foot"]:
		assert_int(BoonCatalog.max_stacks(boon_id)).is_greater(0)
		assert_str(BoonCatalog.effect(boon_id)).is_not_empty()


func test_boon_families_honed_edges_only_boosts_towers_without_an_element() -> void:
	_boons.grant(&"sharpened_steel", BoonCatalog.COMMON, 1)
	_boons.grant(&"honed_edges", BoonCatalog.COMMON, 2)
	assert_float(_boons.tower_damage_mult("")).is_equal_approx(1.52, 0.0001)
	assert_float(_boons.tower_damage_mult("fire")).is_equal_approx(1.12, 0.0001)


func test_boon_families_elemental_surge_only_boosts_elemental_towers() -> void:
	_boons.grant(&"elemental_surge", BoonCatalog.COMMON, 1)
	assert_float(_boons.tower_damage_mult("frost")).is_equal_approx(1.2, 0.0001)
	assert_float(_boons.tower_damage_mult("arcane")).is_equal_approx(1.2, 0.0001)
	assert_float(_boons.tower_damage_mult("")).is_equal_approx(1.0, 0.0001)


func test_boon_families_heroic_might_raises_hero_attack_per_stack() -> void:
	_take(&"heroic_might")
	_take(&"heroic_might")
	assert_float(_hero.get_effective_stat(&"physical_attack")).is_equal_approx(13.0, 0.0001)
	assert_float(_hero.get_effective_stat(&"magic_attack")).is_equal_approx(26.0, 0.0001)
	assert_float(_hero.get_effective_stat(&"move_speed")).is_equal_approx(100.0, 0.0001)


func test_boon_families_fleet_foot_raises_hero_move_speed() -> void:
	_take(&"fleet_foot")
	assert_float(_hero.get_effective_stat(&"move_speed")).is_equal_approx(112.0, 0.0001)
	assert_float(_hero.get_effective_stat(&"physical_attack")).is_equal_approx(10.0, 0.0001)


func test_boon_families_hero_boons_return_after_modifiers_are_cleared_on_death() -> void:
	_take(&"fleet_foot")
	_hero.clear_all_effect_modifiers()  # what the set-effect controller does on hero_died
	_boons._apply_hero_boons()  # _on_hero_died defers this call
	assert_bool(_hero.has_effect_modifier(MissionBoons.HERO_MODIFIER_KEY)).is_true()
	assert_float(_hero.get_effective_stat(&"move_speed")).is_equal_approx(112.0, 0.0001)


func test_boon_families_launch_reset_removes_hero_boons() -> void:
	_take(&"heroic_might")
	_boons._on_mission_launched("the_gap", PackedStringArray(), 0)
	assert_bool(_hero.has_effect_modifier(MissionBoons.HERO_MODIFIER_KEY)).is_false()
	assert_float(_hero.get_effective_stat(&"physical_attack")).is_equal_approx(10.0, 0.0001)

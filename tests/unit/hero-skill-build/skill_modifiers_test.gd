## Skill modifiers (hero-skill-build.md Rule 14, 2026-12-29): every one of the 13
## changes every skill it fits, one piece serves one skill, and the hero casts the
## changed skill.
extends GdUnitTestSuite

var _hero: Hero
var _hits: Array[HeroSkillAttackEvent] = []
var _casts: Array[HeroSkillEffectResource] = []
var _build_before: Dictionary
var _bag_before: Dictionary


func before_test() -> void:
	_build_before = GHeroSkillBuild.get_save_data()
	_bag_before = GInventory.get_save_data()
	GHeroSkillBuild.reset_to_defaults()
	GHeroSkillBuild._is_sanctuary = true
	GInventory.reset_to_defaults()
	_hero = Hero.new()
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero._base_stats[&"physical_attack"] = 100.0
	_hero._base_stats[&"magic_attack"] = 100.0
	_hero._base_stats[&"max_hp"] = 500.0
	_hero.reset_to_defaults()
	_hero._phase = Hero.HeroPhase.COMBAT
	_hero.global_position = GGrid.cell_to_world(Vector2i(10, 10))
	_hits.clear()
	_casts.clear()
	GEventBus.hero_skill_attacked.connect(_record)
	GEventBus.hero_skill_cast.connect(_record_cast)


func after_test() -> void:
	GEventBus.hero_skill_attacked.disconnect(_record)
	GEventBus.hero_skill_cast.disconnect(_record_cast)
	_hero.free()
	GHeroSkillBuild._is_sanctuary = false
	GHeroSkillBuild.restore_save_data(_build_before)
	GInventory.restore_save_data(_bag_before)


func _record(payload: HeroSkillAttackEvent) -> void:
	_hits.append(payload)


func _record_cast(_skill_id: StringName, _origin: Vector2, _aim: Vector2, effect: HeroSkillEffectResource) -> void:
	_casts.append(effect)


func _put(id: int, offset: Vector2i, path_step: int = 0) -> void:
	_hero._monster_cache[id] = {"cell": Vector2i(10, 10) + offset, "hp": 100.0, "monster_id": &"goblin", "tier": 0,
		"path_step": path_step, "armor": 0.0, "evasion": 0.0, "elemental_resistances": {}}


func _modifiers() -> Array[ItemDefinitionResource]:
	var out: Array[ItemDefinitionResource] = []
	for item: ItemDefinitionResource in GGameDataRegistry.get_all_item_definitions().values():
		if item.item_type == &"skill_modifier":
			out.append(item)
	return out


func _give(item_id: String) -> void:
	GInventory.add_unique_item(GGameDataRegistry.get_item_definition(StringName(item_id)))


## Puts `item_id` in the bag and fits it to `skill_id`.
func _fit(skill_id: String, item_id: String) -> HeroSkillEffectResource:
	if GHeroSkillBuild.get_modifier_home(item_id) == "":
		_give(item_id)
	assert_bool(GHeroSkillBuild.fit_modifier(skill_id, item_id)).is_true()
	return GHeroSkillBuild.get_effect(StringName(skill_id))


func _own(skill_id: StringName) -> HeroSkillEffectResource:
	return GGameDataRegistry.get_skill_definition(skill_id).effect_data


func _powers() -> Array[float]:
	var out: Array[float] = []
	for hit: HeroSkillAttackEvent in _hits:
		out.append(snappedf(hit.skill_power_coefficient, 0.001))
	return out


func _struck() -> Array[int]:
	var out: Array[int] = []
	for hit: HeroSkillAttackEvent in _hits:
		out.append(hit.target_id)
	return out


func _exported(data: HeroSkillEffectResource) -> Array:
	return data.get_property_list().filter(func(p: Dictionary) -> bool: return p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE != 0) \
			.map(func(p: Dictionary) -> Variant: return data.get(p["name"]))


func test_all_thirteen_change_every_skill_they_fit_and_say_so() -> void:
	var items: Array[ItemDefinitionResource] = _modifiers()
	assert_int(items.size()).is_equal(13)
	for item: ItemDefinitionResource in items:
		assert_object(item.skill_modifier).override_failure_message(String(item.item_id)).is_not_null()
		assert_object(item.icon).override_failure_message(String(item.item_id)).is_not_null()
		assert_str(SkillEffectText.describe_modifier(item)).override_failure_message(String(item.item_id)).is_not_empty().not_contains("SKILL_")
		assert_str(SkillEffectText.describe_fit(item)).not_contains("SKILL_")
		var fits: int = 0
		for skill: SkillDefinitionResource in GGameDataRegistry.get_all_skill_definitions().values():
			if not GHeroSkillBuild.is_modifier_compatible(String(item.item_id), skill):
				continue
			fits += 1
			var data: HeroSkillEffectResource = skill.effect_data.duplicate()
			item.skill_modifier.apply(data)
			var what: String = "%s on %s" % [item.item_id, skill.skill_id]
			assert_array(_exported(data)).override_failure_message(what + " changes nothing").is_not_equal(_exported(skill.effect_data))
			assert_str(SkillEffectText.describe_skill(skill, data)).override_failure_message(what + " reads the same") \
					.is_not_equal(SkillEffectText.describe_skill(skill)).not_contains("SKILL_")
		assert_int(fits).override_failure_message("%s fits nothing" % item.item_id).is_greater(0)


func test_the_order_of_modifiers_does_not_matter() -> void:
	for skill: SkillDefinitionResource in GGameDataRegistry.get_all_skill_definitions().values():
		var one := skill.effect_data.duplicate() as HeroSkillEffectResource
		var two := skill.effect_data.duplicate() as HeroSkillEffectResource
		var fitting: Array[ItemDefinitionResource] = _modifiers().filter(func(item: ItemDefinitionResource) -> bool:
				return GHeroSkillBuild.is_modifier_compatible(String(item.item_id), skill))
		for item: ItemDefinitionResource in fitting:
			item.skill_modifier.apply(one)
		fitting.reverse()
		for item: ItemDefinitionResource in fitting:
			item.skill_modifier.apply(two)
		for index: int in _exported(one).size():
			var a: Variant = _exported(one)[index]
			var b: Variant = _exported(two)[index]
			assert_bool(is_equal_approx(a, b) if a is float else a == b).override_failure_message(
					"%s: %s, then %s" % [skill.skill_id, a, b]).is_true()


func test_a_modified_skill_is_a_copy_and_the_catalogue_stays_as_it_is() -> void:
	assert_object(GHeroSkillBuild.get_effect(&"phys_cleave")).is_same(_own(&"phys_cleave"))
	var data: HeroSkillEffectResource = _fit("phys_cleave", "sup_mod_concentrated_effect")
	assert_float(data.skill_power_coefficient).is_equal_approx(1.8, 0.001)
	assert_float(data.reach_cells).is_equal_approx(1.75, 0.001)
	assert_float(_own(&"phys_cleave").skill_power_coefficient).is_equal_approx(1.2, 0.001)


func test_one_piece_serves_one_skill() -> void:
	_fit("phys_cleave", "sup_mod_faster_casting")
	_fit("phys_bulwark", "sup_mod_faster_casting")
	assert_str(GHeroSkillBuild.get_modifier_home("sup_mod_faster_casting")).is_equal("phys_bulwark")
	assert_float(GHeroSkillBuild.get_effect(&"phys_cleave").cooldown_scale).is_equal(1.0)


func test_a_fitted_modifier_leaves_the_bag_and_comes_back() -> void:
	_fit("phys_cleave", "sup_mod_ruthless")
	assert_bool(GInventory.has_specific_item(&"sup_mod_ruthless")).is_false()
	_fit("phys_cleave", "sup_mod_fortify")  # one socket: it takes the other's place
	assert_bool(GInventory.has_specific_item(&"sup_mod_ruthless")).is_true()
	assert_bool(GInventory.has_specific_item(&"sup_mod_fortify")).is_false()
	assert_bool(GHeroSkillBuild.take_out_modifier("sup_mod_fortify")).is_true()
	assert_bool(GInventory.has_specific_item(&"sup_mod_fortify")).is_true()
	assert_object(GHeroSkillBuild.get_effect(&"phys_cleave")).is_same(_own(&"phys_cleave"))
	assert_bool(GHeroSkillBuild.take_out_modifier("sup_mod_fortify")).is_false()


func test_a_full_bag_never_loses_a_modifier() -> void:
	_fit("phys_cleave", "sup_mod_ruthless")
	_fit("phys_bulwark", "sup_mod_faster_casting")
	while GInventory.has_room_for("Equipment"):
		_give("iron_sword")
	assert_bool(GHeroSkillBuild.take_out_modifier("sup_mod_ruthless")).is_false()
	assert_bool(GHeroSkillBuild.fit_modifier("phys_cleave", "sup_mod_faster_casting")).is_false()
	assert_str(GHeroSkillBuild.get_modifier_home("sup_mod_ruthless")).is_equal("phys_cleave")
	assert_str(GHeroSkillBuild.get_modifier_home("sup_mod_faster_casting")).is_equal("phys_bulwark")


func test_a_modifier_the_player_does_not_have_cannot_be_fitted() -> void:
	assert_bool(GHeroSkillBuild.fit_modifier("phys_cleave", "sup_mod_ruthless")).is_false()


func test_faster_casting_shortens_the_cooldown() -> void:
	_fit("phys_bulwark", "sup_mod_faster_casting")
	_hero._skill_slots[0] = &"phys_bulwark"
	_hero.activate_skill(0)
	assert_float(_hero._skill_cooldown_timers[0].wait_time).is_equal_approx(7.5, 0.01)
	assert_int(_hero.get_total_shield()).is_equal(roundi(_hero.get_max_hp() * 0.27))


func test_multiple_projectiles_aims_a_shot_at_each_of_three_monsters() -> void:
	_put(1, Vector2i(4, 0), 5)
	_put(2, Vector2i(0, 4), 4)
	_put(3, Vector2i(-4, 0), 3)
	_put(4, Vector2i(0, -4), 2)
	_fit("rng_piercing_shot", "sup_mod_multiple_projectiles")
	_hero._resolve_skill_hit(&"rng_piercing_shot")
	assert_array(_struck()).is_equal([1, 2, 3])
	assert_array(_powers()).is_equal([0.65, 0.65, 0.65])
	assert_int(_casts.size()).is_equal(3)


func test_multiple_projectiles_on_a_volley_only_reaches_further() -> void:
	var data: HeroSkillEffectResource = _fit("rng_volley", "sup_mod_multiple_projectiles")
	assert_int(data.extra_shots).is_equal(0)
	assert_float(data.skill_power_coefficient).is_equal(_own(&"rng_volley").skill_power_coefficient)
	assert_float(data.reach_cells).is_equal_approx(7.15, 0.001)


func test_chain_leaps_on_from_what_a_shot_struck() -> void:
	_put(1, Vector2i(4, 0), 5)
	_put(2, Vector2i(4, 2))
	_put(3, Vector2i(4, 4))
	_put(4, Vector2i(4, 6))
	_fit("rng_piercing_shot", "sup_mod_chain")
	_hero._resolve_skill_hit(&"rng_piercing_shot")
	assert_array(_struck()).is_equal([1, 2, 3])
	assert_array(_powers()).is_equal([1.105, 0.663, 0.663])
	assert_str(_casts[0].delivery).is_equal("projectile_pierce")
	assert_str(_casts[1].delivery).is_equal("beam")


func test_chain_adds_to_a_skill_that_already_chains() -> void:
	for id: int in range(1, 8):
		_put(id, Vector2i(id - 4, 2), 10 - id)
	_fit("rng_ricochet_bolt", "sup_mod_chain")
	_hero._resolve_skill_hit(&"rng_ricochet_bolt")
	assert_int(_hits.size()).is_equal(5)  # 1 + its own 2 + 2 more


func test_ruthless_makes_every_third_cast_heavy() -> void:
	_put(1, Vector2i(1, 0))
	_fit("phys_cleave", "sup_mod_ruthless")
	for cast: int in 4:
		_hero._resolve_skill_hit(&"phys_cleave")
	assert_array(_powers()).is_equal([1.08, 1.08, 2.376, 1.08])


func test_arcane_surge_builds_up_for_every_skill_and_fades() -> void:
	_put(1, Vector2i(2, 0))
	_fit("elem_frostbolt", "sup_mod_arcane_surge")
	for cast: int in 5:
		_hero._resolve_skill_hit(&"elem_frostbolt")
	assert_array(_powers()).is_equal([1.2, 1.32, 1.44, 1.56, 1.56])
	_hits.clear()
	_hero._resolve_skill_hit(&"phys_cleave")
	assert_array(_powers()).is_equal([1.56])
	_hero._tick_timed_flat_buffs(Hero.SURGE_SECONDS + 0.1)
	_hits.clear()
	_hero._resolve_skill_hit(&"phys_cleave")
	assert_array(_powers()).is_equal([1.2])


func test_fortify_shields_for_each_monster_struck_up_to_a_cap() -> void:
	_put(1, Vector2i(1, 0))
	_put(2, Vector2i(2, 0))
	_fit("phys_cleave", "sup_mod_fortify")
	_hero._resolve_skill_hit(&"phys_cleave")
	var max_hp: float = _hero.get_max_hp()
	assert_int(_hero.get_total_shield()).is_equal(roundi(max_hp * 0.08))
	for cast: int in 4:
		_hero._resolve_skill_hit(&"phys_cleave")
	assert_int(_hero.get_total_shield()).is_equal(roundi(max_hp * Hero.FORTIFY_CAP))
	_hero._tick_timed_flat_buffs(Hero.FORTIFY_SECONDS + 0.1)
	assert_int(_hero.get_total_shield()).is_equal(0)


func test_a_longer_totem_strikes_more_often_in_all() -> void:
	_put(1, Vector2i(1, 0))
	_fit("phys_iron_totem", "sup_mod_totem_life")
	_hero._resolve_skill_hit(&"phys_iron_totem")
	for tick: int in 160:
		_hero._tick_wards(0.1)
	assert_int(_hits.size()).is_equal(8)  # 14.4 s: at once and every 2 s
	assert_int(_hero.get_ward_count()).is_equal(0)


func test_struck_monsters_suffer_the_changed_side_effect() -> void:
	_put(1, Vector2i(1, 0))
	_fit("elem_absolute_zero", "sup_mod_elemental_focus")
	_hero._resolve_skill_hit(&"elem_absolute_zero")
	assert_str(_hits[0].effect.secondary_effect).is_equal("none")
	assert_float(_hits[0].skill_power_coefficient).is_equal_approx(2.52, 0.001)
	var burn: HeroSkillEffectResource = _fit("elem_firestorm", "sup_mod_vile_toxins")
	assert_float(burn.secondary_value).is_equal_approx(0.125, 0.001)
	assert_float(burn.secondary_duration).is_equal_approx(2.01, 0.001)

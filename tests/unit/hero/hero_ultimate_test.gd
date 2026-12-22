## Ultimate effects (2026-12-23, GDD hero.md Rule 10a): every derivable Ultimate
## has data, the blast hits what stands in reach, and the charge comes back.
extends GdUnitTestSuite

const IDS: Array[StringName] = [
	&"physical_ascendant", &"ranged_ascendant", &"elemental_ascendant", &"support_ascendant",
	&"physical_overload", &"ranged_overload", &"elemental_overload", &"support_overload",
	&"physical_surge", &"ranged_surge", &"elemental_surge", &"support_surge",
	&"physical_ranged_fusion", &"elemental_physical_fusion", &"physical_support_fusion",
	&"elemental_ranged_fusion", &"ranged_support_fusion", &"elemental_support_fusion", &"convergence",
]

var _hero: Hero
var _spy: EventBusSpy
var _positions: Dictionary[int, Vector2] = {}


func before_test() -> void:
	_hero = Hero.new()
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero._base_stats = {&"max_hp": 100.0, &"magic_attack": 20.0, &"physical_attack": 30.0}
	_hero.reset_to_defaults()
	_hero._phase = Hero.HeroPhase.COMBAT
	_hero.monster_position_source = func(id: int) -> Vector2: return _positions[id]
	_positions.clear()
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.hero_skill_attacked)
	_spy.watch(GEventBus.hero_ultimate_unleashed)
	_spy.watch(GEventBus.hero_ultimate_out_of_reach)
	_spy.watch(GEventBus.hero_skill_cooldown_updated)


func after_test() -> void:
	_spy.disconnect_all()
	remove_child(_hero)
	_hero.free()


func _add_monster(id: int, cells_away: float) -> void:
	_positions[id] = _hero.global_position + Vector2(cells_away * GGrid.get_cell_size(), 0.0)
	_hero._monster_cache[id] = {"cell": Vector2i.ZERO, "hp": 100.0, "path_step": 0, "tier": 0}


func test_every_derivable_ultimate_has_a_name_a_cooldown_and_an_effect() -> void:
	var table: UltimateComboTable = GGameDataRegistry.get_ultimate_combo_table()
	assert_array(table.validate()).is_empty()
	assert_int(IDS.size()).is_equal(19)
	for id: StringName in IDS:
		assert_float(table.get_cooldown_for_ultimate(id)).is_greater(0.0)
		assert_dict(table.get_effect(id)).is_not_empty()
		assert_str(table.describe(id)).is_not_empty()
		assert_str(TranslationServer.translate("ULTIMATE_%s" % String(id).to_upper())).not_contains("ULTIMATE_")


func test_the_id_names_its_categories() -> void:
	assert_array(UltimateComboTable.categories_of(&"physical_support_fusion")).is_equal(["physical", "support"])
	assert_array(UltimateComboTable.categories_of(&"convergence")).has_size(4)
	assert_dict(GGameDataRegistry.get_ultimate_combo_table().get_effect(&"nonsense")).is_empty()


func test_the_blast_hits_everything_in_reach_and_nothing_beyond() -> void:
	_add_monster(1, 1.0)
	_add_monster(2, 3.9)
	_add_monster(3, 4.2)
	GEventBus.ultimate_skill_changed.emit("elemental_ascendant")

	GEventBus.hero_ultimate_activated.emit()

	assert_int(_spy.count("hero_ultimate_unleashed")).is_equal(1)
	assert_int(_spy.count("hero_skill_attacked")).is_equal(2)
	var hit: HeroSkillAttackEvent = (_spy.emissions["hero_skill_attacked"] as Array)[0][0]
	assert_str(String(hit.skill_id)).is_equal("elemental_ascendant")
	assert_str(hit.damage_type).is_equal("fire")
	assert_float(hit.skill_power_coefficient).is_equal(5.0)


func test_nothing_in_reach_keeps_the_charge() -> void:
	_add_monster(1, 9.0)
	GEventBus.ultimate_skill_changed.emit("physical_surge")

	GEventBus.hero_ultimate_activated.emit()

	assert_int(_spy.count("hero_ultimate_out_of_reach")).is_equal(1)
	assert_int(_spy.count("hero_ultimate_unleashed")).is_equal(0)
	assert_bool(_hero._ultimate_cooldown_timer.is_stopped()).is_true()


func test_a_support_ultimate_heals_the_hero() -> void:
	_add_monster(1, 1.0)
	_hero._current_hp = 10.0
	GEventBus.ultimate_skill_changed.emit("support_surge")

	GEventBus.hero_ultimate_activated.emit()

	assert_float(_hero._current_hp).is_equal(10.0 + roundf(_hero._max_hp * 0.25))


func test_the_hud_hears_the_cooldown_start_and_end() -> void:
	_add_monster(1, 1.0)
	GEventBus.ultimate_skill_changed.emit("ranged_surge")
	GEventBus.hero_ultimate_activated.emit()
	_hero._ultimate_cooldown_timer.timeout.emit()

	var sent: Array = _spy.emissions["hero_skill_cooldown_updated"]
	assert_array(sent[0]).is_equal([Hero.ULTIMATE_SLOT_INDEX, 40.0, 40.0])
	assert_array(sent[1]).is_equal([Hero.ULTIMATE_SLOT_INDEX, 0.0, 40.0])


func test_a_dead_hero_cannot_fire() -> void:
	_add_monster(1, 1.0)
	GEventBus.ultimate_skill_changed.emit("ranged_surge")
	_hero._phase = Hero.HeroPhase.DEAD

	GEventBus.hero_ultimate_activated.emit()

	assert_int(_spy.count("hero_ultimate_unleashed")).is_equal(0)

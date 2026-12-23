## Hero skills in missions (2026-12-23, GDD hero.md Rule 12a): every delivery
## strikes its own shape, buffs buff, and a cast with nothing to hit is refused.
extends GdUnitTestSuite

var _hero: Hero
var _hits: Array[HeroSkillAttackEvent] = []
var _spy: EventBusSpy


func before_test() -> void:
	_hero = Hero.new()
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero._base_stats[&"physical_attack"] = 100.0
	_hero._base_stats[&"magic_attack"] = 100.0
	_hero._base_stats[&"max_hp"] = 500.0
	_hero._base_stats[&"attack_range"] = 220.0
	_hero.reset_to_defaults()
	_hero._phase = Hero.HeroPhase.COMBAT
	_hero.global_position = GGrid.cell_to_world(Vector2i(10, 10))
	_hits.clear()
	GEventBus.hero_skill_attacked.connect(_record)
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.hero_skill_out_of_reach)
	_spy.watch(GEventBus.hero_skill_activated)
	_spy.watch(GEventBus.hero_towers_rallied)


func after_test() -> void:
	GEventBus.hero_skill_attacked.disconnect(_record)
	_spy.disconnect_all()
	_hero.free()


func _record(payload: HeroSkillAttackEvent) -> void:
	_hits.append(payload)


## A monster `offset` cells from the hero; higher `path_step` = aimed at first.
func _put(id: int, offset: Vector2i, path_step: int = 0) -> void:
	_hero._monster_cache[id] = {"cell": Vector2i(10, 10) + offset, "hp": 100.0, "monster_id": &"goblin", "tier": 0,
		"path_step": path_step, "armor": 0.0, "evasion": 0.0, "elemental_resistances": {}}


func _cast(skill_id: String) -> void:
	GEventBus.active_skill_equipped.emit(0, skill_id)
	GEventBus.hero_skill_cast_requested.emit(0)


func _struck() -> Array[int]:
	var ids: Array[int] = []
	for hit: HeroSkillAttackEvent in _hits:
		ids.append(hit.target_id)
	return ids


func test_a_swing_hits_the_front_and_not_behind_or_far_away() -> void:
	_put(1, Vector2i(2, 0), 5)
	_put(2, Vector2i(1, 1))
	_put(3, Vector2i(-2, 0))
	_put(4, Vector2i(4, 0))
	_cast("phys_cleave")
	assert_array(_struck()).contains_exactly_in_any_order([1, 2])


func test_a_piercing_shot_hits_its_whole_line_beyond_the_attack_range() -> void:
	_put(1, Vector2i(2, 0))
	_put(2, Vector2i(6, 0), 5)
	_put(3, Vector2i(4, 2))
	_put(4, Vector2i(-2, 0))
	_cast("rng_piercing_shot")
	assert_array(_struck()).contains_exactly_in_any_order([1, 2])


func test_a_volley_hits_a_narrow_cone() -> void:
	_put(1, Vector2i(4, 0), 5)
	_put(2, Vector2i(4, 1))
	_put(3, Vector2i(2, 2))
	_cast("rng_volley")
	assert_array(_struck()).contains_exactly_in_any_order([1, 2])


func test_a_nova_bursts_around_the_hero_and_a_meteor_on_its_target() -> void:
	_put(1, Vector2i(5, 0), 5)
	_put(2, Vector2i(6, 1))
	_put(3, Vector2i(-1, 0))
	_cast("sup_meteor_call")
	assert_array(_struck()).contains_exactly_in_any_order([1, 2])
	_hits.clear()
	_hero._skill_cooldown_timers[0].stop()
	_cast("elem_poison_nova")
	assert_array(_struck()).contains_exactly([3])


func test_a_beam_hits_one_target_then_chains() -> void:
	_put(1, Vector2i(3, 0), 5)
	_put(2, Vector2i(4, 0))
	_put(3, Vector2i(-4, 0))
	_cast("elem_arc_lightning")
	assert_array(_struck()).contains_exactly([1, 2])


func test_a_channel_follows_the_hero_and_a_totem_stays() -> void:
	_cast("phys_whirling_assault")
	assert_array(_hits).is_empty()
	_put(1, Vector2i(6, 0))
	_hero.global_position = GGrid.cell_to_world(Vector2i(15, 10))
	_hero._tick_wards(0.5)
	assert_array(_struck()).contains_exactly([1])
	_hero._wards.clear()
	_hits.clear()
	_hero._skill_cooldown_timers[0].stop()
	_cast("phys_iron_totem")
	assert_array(_struck()).contains_exactly([1])
	_hero.global_position = GGrid.cell_to_world(Vector2i(2, 2))
	_hero._tick_wards(2.0)
	assert_array(_struck()).contains_exactly([1, 1])


func test_nothing_in_reach_keeps_the_skill_ready() -> void:
	_put(1, Vector2i(5, 0))
	_cast("phys_cleave")
	assert_int(_spy.count("hero_skill_out_of_reach")).is_equal(1)
	assert_int(_spy.count("hero_skill_activated")).is_equal(0)
	assert_bool(_hero._skill_cooldown_timers[0].is_stopped()).is_true()


func test_a_press_just_before_the_cooldown_ends_is_cast_when_ready() -> void:
	_put(1, Vector2i(1, 0))
	_cast("phys_cleave")
	GEventBus.hero_skill_cast_requested.emit(0)  # 4 s left: too early, forgotten
	assert_int(_hero._queued_slot).is_equal(-1)
	_hero._skill_cooldown_timers[0].start(0.1)
	GEventBus.hero_skill_cast_requested.emit(0)
	assert_int(_spy.count("hero_skill_activated")).is_equal(1)
	_hero._skill_cooldown_timers[0].stop()
	_hero._skill_cooldown_timers[0].timeout.emit()
	assert_int(_spy.count("hero_skill_activated")).is_equal(2)


func test_a_shield_skill_strikes_nothing_and_its_shield_runs_out() -> void:
	_put(1, Vector2i(1, 0))
	_cast("phys_bulwark")
	assert_array(_hits).is_empty()
	assert_int(_hero.get_total_shield()).is_equal(150)
	_hero._tick_timed_flat_buffs(6.1)
	assert_int(_hero.get_total_shield()).is_equal(0)


func test_heal_and_power_skills() -> void:
	_hero._current_hp = 100.0
	_cast("sup_healing_ground")
	assert_float(_hero.get_current_hp()).is_equal_approx(160.0, 0.01)
	_hero._skill_cooldown_timers[0].stop()
	_cast("sup_arcane_conduit")
	assert_float(_hero.get_effective_stat(&"physical_attack")).is_equal_approx(130.0, 0.01)
	_hero._tick_timed_flat_buffs(3.1)
	assert_float(_hero.get_effective_stat(&"physical_attack")).is_equal_approx(100.0, 0.01)


func test_rally_reaches_the_towers_around_the_hero() -> void:
	_cast("sup_rally")
	var sent: Array = (_spy.emissions["hero_towers_rallied"] as Array)[0]
	assert_that(sent[0]).is_equal(_hero.global_position)
	assert_float(sent[1]).is_equal_approx(4.0 * GGrid.get_cell_size(), 0.01)
	assert_float(sent[2]).is_equal_approx(0.2, 0.001)


func test_every_catalogued_skill_does_something_and_says_so() -> void:
	for id: StringName in GGameDataRegistry.get_all_skill_definitions():
		var skill: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(id)
		assert_array(skill.effect_data.validate()).override_failure_message("%s: %s" % [id, skill.effect_data.validate()]).is_empty()
		var text: String = SkillEffectText.describe_delivery(skill.effect_data)
		assert_str(text).override_failure_message("%s has no effect text" % id).is_not_empty()
		assert_bool(text.contains("SKILL_")).override_failure_message("%s: untranslated %s" % [id, text]).is_false()


func test_every_skill_look_plays_and_frees_itself() -> void:
	for id: StringName in GGameDataRegistry.get_all_skill_definitions():
		var fx := HeroSkillEffect.new()
		add_child(fx)
		fx.setup(GGameDataRegistry.get_skill_definition(id).effect_data, Vector2(120.0, 30.0), 64.0,
				func() -> Vector2: return Vector2.ZERO, func() -> bool: return false)
		fx._process(0.1)
		assert_bool(fx.is_queued_for_deletion()).is_false()
		fx._process(20.0)
		assert_bool(fx.is_queued_for_deletion()).override_failure_message(String(id)).is_true()

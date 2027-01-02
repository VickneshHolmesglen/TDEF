extends GdUnitTestSuite

## Unit tests for the two hero skills added 2026-12-08: Dash Strike (dash
## delivery) and Warding Stone (ward delivery), their content, validation,
## player-facing text and effect nodes.

const DASH_ID: StringName = &"phys_dash_strike"
const WARD_ID: StringName = &"sup_warding_stone"

var _hero: Hero
var _hits: Array[HeroSkillAttackEvent] = []
var _dashes: Array[Vector2] = []
var _wards_planted: Array[float] = []


func before_test() -> void:
	_hero = Hero.new()
	add_child(_hero)
	_hero._base_stats[&"physical_attack"] = 100.0
	_hero._base_stats[&"magic_attack"] = 100.0
	_hero._base_stats[&"attack_range"] = 220.0
	_hero.global_position = GGrid.cell_to_world(Vector2i(0, 0))
	_hits.clear()
	_dashes.clear()
	_wards_planted.clear()
	GEventBus.hero_skill_attacked.connect(_record)
	GEventBus.hero_dashed.connect(_record_dash)
	GEventBus.hero_ward_planted.connect(_record_ward.unbind(2))


func after_test() -> void:
	GEventBus.hero_skill_attacked.disconnect(_record)
	GEventBus.hero_dashed.disconnect(_record_dash)
	GEventBus.hero_ward_planted.disconnect(_record_ward.unbind(2))
	if _hero != null and is_instance_valid(_hero):
		_hero.free()
	_hero = null


func _record(payload: HeroSkillAttackEvent) -> void:
	_hits.append(payload)


func _record_dash(from_position: Vector2, to_position: Vector2) -> void:
	_dashes.append(from_position)
	_dashes.append(to_position)


func _record_ward(_ward_position: Vector2, radius: float, duration: float, pulse_interval: float) -> void:
	_wards_planted.append_array([radius, duration, pulse_interval])


func _cache(entity_id: int, cell: Vector2i, path_step: int = 0) -> void:
	_hero._monster_cache[entity_id] = {"cell": cell, "hp": 100.0, "monster_id": &"goblin", "tier": 0,
		"path_step": path_step, "armor": 0.0, "evasion": 0.0, "elemental_resistances": {}}


func _hit_ids() -> Array[int]:
	var ids: Array[int] = []
	for hit: HeroSkillAttackEvent in _hits:
		ids.append(hit.target_id)
	return ids


# --- Dash Strike -----------------------------------------------------------

func test_dash_strike_lunges_at_the_target_and_strikes_everything_on_the_line() -> void:
	var cell: float = GGrid.get_cell_size()
	_cache(1, Vector2i(3, 0), 5)   # priority target, 3 cells right
	_cache(2, Vector2i(1, 0))      # on the dash line
	_cache(3, Vector2i(1, 3))      # 3 cells off the line
	var start: Vector2 = _hero.global_position

	_hero._resolve_skill_hit(DASH_ID)

	var expected_travel: float = 3.0 * cell - Hero.DASH_HIT_HALF_WIDTH_CELLS * cell * 0.5
	assert_float(_hero.global_position.distance_to(start)).is_equal_approx(expected_travel, 0.5)
	assert_float(_hero.global_position.y).is_equal_approx(start.y, 0.5)
	assert_array(_hit_ids()).contains_exactly_in_any_order([1, 2])
	assert_int(_dashes.size()).is_equal(2)
	assert_vector(_dashes[0]).is_equal(start)


func test_dash_strike_hits_carry_the_skill_and_its_stun() -> void:
	_cache(1, Vector2i(2, 0))

	_hero._resolve_skill_hit(DASH_ID)

	assert_int(_hits.size()).is_equal(1)
	assert_str(String(_hits[0].skill_id)).is_equal(String(DASH_ID))
	assert_str(_hits[0].damage_type).is_equal("physical")
	var data: HeroSkillEffectResource = GGameDataRegistry.get_skill_definition(DASH_ID).effect_data
	assert_str(data.secondary_effect).is_equal("stun")


func test_dash_strike_with_no_target_follows_the_walk_input() -> void:
	var cell: float = GGrid.get_cell_size()
	var start: Vector2 = _hero.global_position
	_hero._input_direction = Vector2.DOWN

	_hero._resolve_skill_hit(DASH_ID)

	var reach: float = GGameDataRegistry.get_skill_definition(DASH_ID).effect_data.reach_cells * cell
	assert_float(_hero.global_position.y - start.y).is_equal_approx(reach, 0.5)
	assert_int(_hits.size()).is_equal(0)
	assert_int(_dashes.size()).is_equal(2)


func test_dash_strike_with_no_target_and_no_input_does_not_move() -> void:
	var start: Vector2 = _hero.global_position

	_hero._resolve_skill_hit(DASH_ID)

	assert_vector(_hero.global_position).is_equal(start)
	assert_int(_dashes.size()).is_equal(0)


# --- Warding Stone ---------------------------------------------------------

func test_warding_stone_strikes_monsters_in_reach_at_once() -> void:
	_cache(1, Vector2i(1, 1))   # ~1.4 cells away, inside the 2-cell ward
	_cache(2, Vector2i(5, 0))   # outside

	_hero._resolve_skill_hit(WARD_ID)

	assert_array(_hit_ids()).contains_exactly([1])
	assert_int(_hero.get_ward_count()).is_equal(1)
	assert_int(_wards_planted.size()).is_equal(3)
	assert_float(_wards_planted[0]).is_equal_approx(2.0 * GGrid.get_cell_size(), 0.01)


func test_warding_stone_pulses_five_times_over_its_life_then_ends() -> void:
	_cache(1, Vector2i(0, 1))
	_hero._resolve_skill_hit(WARD_ID)

	for i: int in 70:  # 7 s in 0.1 s frames; the ward lasts 6 s
		_hero._tick_wards(0.1)

	assert_int(_hits.size()).is_equal(5)  # at 0, 1.5, 3, 4.5 and 6 s
	assert_int(_hero.get_ward_count()).is_equal(0)


func test_warding_stone_stays_where_it_was_planted() -> void:
	_hero._resolve_skill_hit(WARD_ID)
	_hero.global_position = GGrid.cell_to_world(Vector2i(8, 8))
	_cache(1, Vector2i(0, 1))   # near the ward, far from the hero now
	_hits.clear()

	_hero._tick_wards(1.5)

	assert_array(_hit_ids()).contains_exactly([1])


func test_wards_are_dropped_when_every_monster_is_cleared() -> void:
	_hero._resolve_skill_hit(WARD_ID)

	_hero._on_monsters_cleared()

	assert_int(_hero.get_ward_count()).is_equal(0)


func test_a_monster_killed_mid_pulse_is_not_struck_again() -> void:
	_cache(1, Vector2i(0, 1))
	_cache(2, Vector2i(1, 0))
	var erase_other := func(_payload: HeroSkillAttackEvent) -> void:
		_hero._monster_cache.erase(2 if _payload.target_id == 1 else 1)
	GEventBus.hero_skill_attacked.connect(erase_other)

	_hero._resolve_skill_hit(WARD_ID)
	GEventBus.hero_skill_attacked.disconnect(erase_other)

	assert_int(_hits.size()).is_equal(1)


# --- Content, validation, text ---------------------------------------------

func test_both_skills_are_valid_openers_in_their_categories() -> void:
	var dash: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(DASH_ID)
	var ward: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(WARD_ID)
	assert_object(dash).is_not_null()
	assert_object(ward).is_not_null()
	assert_array(dash.validate()).is_empty()
	assert_array(ward.validate()).is_empty()
	assert_str(dash.category).is_equal("physical")
	assert_str(ward.category).is_equal("support")
	assert_str(dash.tier).is_equal("opener")
	assert_str(ward.tier).is_equal("opener")
	assert_object(dash.icon).is_not_null()
	assert_object(ward.icon).is_not_null()


func test_dash_and_ward_deliveries_need_their_parameters() -> void:
	var data := HeroSkillEffectResource.new()
	data.delivery = "dash"
	assert_bool(data.validate().is_empty()).is_false()
	data.reach_cells = 3.0
	assert_array(data.validate()).is_empty()
	data.delivery = "ward"
	assert_bool(data.validate().is_empty()).is_false()
	data.zone_duration = 5.0
	data.zone_pulse_interval = 1.0
	assert_array(data.validate()).is_empty()


func test_skill_text_describes_the_dash_and_the_ward() -> void:
	var dash: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(DASH_ID)
	var ward: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(WARD_ID)
	assert_str(SkillEffectText.describe_delivery(dash.effect_data)).contains("4 cells")
	assert_str(SkillEffectText.describe_delivery(ward.effect_data)).contains("6s")
	assert_str(SkillEffectText.describe_skill(ward)).contains("1.5s")
	var swing: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(&"phys_cleave")
	assert_str(SkillEffectText.describe_delivery(swing.effect_data)).contains("2.5 cells")


# --- Effect nodes ----------------------------------------------------------

func test_ward_effect_pulses_with_the_ward_and_frees_itself() -> void:
	var fx := HeroWardEffect.new()
	add_child(fx)
	fx.setup(128.0, 1.0, 0.5)
	assert_float(fx.get_pulse_progress()).is_equal_approx(0.0, 0.001)

	fx._process(0.6)
	assert_float(fx.get_pulse_progress()).is_equal_approx(0.1 / HeroWardEffect.PULSE_SECONDS, 0.001)
	fx._process(0.5)
	assert_bool(fx.is_queued_for_deletion()).is_true()


func test_dash_trail_frees_itself_after_its_life() -> void:
	var fx := HeroDashTrail.new()
	add_child(fx)
	fx.setup(Vector2(-200.0, 0.0))

	fx._process(HeroDashTrail.LIFE_SECONDS + 0.01)

	assert_bool(fx.is_queued_for_deletion()).is_true()

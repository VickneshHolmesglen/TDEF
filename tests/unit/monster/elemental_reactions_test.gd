## Elemental reactions (backlog 2026-12-13): Combust (burn + poison explode)
## and Shatter (a heavy hit on a chilled monster), resolved by
## MonsterManager._on_tower_attacked_status, plus the ElementalReactionVfx.
## Fixture mirrors monster_status_effect_test.gd.
extends GdUnitTestSuite

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(int(pos.x / 64.0), int(pos.y / 64.0))

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(2, 0)]


const SPAWN_CELL := Vector2i(0, 0)

var _mm: MonsterManager
var _reactions: Array[StringName] = []


func _on_reaction(reaction: StringName, _pos: Vector2, _entity_id: int) -> void:
	_reactions.append(reaction)


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_reactions.clear()
	GEventBus.elemental_reaction.connect(_on_reaction)


func after_test() -> void:
	GEventBus.elemental_reaction.disconnect(_on_reaction)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(_mm)
	_mm.free()


func _spawn(id: StringName, base_hp: float) -> MonsterEntity:
	var res := MonsterResource.new()
	res.monster_id = id
	res.display_name = "Test Monster"
	res.tier = 0
	res.base_hp = base_hp
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	res.menagerie_attraction_drop_chance = 0.05
	_mm._resource_table[id] = res
	return _mm.spawn_monster(id, SPAWN_CELL, 1, 1)


## Tower hit on `entity` with the given damage and status.
func _hit(entity: MonsterEntity, damage: float, effect: String = "", value: float = 0.0,
		duration: float = 0.0, is_crit: bool = false) -> void:
	_mm._on_tower_attacked_status(1, entity.entity_id, damage, false, false, effect, value, duration, 0.0, is_crit)


func _count_effects(entity: MonsterEntity, effect_type: String) -> int:
	var n: int = 0
	for effect: ActiveStatusEffect in entity.active_status_effects:
		if effect.effect_type == effect_type:
			n += 1
	return n


func test_combust_burn_on_poisoned_monster_explodes_and_uses_up_poison() -> void:
	var m := _spawn(&"goblin", 200.0)
	var max_hp: float = m.scaled_hp
	_hit(m, 0.0, "poison", 0.08, 4.0)
	var fuel: float = 0.08 * max_hp

	_hit(m, 0.0, "burn", 0.05, 3.0)

	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_COMBUST])
	assert_float(m.current_hp).is_equal_approx(max_hp - fuel * MonsterManager.COMBUST_FUEL_MULT, 0.01)
	assert_int(_count_effects(m, "poison")).is_equal(0)
	assert_int(_count_effects(m, "burn")).is_equal(1)


func test_combust_poison_on_burning_monster_also_explodes() -> void:
	var m := _spawn(&"goblin", 200.0)
	_hit(m, 0.0, "burn", 0.05, 3.0)

	_hit(m, 0.0, "poison", 0.08, 4.0)

	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_COMBUST])
	assert_int(_count_effects(m, "poison")).is_equal(0)


func test_combust_splashes_neighbours_in_radius_only() -> void:
	var m := _spawn(&"goblin", 200.0)
	var near := _spawn(&"goblin_b", 200.0)
	var far := _spawn(&"goblin_c", 200.0)
	near.global_position = m.global_position + Vector2(64.0, 0.0)
	far.global_position = m.global_position + Vector2(64.0 * 4.0, 0.0)
	var burst: float = 0.08 * m.scaled_hp * MonsterManager.COMBUST_FUEL_MULT
	_hit(m, 0.0, "poison", 0.08, 4.0)

	_hit(m, 0.0, "burn", 0.05, 3.0)

	assert_float(near.current_hp).is_equal_approx(near.scaled_hp - burst * MonsterManager.COMBUST_SPLASH_SHARE, 0.01)
	assert_float(far.current_hp).is_equal(far.scaled_hp)


func test_combust_needs_both_statuses() -> void:
	var m := _spawn(&"goblin", 200.0)

	_hit(m, 0.0, "burn", 0.05, 3.0)
	_hit(m, 0.0, "burn", 0.05, 3.0)

	assert_array(_reactions).is_empty()
	assert_float(m.current_hp).is_equal(m.scaled_hp)


func test_shatter_heavy_hit_on_chilled_monster_deals_bonus_and_breaks_chill() -> void:
	var m := _spawn(&"goblin", 200.0)
	_hit(m, 1.0, "slow", 0.3, 3.0)
	var heavy: float = m.scaled_hp * 0.15

	_hit(m, heavy)

	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_SHATTER])
	assert_float(m.current_hp).is_equal_approx(m.scaled_hp - heavy * MonsterManager.SHATTER_BONUS_SHARE, 0.01)
	assert_int(m.active_slow_effects.size()).is_equal(0)


func test_shatter_light_hit_keeps_the_chill() -> void:
	var m := _spawn(&"goblin", 200.0)
	_hit(m, 1.0, "slow", 0.3, 3.0)

	_hit(m, m.scaled_hp * 0.02)

	assert_array(_reactions).is_empty()
	assert_int(m.active_slow_effects.size()).is_equal(1)


func test_shatter_crit_counts_as_heavy() -> void:
	var m := _spawn(&"goblin", 200.0)
	_hit(m, 1.0, "slow", 0.3, 3.0)

	_hit(m, 4.0, "", 0.0, 0.0, true)

	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_SHATTER])


func test_shatter_frost_hit_never_shatters_its_own_fresh_chill() -> void:
	var m := _spawn(&"goblin", 200.0)

	_hit(m, m.scaled_hp * 0.5, "slow", 0.3, 3.0)

	assert_array(_reactions).is_empty()
	assert_int(m.active_slow_effects.size()).is_equal(1)


func test_shatter_tar_pit_slow_does_not_count_as_chill() -> void:
	var m := _spawn(&"goblin", 200.0)
	_mm.apply_zone_slow(m.entity_id, &"tar_pit", 0.45, 0.6)

	_hit(m, m.scaled_hp * 0.5)

	assert_array(_reactions).is_empty()
	assert_int(m.active_slow_effects.size()).is_equal(1)


func test_is_heavy_hit_threshold() -> void:
	assert_bool(MonsterManager.is_heavy_hit(20.0, 200.0, false)).is_true()
	assert_bool(MonsterManager.is_heavy_hit(19.0, 200.0, false)).is_false()
	assert_bool(MonsterManager.is_heavy_hit(1.0, 200.0, true)).is_true()


func test_reaction_vfx_shows_reaction_and_frees_after_lifetime() -> void:
	var fx := ElementalReactionVfx.new()
	add_child(fx)
	fx.setup(MonsterManager.REACTION_SHATTER)

	assert_str(String(fx.get_reaction())).is_equal("shatter")
	assert_object(ElementalReactionVfx.color_for(MonsterManager.REACTION_SHATTER)).is_equal(ElementalReactionVfx.SHATTER_ICE)
	assert_object(ElementalReactionVfx.color_for(MonsterManager.REACTION_COMBUST)).is_equal(ElementalReactionVfx.COMBUST_FIRE)
	fx._process(ElementalReactionVfx.LIFETIME + 0.01)
	assert_bool(fx.is_queued_for_deletion()).is_true()
	remove_child(fx)
	fx.free()


# --- Slice 2: hero skill statuses trigger reactions too ---------------------

## Hero skill hit on `entity` with a shipped skill (secondary effect read from its definition).
func _skill_hit(entity: MonsterEntity, skill_id: StringName, power: float, is_crit: bool = false) -> void:
	var payload := HeroSkillAttackEvent.new()
	payload.skill_id = skill_id
	payload.target_id = entity.entity_id
	payload.skill_power = power
	payload.skill_power_coefficient = 1.0
	payload.is_crit = is_crit
	payload.crit_multiplier_effective = 2.0
	_mm._on_hero_skill_attacked_status(payload)


func test_reactions_hero_poison_nova_on_burning_monster_combusts() -> void:
	var m := _spawn(&"goblin", 200.0)
	_hit(m, 0.0, "burn", 0.05, 3.0)

	_skill_hit(m, &"elem_poison_nova", 1.0)

	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_COMBUST])
	assert_int(_count_effects(m, "poison")).is_equal(0)
	assert_float(m.current_hp).is_less(m.scaled_hp)


func test_reactions_hero_firestorm_on_poisoned_monster_combusts() -> void:
	var m := _spawn(&"goblin", 200.0)
	_hit(m, 0.0, "poison", 0.08, 4.0)

	_skill_hit(m, &"elem_firestorm", 1.0)

	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_COMBUST])
	assert_int(_count_effects(m, "burn")).is_equal(1)


func test_reactions_hero_heavy_skill_on_chilled_monster_shatters() -> void:
	var m := _spawn(&"goblin", 200.0)
	_skill_hit(m, &"elem_frostbolt", 1.0)
	var heavy: float = m.scaled_hp * 0.2

	_skill_hit(m, &"elem_frostbolt", heavy)

	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_SHATTER])
	assert_float(m.current_hp).is_equal_approx(m.scaled_hp - heavy * MonsterManager.SHATTER_BONUS_SHARE, 0.01)
	# Shatter breaks every frost chill, the shattering skill's own fresh slow included (same as towers).
	assert_int(m.active_slow_effects.size()).is_equal(0)


func test_reactions_hero_frostbolt_never_shatters_its_own_fresh_chill() -> void:
	var m := _spawn(&"goblin", 200.0)

	_skill_hit(m, &"elem_frostbolt", m.scaled_hp)

	assert_array(_reactions).is_empty()
	assert_int(m.active_slow_effects.size()).is_equal(1)


func test_reactions_hero_skill_hit_estimate_applies_crit() -> void:
	var payload := HeroSkillAttackEvent.new()
	payload.skill_power = 40.0
	payload.skill_power_coefficient = 1.5
	payload.crit_multiplier_effective = 2.0

	assert_float(MonsterManager.hero_skill_hit_estimate(payload)).is_equal(60.0)
	payload.is_crit = true
	assert_float(MonsterManager.hero_skill_hit_estimate(payload)).is_equal(120.0)


# --- Slice 3: Scald (burn on a chilled monster) -----------------------------

func test_scald_burn_on_chilled_monster_bursts_and_breaks_chill() -> void:
	# Arrange
	var m := _spawn(&"goblin", 200.0)
	_hit(m, 1.0, "slow", 0.3, 3.0)
	var fuel: float = 0.05 * m.scaled_hp
	# Act
	_hit(m, 0.0, "burn", 0.05, 3.0)
	# Assert
	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_SCALD])
	assert_float(m.current_hp).is_equal_approx(m.scaled_hp - fuel * MonsterManager.SCALD_FUEL_MULT, 0.01)
	assert_int(m.active_slow_effects.size()).is_equal(0)
	assert_int(_count_effects(m, "burn")).is_equal(1)


func test_scald_splashes_neighbours_within_one_cell_only() -> void:
	# Arrange
	var m := _spawn(&"goblin", 200.0)
	var near := _spawn(&"goblin_b", 200.0)
	var far := _spawn(&"goblin_c", 200.0)
	near.global_position = m.global_position + Vector2(60.0, 0.0)
	far.global_position = m.global_position + Vector2(64.0 * 2.0, 0.0)
	_hit(m, 1.0, "slow", 0.3, 3.0)
	var burst: float = 0.05 * m.scaled_hp * MonsterManager.SCALD_FUEL_MULT
	# Act
	_hit(m, 0.0, "burn", 0.05, 3.0)
	# Assert
	assert_float(near.current_hp).is_equal_approx(near.scaled_hp - burst * MonsterManager.SCALD_SPLASH_SHARE, 0.01)
	assert_float(far.current_hp).is_equal(far.scaled_hp)


func test_scald_heavy_burning_hit_on_chilled_monster_shatters_instead() -> void:
	# Arrange
	var m := _spawn(&"goblin", 200.0)
	_hit(m, 1.0, "slow", 0.3, 3.0)
	# Act
	_hit(m, m.scaled_hp * 0.2, "burn", 0.05, 3.0)
	# Assert
	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_SHATTER])


func test_scald_tar_pit_slow_does_not_scald() -> void:
	# Arrange
	var m := _spawn(&"goblin", 200.0)
	_mm.apply_zone_slow(m.entity_id, &"tar_pit", 0.45, 0.6)
	# Act
	_hit(m, 0.0, "burn", 0.05, 3.0)
	# Assert
	assert_array(_reactions).is_empty()


func test_scald_hero_firestorm_on_chilled_monster_scalds() -> void:
	# Arrange
	var m := _spawn(&"goblin", 200.0)
	_hit(m, 1.0, "slow", 0.3, 3.0)
	# Act
	_skill_hit(m, &"elem_firestorm", 1.0)
	# Assert
	assert_array(_reactions).contains_exactly([MonsterManager.REACTION_SCALD])
	assert_int(m.active_slow_effects.size()).is_equal(0)


func test_scald_vfx_uses_steam_colour_and_frees() -> void:
	# Arrange
	var fx := ElementalReactionVfx.new()
	add_child(fx)
	# Act
	fx.setup(MonsterManager.REACTION_SCALD)
	fx._process(ElementalReactionVfx.LIFETIME * 0.5)
	# Assert
	assert_object(ElementalReactionVfx.color_for(MonsterManager.REACTION_SCALD)).is_equal(ElementalReactionVfx.SCALD_STEAM)
	fx._process(ElementalReactionVfx.LIFETIME)
	assert_bool(fx.is_queued_for_deletion()).is_true()
	remove_child(fx)
	fx.free()


func test_reaction_hint_names_reactions_per_status() -> void:
	# Assert
	assert_str(PlanningCluster.reaction_hint("burn")).contains("Scald")
	assert_str(PlanningCluster.reaction_hint("burn")).contains("Combust")
	assert_str(PlanningCluster.reaction_hint("poison")).contains("Combust")
	assert_str(PlanningCluster.reaction_hint("slow")).contains("Shatter")
	assert_str(PlanningCluster.reaction_hint("damage_buff")).is_empty()


## The boss's death ends the wave at once, and no tick follows to hand out kills.
func test_boss_finished_by_a_reaction_still_counts_as_killed() -> void:
	# Arrange
	var end_wave: Callable = func(_id: int, _boss: StringName, _wave: int, cause: String) -> void:
		if cause == "killed":
			_mm._on_wave_completed(1, 0, false)
	var kills: Array[String] = []
	var note: Callable = func(event: MonsterDiedEvent) -> void: kills.append(event.kill_source)
	GEventBus.boss_died.connect(end_wave)
	GEventBus.monster_died.connect(note)
	var boss: MonsterEntity = _spawn(&"boss", 1000.0)
	boss.resource.tier = 2
	_hit(boss, 1.0, "poison", 0.5, 5.0)
	boss.current_hp = 1.0
	# Act
	_hit(boss, 1.0, "burn", 0.1, 3.0)
	GEventBus.boss_died.disconnect(end_wave)
	GEventBus.monster_died.disconnect(note)
	# Assert
	assert_array(_reactions).contains([MonsterManager.REACTION_COMBUST])
	assert_array(kills).contains(["tower"])


## Damage types of the numbers asked for while `action` runs, in order.
func _number_types_during(action: Callable) -> Array[StringName]:
	var types: Array[StringName] = []
	var note := func(number: DamageNumberEvent) -> void:
		types.append(number.damage_type)
	GEventBus.monster_damage_number_requested.connect(note)
	action.call()
	GEventBus.monster_damage_number_requested.disconnect(note)
	return types


func test_reaction_and_rupture_numbers_carry_their_damage_type() -> void:
	var m := _spawn(&"goblin", 2000.0)
	_hit(m, 1.0, "slow", 0.3, 3.0)
	assert_array(_number_types_during(func() -> void: _hit(m, m.scaled_hp * 0.15))).is_equal([&"ice"])

	_hit(m, 0.0, "poison", 0.02, 4.0)
	assert_array(_number_types_during(func() -> void: _hit(m, 0.0, "burn", 0.01, 3.0))).is_equal([&"fire"])

	assert_array(_number_types_during(func() -> void:
		_mm.apply_bleed(m.entity_id, 0.001, 8.0, MonsterManager.BLEED_MAX_STACKS, true))).is_equal([&"bleed"])


func test_direct_hit_number_carries_the_element_of_the_hit() -> void:
	var m := _spawn(&"goblin", 200.0)
	_mm.tower_element_source = func(_tower_id: int) -> StringName: return &"poison"
	var ev := MonsterDamageTaken.new()
	ev.entity_id = m.entity_id
	ev.amount = 5
	ev.source_type = MonsterDamageTaken.Source.TOWER
	_mm._on_monster_damage_taken(ev)

	assert_array(_number_types_during(_mm._pass1_damage)).is_equal([&"poison"])

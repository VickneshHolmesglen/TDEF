extends GdUnitTestSuite

## S3-04 unit tests — Damage & Status system.
## Covers AC-1 through AC-14 (D1/D2/D3 formulas + architectural invariants).

var _ds: DamageStatus
var _spy: EventBusSpy


func before_test() -> void:
	_ds = DamageStatus.new()
	add_child(_ds)  # Required: async handlers call get_tree()
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.monster_damage_taken)
	_spy.watch(GEventBus.hero_healed)


func after_test() -> void:
	_spy.disconnect_all()
	_spy = null
	if is_instance_valid(_ds):
		_ds.queue_free()
		await get_tree().process_frame
	_ds = null


# ---------------------------------------------------------------------------
# AC-1: D1 no armor — floor(47.3) = 47
# ---------------------------------------------------------------------------
func test_d1_no_armor_floors_raw_damage() -> void:
	_ds._on_tower_attacked(0, 1, 47.3, false, false, "", 0.0, 0.0, 0.0, false)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	assert_int(emissions.size()).is_equal(1)
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	assert_int(payload.amount).is_equal(47)
	assert_int(payload.entity_id).is_equal(1)
	assert_int(payload.source_type).is_equal(0)
	assert_bool(payload.is_crit).is_false()
	assert_int(payload.hero_bonus_tier).is_equal(0)


# ---------------------------------------------------------------------------
# AC-2: D1 armored — floor(80.7 × 0.50) = floor(40.35) = 40
# ---------------------------------------------------------------------------
func test_d1_armored_applies_50_percent_mitigation() -> void:
	_ds._on_tower_attacked(0, 1, 80.7, false, true, "", 0.0, 0.0, 0.0, false)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	assert_int(emissions.size()).is_equal(1)
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	assert_int(payload.amount).is_equal(40)


# AC-2 edge case: floor(2.5)=2 — distinguishes floori from roundi
func test_d1_armored_floor_not_round_on_half_value() -> void:
	_ds._on_tower_attacked(0, 1, 5.0, false, true, "", 0.0, 0.0, 0.0, false)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	assert_int(payload.amount).is_equal(2)  # floor(2.5)=2, not round(2.5)=3


# ---------------------------------------------------------------------------
# AC-3: D1 ELITE target — hero_bonus_tier irrelevant to tower pipeline
# Proof is structural: _on_tower_attacked has no tier parameter, so monster
# tier cannot influence tower damage. hero_bonus_tier=0 on the payload IS the
# invariant being validated here — hero_bonus_tier has no tower-pipeline
# equivalent at all. is_crit is asserted separately below as a simple
# passthrough check (Tower Stats System Phase 1, 2026-08-16: is_crit is now a
# real forwarded parameter, not a hardcoded value — this call passes false in,
# so false out is the correct passthrough, not a structural invariant).
# ---------------------------------------------------------------------------
func test_d1_elite_target_does_not_affect_tower_pipeline() -> void:
	_ds._on_tower_attacked(0, 1, 80.7, false, false, "", 0.0, 0.0, 0.0, false)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	assert_int(payload.amount).is_equal(80)
	assert_int(payload.hero_bonus_tier).is_equal(0)
	assert_bool(payload.is_crit).is_false()


# ---------------------------------------------------------------------------
# AC-4: Zero-damage guard — floor(0.9) = 0 → NOT emitted
# ---------------------------------------------------------------------------
func test_d1_zero_final_damage_suppresses_emission() -> void:
	_ds._on_tower_attacked(0, 1, 0.9, false, false, "", 0.0, 0.0, 0.0, false)
	await get_tree().process_frame

	assert_bool(_spy.was_emitted("monster_damage_taken")).is_false()


# ---------------------------------------------------------------------------
# AC-5: D2 STANDARD no crit — floor(100 × 1.0 × 1.0) = 100
# ---------------------------------------------------------------------------
func test_d2_standard_no_crit_returns_base_damage() -> void:
	var ev := HeroAutoAttackEvent.new()
	ev.base_damage = 100.0
	ev.is_crit = false
	ev.target_id = 5
	ev.crit_multiplier_effective = 1.0
	ev.hero_lifesteal_fraction = 0.0
	ev.hero_bonus_tier = 0

	_ds._on_hero_auto_attacked(ev)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	assert_int(emissions.size()).is_equal(1)
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	# ±5% combat variance (Hero Combat & Stats Redesign, 2026-09-18): floor(100*0.95)=95, floor(100*1.05)=105
	assert_int(payload.amount).is_between(95, 105)
	assert_int(payload.source_type).is_equal(1)
	assert_bool(payload.is_crit).is_false()
	assert_int(payload.hero_bonus_tier).is_equal(0)


# ---------------------------------------------------------------------------
# AC-6: D2 ELITE no crit — floor(100 × 1.5) = 150
# ---------------------------------------------------------------------------
func test_d2_elite_bonus_applies_1_5_multiplier() -> void:
	var ev := HeroAutoAttackEvent.new()
	ev.base_damage = 100.0
	ev.is_crit = false
	ev.target_id = 5
	ev.crit_multiplier_effective = 1.0
	ev.hero_lifesteal_fraction = 0.0
	ev.hero_bonus_tier = 1

	_ds._on_hero_auto_attacked(ev)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	# ±5% combat variance: floor(150*0.95)=142, floor(150*1.05)=157
	assert_int(payload.amount).is_between(142, 157)
	assert_int(payload.hero_bonus_tier).is_equal(1)


# ---------------------------------------------------------------------------
# AC-7: D2 ELITE + crit — floor(100 × 1.5 × 1.75) = floor(262.5) = 262
# ---------------------------------------------------------------------------
func test_d2_elite_crit_returns_262() -> void:
	var ev := HeroAutoAttackEvent.new()
	ev.base_damage = 100.0
	ev.is_crit = true
	ev.target_id = 5
	ev.crit_multiplier_effective = 1.75
	ev.hero_lifesteal_fraction = 0.0
	ev.hero_bonus_tier = 1

	_ds._on_hero_auto_attacked(ev)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	# ±5% combat variance: floor(262*0.95)=248, floor(262*1.05)=275
	assert_int(payload.amount).is_between(248, 275)
	assert_bool(payload.is_crit).is_true()


# ---------------------------------------------------------------------------
# AC-8: D2 STANDARD + crit — floor(100 × 1.0 × 1.75) = 175
# ---------------------------------------------------------------------------
func test_d2_standard_crit_returns_175() -> void:
	var ev := HeroAutoAttackEvent.new()
	ev.base_damage = 100.0
	ev.is_crit = true
	ev.target_id = 5
	ev.crit_multiplier_effective = 1.75
	ev.hero_lifesteal_fraction = 0.0
	ev.hero_bonus_tier = 0

	_ds._on_hero_auto_attacked(ev)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	# ±5% combat variance: floor(175*0.95)=166, floor(175*1.05)=183
	assert_int(payload.amount).is_between(166, 183)


# AC-7 edge case (story-specified): base=100, ELITE, crit_mult=3.25 → floor(487.5) = 487
func test_d2_elite_max_crit_returns_487() -> void:
	var ev := HeroAutoAttackEvent.new()
	ev.base_damage = 100.0
	ev.is_crit = true
	ev.target_id = 5
	ev.crit_multiplier_effective = 3.25
	ev.hero_lifesteal_fraction = 0.0
	ev.hero_bonus_tier = 1

	_ds._on_hero_auto_attacked(ev)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	# floor(100 × 1.50 × 3.25) = floor(487.5) = 487; ±5% combat variance:
	# floor(487*0.95)=462, floor(487*1.05)=511
	assert_int(payload.amount).is_between(462, 511)


# D2 zero-damage guard — hero pipeline counterpart to AC-4
func test_d2_zero_base_damage_suppresses_emission() -> void:
	var ev := HeroAutoAttackEvent.new()
	ev.base_damage = 0.5
	ev.is_crit = false
	ev.target_id = 5
	ev.crit_multiplier_effective = 1.0
	ev.hero_lifesteal_fraction = 0.0
	ev.hero_bonus_tier = 0

	_ds._on_hero_auto_attacked(ev)
	await get_tree().process_frame

	assert_bool(_spy.was_emitted("monster_damage_taken")).is_false()


# ---------------------------------------------------------------------------
# AC-9 to AC-11 exercise a real outgoing hit instead of seeding a private
# dictionary. Each receipt can be consumed exactly once.
func _auto_hit(fraction: float) -> MonsterDamageTaken:
	var attack: HeroAutoAttackEvent = HeroAutoAttackEvent.new()
	attack.base_damage = 100.0
	attack.target_id = 42
	attack.hero_lifesteal_fraction = fraction
	_ds._on_hero_auto_attacked(attack)
	await get_tree().process_frame
	var emissions: Array = _spy.emissions.get("monster_damage_taken", [])
	assert_int(emissions.size()).is_equal(1)
	return emissions[0][0] as MonsterDamageTaken


func test_lifesteal_emits_hero_healed_with_correct_amount() -> void:
	var hit: MonsterDamageTaken = await _auto_hit(0.20)
	hit.hp_resolved.emit(150.0)
	hit.hp_resolved.emit(150.0)
	assert_int(_spy.count("hero_healed")).is_equal(1)
	assert_int(_spy.emissions["hero_healed"][0][0] as int).is_equal(30)


func test_lifesteal_suppressed_when_heal_rounds_to_zero() -> void:
	var hit: MonsterDamageTaken = await _auto_hit(0.10)
	hit.hp_resolved.emit(2.0)
	assert_bool(_spy.was_emitted("hero_healed")).is_false()
	assert_bool(hit.hp_resolved.has_connections()).is_false()


func test_lifesteal_zero_fraction_skips_pending_registration() -> void:
	var hit: MonsterDamageTaken = await _auto_hit(0.0)
	assert_bool(hit.hp_resolved.has_connections()).is_false()
	assert_bool(_spy.was_emitted("hero_healed")).is_false()
	assert_int(hit.amount).is_between(95, 105)


# ---------------------------------------------------------------------------
# AC-12: is_instance_valid guard — freed node emits nothing after await
# ---------------------------------------------------------------------------
func test_freed_node_emits_no_signal_after_frame_boundary() -> void:
	_ds._on_tower_attacked(0, 1, 50.0, false, false, "", 0.0, 0.0, 0.0, false)  # coroutine suspends at await
	_ds.free()  # immediate free while coroutine is suspended
	_ds = null
	await get_tree().process_frame  # coroutine resumes: is_instance_valid(self) = false → returns

	assert_bool(_spy.was_emitted("monster_damage_taken")).is_false()


# ---------------------------------------------------------------------------
# AC-13: only the exact resolved attack can trigger a synchronous heal.
func test_hero_healed_is_synchronous_from_resolved_hit() -> void:
	var hit: MonsterDamageTaken = await _auto_hit(0.4)
	GEventBus.monster_hp_absorbed.emit(42, 900)
	assert_bool(_spy.was_emitted("hero_healed")).is_false()
	hit.hp_resolved.emit(100.0)
	assert_int(_spy.emissions["hero_healed"][0][0] as int).is_equal(40)


# AC-14: a late receipt must never heal into the next wave.
func test_wave_completed_invalidates_outstanding_receipts() -> void:
	var hit: MonsterDamageTaken = await _auto_hit(0.30)
	_ds._on_wave_completed(1, 0, false)
	await get_tree().process_frame
	hit.hp_resolved.emit(100.0)
	assert_bool(_spy.was_emitted("hero_healed")).is_false()


func test_wave_completed_real_signal_wiring_survives_current_arity() -> void:
	var hit: MonsterDamageTaken = await _auto_hit(0.25)
	GEventBus.wave_completed.emit(1, 0, false)
	hit.hp_resolved.emit(80.0)
	assert_bool(_spy.was_emitted("hero_healed")).is_false()


func test_retry_invalidates_deferred_damage_before_entity_id_reuse() -> void:
	var attack: HeroAutoAttackEvent = HeroAutoAttackEvent.new()
	attack.base_damage = 100.0
	attack.target_id = 1
	_ds._on_hero_auto_attacked(attack)
	_ds._on_tower_attacked(1, 1, 100.0, false, false, "", 0.0, 0.0, 0.0, false)
	var skill: HeroSkillAttackEvent = HeroSkillAttackEvent.new()
	skill.target_id = 1
	skill.skill_power = 100.0
	skill.skill_power_coefficient = 1.0
	_ds._on_hero_skill_attacked(skill)
	_ds._on_mission_launched("the_gap", PackedStringArray(), 1)
	await get_tree().process_frame
	assert_bool(_spy.was_emitted("monster_damage_taken")).is_false()


# ---------------------------------------------------------------------------
# Hero Combat & Stats Redesign (2026-09-18): evasion / mitigation / variance
# static helpers, tested in isolation (pure functions, no node/tree needed).
# ---------------------------------------------------------------------------

func test_roll_evasion_zero_percent_never_evades() -> void:
	for i: int in range(100):
		assert_bool(DamageStatus._roll_evasion(0.0)).is_false()


func test_roll_evasion_one_hundred_percent_always_evades() -> void:
	for i: int in range(100):
		assert_bool(DamageStatus._roll_evasion(100.0)).is_true()


func test_roll_evasion_statistical_rate_within_tolerance() -> void:
	const SAMPLE_SIZE: int = 10000
	const EVASION_PERCENT: float = 30.0
	var evade_count: int = 0
	for i: int in range(SAMPLE_SIZE):
		if DamageStatus._roll_evasion(EVASION_PERCENT):
			evade_count += 1
	var observed_rate: float = float(evade_count) / float(SAMPLE_SIZE)
	assert_float(observed_rate).is_between(0.28, 0.32)


func test_resolve_target_mitigation_true_damage_type_bypasses_everything() -> void:
	var multiplier: float = DamageStatus._resolve_target_mitigation("true", 500.0, 0.9, 1)
	assert_float(multiplier).is_equal_approx(1.0, 0.0001)


func test_resolve_target_mitigation_physical_zero_armor_applies_no_mitigation() -> void:
	var multiplier: float = DamageStatus._resolve_target_mitigation("physical", 0.0, 0.0, 1)
	assert_float(multiplier).is_equal_approx(1.0, 0.0001)


func test_resolve_target_mitigation_physical_with_armor_worked_example() -> void:
	# Armor=50, hero_level=1 (hardcoded): mitigation% = 50/(50+50*1) = 0.5 -> multiplier = 0.5
	var multiplier: float = DamageStatus._resolve_target_mitigation("physical", 50.0, 0.0, 1)
	assert_float(multiplier).is_equal_approx(0.5, 0.0001)


func test_resolve_target_mitigation_physical_negative_armor_clamps_to_zero_not_inf() -> void:
	# Malformed/invalid negative armor (validate() is advisory, not enforced at
	# runtime) must degrade to "no mitigation" (multiplier = 1.0, same as
	# armor=0) instead of driving the denominator to 0/negative and producing
	# inf or NaN.
	var multiplier: float = DamageStatus._resolve_target_mitigation("physical", -50.0, 0.0, 1)
	assert_float(multiplier).is_equal_approx(1.0, 0.0001)
	assert_bool(is_inf(multiplier)).is_false()
	assert_bool(is_nan(multiplier)).is_false()


func test_resolve_target_mitigation_magic_uses_elemental_resist_directly() -> void:
	var multiplier: float = DamageStatus._resolve_target_mitigation("fire", 500.0, 0.4, 1)
	# damage_type != "physical"/"true" -> ignores target_armor entirely, uses
	# 1.0 - target_elemental_resist = 0.6
	assert_float(multiplier).is_equal_approx(0.6, 0.0001)


func test_apply_combat_variance_stays_within_five_percent_band() -> void:
	for i: int in range(1000):
		var result: float = DamageStatus._apply_combat_variance(100.0)
		assert_float(result).is_between(94.9, 105.1)


func test_d2_evasion_roll_suppresses_damage_entirely() -> void:
	var ev := HeroAutoAttackEvent.new()
	ev.base_damage = 100.0
	ev.is_crit = false
	ev.target_id = 5
	ev.crit_multiplier_effective = 1.0
	ev.hero_lifesteal_fraction = 0.0
	ev.hero_bonus_tier = 0
	ev.target_evasion = 100.0  # guaranteed miss

	_ds._on_hero_auto_attacked(ev)
	await get_tree().process_frame

	assert_bool(_spy.was_emitted("monster_damage_taken")).is_false()


func test_d2_physical_armor_reduces_damage() -> void:
	var ev := HeroAutoAttackEvent.new()
	ev.base_damage = 100.0
	ev.is_crit = false
	ev.target_id = 5
	ev.crit_multiplier_effective = 1.0
	ev.hero_lifesteal_fraction = 0.0
	ev.hero_bonus_tier = 0
	ev.damage_type = "physical"
	ev.target_armor = 50.0  # mitigation multiplier = 0.5 per the worked example above

	_ds._on_hero_auto_attacked(ev)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	# floor(100 * 0.5 * variance[0.95,1.05]) -> in [47, 52]
	assert_int(payload.amount).is_between(47, 52)


func test_d2_magic_damage_type_uses_elemental_resist_not_armor() -> void:
	var ev := HeroAutoAttackEvent.new()
	ev.base_damage = 100.0
	ev.is_crit = false
	ev.target_id = 5
	ev.crit_multiplier_effective = 1.0
	ev.hero_lifesteal_fraction = 0.0
	ev.hero_bonus_tier = 0
	ev.damage_type = "fire"
	ev.target_armor = 500.0  # must be ignored entirely for a non-physical damage_type
	ev.target_elemental_resist = 0.5

	_ds._on_hero_auto_attacked(ev)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	var payload: MonsterDamageTaken = emissions[0][0] as MonsterDamageTaken
	# floor(100 * 0.5 * variance[0.95,1.05]) -> in [47, 52] -- if target_armor
	# were wrongly consulted instead, this would be far lower.
	assert_int(payload.amount).is_between(47, 52)


func test_resolve_target_mitigation_physical_higher_hero_level_reduces_mitigation() -> void:
	# Armor=50: level 1 -> 50/(50+50)=0.5 mitigation -> multiplier 0.5.
	# level 2 -> 50/(50+100)=0.333 mitigation -> multiplier 0.667 (less mitigated).
	var level_one: float = DamageStatus._resolve_target_mitigation("physical", 50.0, 0.0, 1)
	var level_two: float = DamageStatus._resolve_target_mitigation("physical", 50.0, 0.0, 2)
	assert_float(level_one).is_equal_approx(0.5, 0.0001)
	assert_float(level_two).is_greater(level_one)


# ---------------------------------------------------------------------------
# Tower veterancy: the damage payload names the tower that dealt the hit.
# ---------------------------------------------------------------------------
func test_tower_hit_payload_carries_source_tower_id() -> void:
	_ds._on_tower_attacked(6, 1, 30.0, false, false, "", 0.0, 0.0, 0.0, false)
	await get_tree().process_frame

	var emissions: Array = _spy.emissions.get("monster_damage_taken", []) as Array
	assert_int(emissions.size()).is_equal(1)
	assert_int((emissions[0][0] as MonsterDamageTaken).source_tower_id).is_equal(6)

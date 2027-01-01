extends GdUnitTestSuite

## The hero's skill looks (2026-12-30): thrown and falling balls, the ice wave,
## forked lightning and the marks they leave.

const AIM := Vector2(180.0, 40.0)

var _landings: int = 0


func after_test() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)


func _effect(id: StringName) -> HeroSkillEffectResource:
	return GGameDataRegistry.get_skill_definition(id).effect_data


func _cast(id: StringName) -> HeroSkillEffect:
	_landings = 0
	var fx: HeroSkillEffect = auto_free(HeroSkillEffect.new())
	add_child(fx)
	fx.set_process(false)
	fx.landed.connect(func() -> void: _landings += 1)
	fx.setup(_effect(id), AIM, 64.0, func() -> Vector2: return Vector2.ZERO, func() -> bool: return false)
	return fx


func test_a_thrown_fireball_lands_once_after_its_flight() -> void:
	var fx: HeroSkillEffect = _cast(&"elem_firestorm")
	fx._process(HeroSkillEffect.THROW_SECONDS * 0.5)
	assert_int(_landings).is_equal(0)
	fx._process(HeroSkillEffect.THROW_SECONDS * 0.6)
	fx._process(0.05)
	assert_int(_landings).is_equal(1)
	assert_bool(fx.is_queued_for_deletion()).is_false()


func test_the_ball_flies_from_the_hand_or_the_sky_to_the_spot() -> void:
	var thrown: HeroSkillEffect = _cast(&"elem_firestorm")
	assert_vector(thrown._ball_at(AIM, 0.0)).is_equal(Vector2(0.0, -HeroSkillEffect.CHEST_PX))
	assert_vector(thrown._ball_at(AIM, 1.0)).is_equal_approx(AIM, Vector2.ONE * 0.01)
	var meteor: HeroSkillEffect = _cast(&"sup_meteor_call")
	assert_vector(meteor._ball_at(AIM, 0.0)).is_equal(AIM + HeroSkillEffect.SKY)
	assert_vector(meteor._ball_at(AIM, 1.0)).is_equal_approx(AIM, Vector2.ONE * 0.01)


func test_reduce_motion_throws_nothing() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	var fx: HeroSkillEffect = _cast(&"sup_meteor_call")
	fx._process(0.01)
	assert_int(_landings).is_equal(1)
	var bolt: HeroSkillEffect = _cast(&"elem_arc_lightning")
	var before: PackedVector2Array = bolt._bolt
	bolt._process(HeroSkillEffect.REJAG_SECONDS * 2.0)
	assert_array(bolt._bolt).is_equal(before)


func test_absolute_zero_grows_crystals_inside_its_reach() -> void:
	var fx: HeroSkillEffect = _cast(&"elem_absolute_zero")
	assert_int(fx._crystals.size()).is_greater(20)
	for crystal: Dictionary in fx._crystals:
		assert_float((crystal["at"] as Vector2).length()).is_less(3.5 * 64.0 * 1.05)
	fx._process(0.1)
	assert_int(_landings).is_equal(1)


func test_only_lightning_forks() -> void:
	assert_array(_cast(&"elem_arc_lightning")._forks).is_not_empty()
	assert_array(_cast(&"rng_ricochet_bolt")._forks).is_empty()


func test_twigs_start_on_the_bolt() -> void:
	var bolt: PackedVector2Array = ChainLightningVfx.jagged(Vector2.ZERO, Vector2(200.0, 0.0), 9.0)
	assert_vector(bolt[0]).is_equal(Vector2.ZERO)
	assert_vector(bolt[-1]).is_equal_approx(Vector2(200.0, 0.0), Vector2.ONE * 0.01)
	var twigs: Array[PackedVector2Array] = ChainLightningVfx.forks(bolt)
	assert_bool(bolt.has(twigs[0][0])).is_true()
	assert_array(ChainLightningVfx.forks(PackedVector2Array([Vector2.ZERO, Vector2.ONE]))).is_empty()


func test_a_cast_marks_the_ground_by_its_element() -> void:
	var kinds: Dictionary[StringName, ShotMarks.Kind] = {
		&"elem_firestorm": ShotMarks.Kind.BURN, &"elem_absolute_zero": ShotMarks.Kind.FROST,
		&"elem_poison_nova": ShotMarks.Kind.SPLAT, &"rng_explosive_shot": ShotMarks.Kind.HOLE,
		&"elem_arc_lightning": ShotMarks.Kind.BURN, &"rng_ricochet_bolt": ShotMarks.Kind.NONE,
		&"phys_cleave": ShotMarks.Kind.NONE, &"sup_healing_ground": ShotMarks.Kind.NONE,
	}
	for id: StringName in kinds:
		assert_int(HeroSkillEffect.mark_kind(_effect(id))).override_failure_message(String(id)).is_equal(kinds[id])

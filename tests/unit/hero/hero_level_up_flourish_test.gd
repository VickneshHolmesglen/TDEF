extends GdUnitTestSuite

## Level-up flourish (GDD hero.md Rule 32a): the heal, the XP progress event,
## the world effect's words and the cheer on the 3D model.

var _hero: Hero
var _progress: Array[Array] = []


func before_test() -> void:
	_progress.clear()
	_hero = auto_free(Hero.new()) as Hero
	add_child(_hero)
	_hero.apply_placeholder_base_stats()
	_hero._phase = Hero.HeroPhase.COMBAT
	GEventBus.hero_xp_progress_changed.connect(_record)


func after_test() -> void:
	GEventBus.hero_xp_progress_changed.disconnect(_record)


func _record(level: int, xp: int, needed: int) -> void:
	_progress.append([level, xp, needed])


func test_hero_level_up_in_a_fight_heals_a_share_of_max_hp() -> void:
	_hero._current_hp = 100.0
	_hero._grant_xp(Hero._xp_required_for_level(2))
	var healed: int = roundi(_hero.get_max_hp() * HeroTuning.load_default().level_up_heal_share)
	assert_float(_hero.get_current_hp()).is_equal(100.0 + healed)


func test_hero_level_up_never_heals_a_fallen_hero() -> void:
	_hero._phase = Hero.HeroPhase.DEAD
	_hero._current_hp = 0.0
	_hero._grant_xp(Hero._xp_required_for_level(2))
	assert_float(_hero.get_current_hp()).is_equal(0.0)


func test_hero_xp_grant_without_a_level_does_not_heal() -> void:
	_hero._current_hp = 100.0
	_hero._grant_xp(5)
	assert_float(_hero.get_current_hp()).is_equal(100.0)
	assert_array(_progress).is_equal([[1, 5, Hero._xp_required_for_level(2)]])


func test_hero_multi_level_grant_reports_progress_and_heals_once() -> void:
	_hero._current_hp = 1.0
	_hero._grant_xp(Hero._xp_required_for_level(2) + Hero._xp_required_for_level(3) + 7)
	assert_array(_progress).is_equal([[3, 7, Hero._xp_required_for_level(4)]])
	assert_float(_hero.get_current_hp()).is_equal(1.0 + roundf(_hero.get_max_hp() * 0.3))


func test_hero_progress_at_the_cap_needs_no_xp() -> void:
	_hero._current_level = Hero.LEVEL_CAP - 1
	_hero._grant_xp(Hero._xp_required_for_level(Hero.LEVEL_CAP) + 50)
	assert_array(_progress).is_equal([[Hero.LEVEL_CAP, 0, 0]])


func test_level_up_effect_totals_the_gains_of_a_multi_level_grant() -> void:
	var fx := HeroLevelUpEffect.new()
	add_child(fx)
	fx.setup(4, func() -> Vector2: return Vector2(50.0, 60.0))
	assert_bool(fx.is_fresh()).is_true()
	fx.add_level(5)
	assert_int(fx.get_level()).is_equal(5)
	assert_str(fx.get_gains_text()).contains("20").contains("4").contains(tr("HERO_LEVEL_UP_SKILL_POINT"))
	assert_vector(fx.global_position).is_equal(Vector2(50.0, 60.0))
	fx._advance(HeroLevelUpEffect.FRESH_SECONDS)
	assert_bool(fx.is_fresh()).is_false()
	fx._advance(HeroLevelUpEffect.LIFE_SECONDS)
	assert_bool(fx.is_queued_for_deletion()).is_true()


func test_hero_model_cheer_raises_the_body_and_ends() -> void:
	var model := UnitModel3D.new()
	add_child(model)
	auto_free(model)
	model.build(Hero.MODEL_ID)
	model.play_cheer(Vector2.DOWN, 1.0)
	assert_int(model.get_swing().get_step()).is_equal(HeroSwing.CHEER)
	var top: float = 0.0
	for i: int in 30:
		top = maxf(top, model.get_swing().apply(0.05))
	assert_float(top).is_greater(0.2)
	assert_bool(model.get_swing().is_active()).is_false()


func test_a_wave_banner_covers_only_its_own_rows() -> void:
	assert_bool(WaveCallout.covers(get_tree(), 0.0, 2000.0)).is_false()
	var callout: WaveCallout = auto_free(WaveCallout.new())
	add_child(callout)
	callout.show_callout("Wave 1", "")
	callout.size = Vector2(1280.0, 720.0)
	var middle: float = 720.0 * WaveCallout.RIBBON_CENTER_Y
	assert_bool(WaveCallout.covers(get_tree(), middle - 5.0, middle + 5.0)).is_true()
	assert_bool(WaveCallout.covers(get_tree(), middle + 80.0, middle + 120.0)).is_false()

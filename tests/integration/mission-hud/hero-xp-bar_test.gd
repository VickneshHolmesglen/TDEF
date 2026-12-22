extends GdUnitTestSuite

## The XP bar in the hero card (GDD hero.md Rule 32a).

var _hud: Node
var _bar: HeroXpBar


func before_test() -> void:
	_hud = MissionHudTestHelper.build_hud()
	add_child(_hud)
	_bar = _hud.find_child("HeroXpBar", true, false) as HeroXpBar


func after_test() -> void:
	_hud.queue_free()


func test_xp_bar_first_report_shows_level_and_share_at_once() -> void:
	GEventBus.hero_xp_progress_changed.emit(7, 40, 160)
	assert_float(_bar.value).is_equal_approx(0.25, 0.001)
	assert_str((_bar.get_node("LevelLabel") as Label).text).contains("7")
	assert_str((_bar.get_node("XpLabel") as Label).text).contains("40").contains("160")


func test_xp_bar_level_up_ends_on_the_new_levels_share() -> void:
	GEventBus.hero_xp_progress_changed.emit(7, 150, 160)
	GEventBus.hero_xp_progress_changed.emit(8, 17, 170)
	await get_tree().create_timer(1.0).timeout
	assert_float(_bar.value).is_equal_approx(0.1, 0.001)


func test_xp_bar_at_the_level_cap_is_full() -> void:
	GEventBus.hero_xp_progress_changed.emit(Hero.LEVEL_CAP, 0, 0)
	assert_float(_bar.value).is_equal(1.0)

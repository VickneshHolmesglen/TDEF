extends GdUnitTestSuite

## The dodge bar under the Hero HP bar empties on a roll and is full again at
## once when the roll dodges a blow (GDD hero.md Rule 26a).

var _hud: Node


func before_test() -> void:
	_hud = MissionHudTestHelper.build_hud()
	add_child(_hud)


func after_test() -> void:
	_hud.queue_free()


func test_dodge_bar_empties_on_a_roll_and_refills_on_a_dodge() -> void:
	var bar := _hud.find_child("DodgeBar", true, false) as ProgressBar
	assert_float(bar.value).is_equal(1.0)
	GEventBus.hero_rolled.emit(Vector2.RIGHT, 0.35, 2.5)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_float(bar.value).is_less(0.9)
	GEventBus.hero_dodged_blow.emit(1)
	assert_float(bar.value).is_equal(1.0)

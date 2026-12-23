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


## Sprint line (GDD hero.md Rule 26b).
func test_sprint_line_names_the_key_the_sprint_and_being_winded() -> void:
	var label := _hud.find_child("SprintLabel", true, false) as Label
	assert_str(label.text).is_equal(tr("HUD_SPRINT"))
	GEventBus.hero_sprint_changed.emit(true)
	assert_str(label.text).is_equal(tr("HUD_SPRINTING"))
	GEventBus.hero_winded.emit(0.05)
	GEventBus.hero_sprint_changed.emit(false)  # the broken sprint's end must not wipe "Winded!"
	assert_str(label.text).is_equal(tr("HUD_WINDED"))
	await get_tree().create_timer(0.2).timeout
	assert_str(label.text).is_equal(tr("HUD_SPRINT"))


## Stance line (GDD hero.md Rule 6b).
func test_stance_line_names_the_stance() -> void:
	var label := _hud.find_child("StanceLine", true, false) as Label
	assert_str(label.text).is_equal(tr("HUD_STANCE_CLOSE"))
	GEventBus.hero_stance_changed.emit(true, 352.0, false)
	assert_str(label.text).is_equal(tr("HUD_STANCE_LONGSHOT"))


## A repaired tower's HP line follows the HP and goes at full (GDD hero.md Rule 26d).
func test_tower_hp_line_follows_a_repair_and_goes_once_whole() -> void:
	GEventBus.tower_damaged.emit(4, 50.0, 50.0, 100.0)
	GEventBus.tower_repaired.emit(4, 6.0, 56.0, 100.0)
	assert_str((_hud._tower_hp_bar_labels[4] as Label).text).is_equal(tr("HUD_TOWER_HP") % [4, 56, 100])
	GEventBus.tower_repaired.emit(4, 44.0, 100.0, 100.0)
	assert_bool(_hud._tower_hp_bar_labels.has(4)).is_false()

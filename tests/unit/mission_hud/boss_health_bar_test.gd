extends GdUnitTestSuite

## BossHealthBar (boss health bar, 2026-12-21): HP fraction, the damage chip,
## phase notches and mount/dismount.

var _bar: BossHealthBar


func before_test() -> void:
	_bar = BossHealthBar.new()
	add_child(_bar)


func after_test() -> void:
	if _bar != null and is_instance_valid(_bar):
		_bar.queue_free()
	_bar = null


func test_starts_hidden_and_mounts_full() -> void:
	assert_bool(_bar.visible).is_false()

	_bar.show_boss("Warlord", 800.0, [0.5])

	assert_bool(_bar.visible).is_true()
	assert_float(_bar.get_hp_fraction()).is_equal(1.0)
	assert_float(_bar.get_chip_fraction()).is_equal(1.0)
	assert_str(_bar.get_hp_text()).is_equal("800 / 800")


func test_damage_leaves_the_chip_behind() -> void:
	_bar.show_boss("Warlord", 800.0, [0.5])

	_bar.set_hp(600.0, 800.0)

	assert_float(_bar.get_hp_fraction()).is_equal_approx(0.75, 0.0001)
	if ReduceMotion.enabled():
		assert_float(_bar.get_chip_fraction()).is_equal_approx(0.75, 0.0001)
	else:
		assert_float(_bar.get_chip_fraction()).is_equal(1.0)


func test_heal_pulls_the_chip_up() -> void:
	_bar.show_boss("Warlord", 100.0, [])
	_bar.set_hp(40.0, 100.0)

	_bar.set_hp(90.0, 100.0)

	# The chip never sits below the fill after a heal.
	assert_float(_bar.get_chip_fraction()).is_greater_equal(0.9)
	_bar.set_hp(100.0, 100.0)
	assert_float(_bar.get_chip_fraction()).is_equal(1.0)


func test_crossing_a_notch_counts_the_phase_once() -> void:
	_bar.show_boss("Warlord", 100.0, [0.5])
	_bar.set_hp(60.0, 100.0)
	assert_int(_bar.get_phases_passed()).is_equal(0)

	_bar.set_hp(50.0, 100.0)
	_bar.set_hp(20.0, 100.0)

	assert_int(_bar.get_phases_passed()).is_equal(1)
	assert_str(_bar.get_phase_text()).is_equal("Phase 2/2")


func test_marks_sorted_high_first_and_invalid_dropped() -> void:
	_bar.show_boss("Twin", 100.0, [0.3, 0.0, 0.7, 1.0])

	assert_array(_bar.get_phase_marks()).is_equal([0.7, 0.3])
	_bar.set_hp(50.0, 100.0)
	assert_str(_bar.get_phase_text()).is_equal("Phase 2/3")


func test_no_marks_hides_the_phase_text() -> void:
	_bar.show_boss("Plain", 100.0, [])

	assert_str(_bar.get_phase_text()).is_equal("")


func test_hide_bar_and_ignores_hp_while_hidden() -> void:
	_bar.show_boss("Warlord", 100.0, [0.5])
	_bar.hide_bar()
	_bar.set_hp(10.0, 100.0)

	assert_bool(_bar.visible).is_false()
	assert_int(_bar.get_phases_passed()).is_equal(0)


func test_remount_resets_phase_and_hp() -> void:
	_bar.show_boss("Warlord", 100.0, [0.5])
	_bar.set_hp(10.0, 100.0)

	_bar.show_boss("Sentinel", 300.0, [0.5])

	assert_int(_bar.get_phases_passed()).is_equal(0)
	assert_float(_bar.get_hp_fraction()).is_equal(1.0)
	assert_str(_bar.get_name_text()).is_equal("Sentinel")

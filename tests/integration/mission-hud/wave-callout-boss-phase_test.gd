## WaveCallout: a boss entering phase 2 flashes the screen red and queues an
## "<Boss> Enrages!" callout naming its new move (boss phases, 2026-12-07).
extends GdUnitTestSuite

var _callout: WaveCallout


func before_test() -> void:
	_callout = WaveCallout.new()
	add_child(_callout)


func after_test() -> void:
	_callout.free()


func test_wave_callout_boss_phase_flashes_and_announces() -> void:
	# Act
	GEventBus.boss_phase_changed.emit(3, &"goblin_warlord_boss", 2, Vector2.ZERO)
	# Assert
	assert_bool(_callout.visible).is_true()
	assert_float(_callout.get_phase_flash_alpha()).is_greater(0.2)
	var title: Label = _callout.get_node(^"Content/Title") as Label
	var subtitle: Label = _callout.get_node(^"Content/Subtitle") as Label
	assert_str(title.text).is_equal("Goblin Warlord Enrages!")
	assert_str(subtitle.text).is_equal("War Cry: his raiders rush in")


func test_wave_callout_boss_phase_flash_fades_out() -> void:
	# Arrange
	_callout.play_phase_flash()
	# Act
	await get_tree().create_timer(WaveCallout.PHASE_FLASH_SECONDS + 0.15).timeout
	# Assert
	assert_float(_callout.get_phase_flash_alpha()).is_equal_approx(0.0, 0.01)


## Regression (2026-12-23): the fade-out used to run alongside the hold, so
## every banner was gone after about a third of a second.
func test_wave_callout_stays_readable_for_the_whole_hold() -> void:
	# Arrange
	_callout.show_callout("Wave 3", "of 8")
	# Act: past the slide-in, then to just before the end of the hold.
	_callout._tween.custom_step(WaveCallout.IN_SECONDS * 1.6)
	_callout._tween.custom_step(WaveCallout.HOLD_SECONDS * 0.9)
	# Assert
	assert_float(_callout.modulate.a).is_equal_approx(1.0, 0.01)


func test_wave_callout_names_the_captain_and_its_second_wind() -> void:
	GEventBus.captain_spawned.emit(3, &"CAPTAIN_THE_GAP", &"swift", 600.0)
	assert_str(_callout._title.text).is_equal("Grumble Oldtooth")
	assert_str(_callout._subtitle.text).is_equal("Swift Captain")
	GEventBus.captain_second_wind.emit(3, &"CAPTAIN_THE_GAP", &"shielded")
	assert_int(_callout.get_queued_count()).is_equal(1)
	_callout._play_next()
	assert_str(_callout._subtitle.text).is_equal("Grumble Oldtooth is now Shielded")

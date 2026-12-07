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

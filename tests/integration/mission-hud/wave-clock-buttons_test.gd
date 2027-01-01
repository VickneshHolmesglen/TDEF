## Hold and Auto on the status card (wave-manager.md Rules 12b, 12c).
extends GdUnitTestSuite

var _hud: MissionHud


func before_test() -> void:
	_hud = MissionHudTestHelper.build_hud()
	add_child(_hud)


func after_test() -> void:
	_hud.free()


func test_hold_can_only_be_pressed_while_building() -> void:
	for phase: String in ["SCOUT", "PRE_WAVE", "WAVE_ACTIVE", "INTERMISSION"]:
		_hud._on_mission_phase_changed("", phase, 0.0)
		assert_bool(_hud._hold_button.disabled).is_equal(phase != "SCOUT" and phase != "INTERMISSION")


func test_the_buttons_show_the_clock_state() -> void:
	_hud._on_mission_phase_changed("IDLE", "SCOUT", 0.0)
	GEventBus.wave_clock_changed.emit(true, true)
	assert_bool(_hud._hold_button.button_pressed).is_true()
	assert_str(_hud._hold_button.text).is_equal(tr("HUD_HOLD_ACTIVE"))
	assert_bool(_hud._auto_waves_button.button_pressed).is_true()

	GEventBus.wave_clock_changed.emit(false, false)
	assert_bool(_hud._hold_button.button_pressed).is_false()
	assert_bool(_hud._auto_waves_button.button_pressed).is_false()


func test_pressing_auto_switches_automatic_waves() -> void:
	var before: bool = GWaveManager.is_auto_waves()
	_hud._auto_waves_button.pressed.emit()
	assert_bool(GWaveManager.is_auto_waves()).is_equal(not before)
	_hud._auto_waves_button.pressed.emit()
	assert_bool(GWaveManager.is_auto_waves()).is_equal(before)

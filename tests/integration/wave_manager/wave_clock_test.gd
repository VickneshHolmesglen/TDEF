## Holding the building countdown and automatic waves (wave-manager.md Rules 12b, 12c).
## Calls the handlers directly: the request signals would also switch the GWaveManager autoload.
extends GdUnitTestSuite

var _wm: WaveManager
var _spy: EventBusSpy
var _saved_rebuild_queued: bool


func before_test() -> void:
	_wm = WaveManager.new()
	add_child(_wm)
	_wm._spawn_cells = [Vector2i(0, 0)]
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.wave_called_early)
	_spy.watch(GEventBus.wave_clock_changed)
	_saved_rebuild_queued = GPathfindingSystem._rebuild_queued
	GPathfindingSystem._rebuild_queued = false


func after_test() -> void:
	GPathfindingSystem._rebuild_queued = _saved_rebuild_queued
	_spy.disconnect_all()
	_spy = null
	remove_child(_wm)
	_wm.free()
	_wm = null


## INTERMISSION after wave 2 with `elapsed` seconds gone.
func _enter_intermission(elapsed: float) -> void:
	_wm._phase = WaveManager.Phase.INTERMISSION
	_wm._wave_index = 2
	_wm._intermission_timer.start(_wm.intermission_duration_sec - elapsed)
	_wm._intermission_timer.wait_time = _wm.intermission_duration_sec


func test_hold_stops_the_countdown_and_ready_still_starts_the_wave() -> void:
	_enter_intermission(0.0)
	_wm._on_wave_hold_requested()
	assert_bool(_wm.is_held()).is_true()
	var left: float = _wm._intermission_timer.time_left
	await await_millis(200)
	assert_float(_wm._intermission_timer.time_left).is_equal(left)

	_wm._on_player_ready()
	assert_int(_wm._phase).is_equal(WaveManager.Phase.PRE_WAVE)
	assert_bool(_wm.is_held()).is_false()
	assert_bool(_wm._intermission_timer.paused).is_false()
	assert_int(_spy.count("wave_called_early")).is_equal(1)
	assert_int(_spy.count("wave_clock_changed")).is_equal(2)


func test_hold_again_lets_the_countdown_run_on() -> void:
	_wm._phase = WaveManager.Phase.SCOUT
	_wm._scout_timer.start()
	_wm._on_wave_hold_requested()
	_wm._on_wave_hold_requested()
	assert_bool(_wm.is_held()).is_false()
	assert_bool(_wm._scout_timer.paused).is_false()


func test_hold_is_ignored_when_building_is_closed() -> void:
	for phase: WaveManager.Phase in [WaveManager.Phase.PRE_WAVE, WaveManager.Phase.WAVE_ACTIVE, WaveManager.Phase.DEFEAT]:
		_wm._phase = phase
		_wm._on_wave_hold_requested()
		assert_bool(_wm.is_held()).is_false()


func test_a_new_mission_starts_unheld_and_keeps_automatic_waves() -> void:
	_enter_intermission(0.0)
	_wm._on_auto_waves_requested()
	_wm._on_wave_hold_requested()
	_wm._reset_all_state()
	assert_bool(_wm.is_held()).is_false()
	assert_bool(_wm.is_auto_waves()).is_true()


func test_automatic_waves_call_the_wave_after_the_delay_with_a_short_countdown() -> void:
	_wm._on_auto_waves_requested()
	_enter_intermission(_wm.auto_wave_delay_sec - 2.0)
	_wm._on_phase_tick_timer_timeout()
	assert_int(_wm._phase).is_equal(WaveManager.Phase.INTERMISSION)

	_enter_intermission(_wm.auto_wave_delay_sec)
	_wm._on_phase_tick_timer_timeout()
	assert_int(_wm._phase).is_equal(WaveManager.Phase.PRE_WAVE)
	assert_int(_spy.count("wave_called_early")).is_equal(1)
	assert_float(_wm._pre_wave_timer.time_left).is_less_equal(_wm.auto_pre_wave_duration_sec)
	assert_float(_wm._pre_wave_timer.wait_time).is_equal(_wm.pre_wave_duration_sec)


func test_automatic_waves_wait_for_a_boon_choice_and_for_a_hold() -> void:
	_wm._on_auto_waves_requested()
	_enter_intermission(_wm.auto_wave_delay_sec + 1.0)
	_wm._on_boon_offer_changed([], 1)
	_wm._on_phase_tick_timer_timeout()
	assert_int(_wm._phase).is_equal(WaveManager.Phase.INTERMISSION)

	_wm._on_boon_offer_changed([], 0)
	_wm._on_wave_hold_requested()
	_wm._on_phase_tick_timer_timeout()
	assert_int(_wm._phase).is_equal(WaveManager.Phase.INTERMISSION)

	_wm._on_wave_hold_requested()
	_wm._on_phase_tick_timer_timeout()
	assert_int(_wm._phase).is_equal(WaveManager.Phase.PRE_WAVE)


func test_the_first_wave_keeps_its_full_countdown() -> void:
	_wm._on_auto_waves_requested()
	_wm._phase = WaveManager.Phase.SCOUT
	_wm._scout_timer.start()
	_wm._on_phase_tick_timer_timeout()
	assert_int(_wm._phase).is_equal(WaveManager.Phase.SCOUT)
	_wm._on_player_ready()
	assert_float(_wm._pre_wave_timer.time_left).is_greater(_wm.auto_pre_wave_duration_sec)

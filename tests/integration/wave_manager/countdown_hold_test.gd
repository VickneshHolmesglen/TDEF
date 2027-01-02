## Holding the planning countdown and starting waves by themselves (2027-01-02).
extends GdUnitTestSuite

var _wm: WaveManager
var _auto: WaveAutoStart
var _spy: EventBusSpy
var _saved_rebuild_queued: bool


func before_test() -> void:
	_wm = auto_free(WaveManager.new())
	add_child(_wm)
	_wm._spawn_cells = [Vector2i(0, 0)]
	_auto = auto_free(WaveAutoStart.new())
	add_child(_auto)
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.wave_called_early)
	_spy.watch(GEventBus.player_ready)
	_saved_rebuild_queued = GPathfindingSystem._rebuild_queued
	GPathfindingSystem._rebuild_queued = false


func after_test() -> void:
	_auto.set_enabled(false)
	GPathfindingSystem._rebuild_queued = _saved_rebuild_queued
	_spy.disconnect_all()


func _enter_break() -> void:
	_wm._phase = WaveManager.Phase.INTERMISSION
	_wm._wave_index = 2
	_wm._intermission_timer.start(20.0)
	_wm._phase_tick_timer.start()
	_auto._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)


func test_hold_stops_the_countdown_and_resume_lets_it_run() -> void:
	_enter_break()
	GEventBus.countdown_hold_toggled.emit()
	var left: float = _wm._intermission_timer.time_left
	await get_tree().create_timer(0.1).timeout
	assert_float(_wm._intermission_timer.time_left).is_equal(left)
	GEventBus.countdown_hold_toggled.emit()
	await get_tree().create_timer(0.1).timeout
	assert_float(_wm._intermission_timer.time_left).is_less(left)


func test_a_held_break_pays_no_early_call_gold_even_after_resuming() -> void:
	_enter_break()
	GEventBus.countdown_hold_toggled.emit()
	GEventBus.countdown_hold_toggled.emit()
	GEventBus.player_ready.emit()
	assert_int(_wm._phase).is_equal(WaveManager.Phase.PRE_WAVE)
	assert_int(_spy.count("wave_called_early")).is_equal(0)


func test_ready_while_held_starts_a_running_countdown_and_the_next_break_pays_again() -> void:
	_enter_break()
	GEventBus.countdown_hold_toggled.emit()
	GEventBus.player_ready.emit()
	assert_bool(_wm._pre_wave_timer.is_stopped()).is_false()
	assert_bool(_wm._phase_tick_timer.paused).is_false()
	assert_bool(_wm._intermission_timer.paused).is_false()
	assert_bool(_wm.pays_early_call()).is_true()


func test_hold_does_nothing_in_the_final_countdown_or_a_wave() -> void:
	for phase: WaveManager.Phase in [WaveManager.Phase.PRE_WAVE, WaveManager.Phase.WAVE_ACTIVE]:
		_wm._phase = phase
		GEventBus.countdown_hold_toggled.emit()
		assert_bool(_wm._phase_tick_timer.paused).is_false()
	assert_bool(_wm.pays_early_call()).is_true()


func test_auto_start_presses_ready_after_its_wait_and_only_between_waves() -> void:
	_auto.set_enabled(true)
	_auto._on_mission_phase_changed("IDLE", "SCOUT", 0.0)
	assert_bool(_auto.is_stopped()).is_true()
	_enter_break()
	assert_bool(_auto.is_stopped()).is_false()
	_auto.timeout.emit()
	assert_int(_spy.count("player_ready")).is_equal(1)
	assert_int(_wm._phase).is_equal(WaveManager.Phase.PRE_WAVE)


func test_auto_start_waits_for_the_boon_and_the_hold() -> void:
	_auto.set_enabled(true)
	var offer: Array[StringName] = [&"a"]
	var none: Array[StringName] = []
	_auto._on_boon_offer_changed(offer, 1)
	_enter_break()
	assert_bool(_auto.is_stopped()).is_true()
	_auto._on_boon_offer_changed(none, 0)
	assert_bool(_auto.is_stopped()).is_false()
	GEventBus.countdown_hold_toggled.emit()
	assert_bool(_auto.is_stopped()).is_true()
	GEventBus.countdown_hold_toggled.emit()
	assert_bool(_auto.is_stopped()).is_false()
	_auto.set_enabled(false)
	assert_bool(_auto.is_stopped()).is_true()


func test_auto_start_is_remembered() -> void:
	_auto.set_enabled(true)
	var next: WaveAutoStart = auto_free(WaveAutoStart.new())
	add_child(next)
	assert_bool(next.is_enabled()).is_true()

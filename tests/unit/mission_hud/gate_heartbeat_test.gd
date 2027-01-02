extends GdUnitTestSuite
## GateHeartbeat and the bar that beats with it (2027-01-02).

var _heart: GateHeartbeat


func before_test() -> void:
	_heart = auto_free(GateHeartbeat.new())
	add_child(_heart)
	_heart._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)


func after_test() -> void:
	ReduceMotion.set_enabled(false)


func test_beats_faster_the_weaker_the_gate_and_not_when_strong_or_fallen() -> void:
	assert_float(GateHeartbeat.beat_gap(0.31)).is_equal(0.0)
	assert_float(GateHeartbeat.beat_gap(0.3)).is_equal_approx(GateHeartbeat.SLOW_SECONDS, 0.001)
	assert_float(GateHeartbeat.beat_gap(0.04)).is_between(GateHeartbeat.FAST_SECONDS, 0.9)
	assert_float(GateHeartbeat.beat_gap(0.0)).is_equal(0.0)


func test_beats_only_while_a_wave_runs() -> void:
	_heart._on_endless_gate_changed(8, 25)
	assert_bool(_heart.is_stopped()).is_true()
	_heart._on_endless_gate_changed(7, 25)
	assert_bool(_heart.is_stopped()).is_false()
	_heart._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	assert_bool(_heart.is_stopped()).is_true()
	_heart._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	assert_bool(_heart.is_stopped()).is_false()
	_heart._on_endless_gate_changed(0, 25)
	assert_bool(_heart.is_stopped()).is_true()


func test_weakest_of_two_gates_sets_the_pace_and_mending_ends_it() -> void:
	_heart._on_gate_strength_changed(Vector2i(1, 1), 7, 25, -1)
	_heart._on_gate_strength_changed(Vector2i(9, 9), 2, 25, -1)
	assert_float(_heart._gap()).is_equal_approx(GateHeartbeat.beat_gap(0.08), 0.001)
	_heart._on_gate_strength_changed(Vector2i(9, 9), 20, 25, 18)
	_heart._on_gate_strength_changed(Vector2i(1, 1), 20, 25, 13)
	assert_bool(_heart.is_stopped()).is_true()


func test_a_new_mission_starts_without_a_beat() -> void:
	_heart._on_endless_gate_changed(3, 25)
	_heart._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_bool(_heart.is_stopped()).is_true()


func test_only_a_failing_bar_beats_and_reduce_motion_keeps_it_still() -> void:
	var weak: StrengthLine = auto_free(StrengthLine.new())
	var strong: StrengthLine = auto_free(StrengthLine.new())
	add_child(weak)
	add_child(strong)
	weak.show_strength("", 5, 25)
	strong.show_strength("", 20, 25)
	ReduceMotion.set_enabled(true)
	GEventBus.gate_heartbeat.emit()
	assert_float(weak._bar.scale.y).is_equal(1.0)
	ReduceMotion.set_enabled(false)
	GEventBus.gate_heartbeat.emit()
	assert_float(weak._bar.scale.y).is_equal_approx(StrengthLine.PULSE_STRETCH, 0.001)
	assert_float(strong._bar.scale.y).is_equal(1.0)


func test_the_beat_has_a_sound_that_crowds_cannot_take() -> void:
	var map: AudioCueMap = load(AudioCueDispatcher.DEFAULT_CUE_MAP_PATH)
	var found: Array = map.entries.filter(func(entry: AudioCueEntry) -> bool: return entry.event_name == &"gate_heartbeat")
	assert_int(found.size()).is_equal(1)
	assert_object(found[0].stream).is_not_null()
	assert_int(AudioCueDispatcher._priority(found[0])).is_equal(2)


func test_a_beat_reaches_the_audio_system() -> void:
	var dispatcher: AudioCueDispatcher = auto_free(AudioCueDispatcher.new())
	add_child(dispatcher)
	GEventBus.gate_heartbeat.emit()
	assert_that(dispatcher.get_last_played_event()).is_equal(&"gate_heartbeat")

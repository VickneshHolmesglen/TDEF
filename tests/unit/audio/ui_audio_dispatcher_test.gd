extends GdUnitTestSuite

## UI audio cues Task 2: binder creation, denial events (rate-limited), paused playback, real content.

const CUE_MAP_PATH: String = "res://assets/data/audio/audio_cue_map.tres"

var _dispatcher: AudioCueDispatcher


func before_test() -> void:
	_dispatcher = AudioCueDispatcher.new()
	add_child(_dispatcher)
	var map := AudioCueMap.new()
	map.entries = [_entry(&"ui_denied", &"UI")]
	_dispatcher.set_cue_map(map)


func after_test() -> void:
	get_tree().paused = false
	if _dispatcher != null and is_instance_valid(_dispatcher):
		_dispatcher.free()
	_dispatcher = null


func _entry(event_name: StringName, bus: StringName) -> AudioCueEntry:
	var entry := AudioCueEntry.new()
	entry.event_name = event_name
	entry.bus = bus
	entry.polyphony_group = &""
	entry.spatial = false
	entry.volume_db_offset = 0.0
	return entry


func test_dispatcher_creates_a_ui_audio_binder_child() -> void:
	var binder: Node = _dispatcher.get_node_or_null("UiAudioBinder")
	assert_object(binder).is_not_null()
	assert_bool(binder is UiAudioBinder).is_true()


func test_tower_placement_blocked_dispatches_ui_denied() -> void:
	GEventBus.tower_placement_blocked.emit([], Vector2i(1, 1))
	assert_int(_dispatcher.get_dispatch_count()).is_equal(1)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"ui_denied")


func test_item_pickup_rejected_dispatches_ui_denied() -> void:
	GEventBus.item_pickup_rejected.emit("x", "y", 1, "full")
	assert_int(_dispatcher.get_dispatch_count()).is_equal(1)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"ui_denied")


func test_denial_events_are_rate_limited() -> void:
	GEventBus.tower_placement_blocked.emit([], Vector2i(1, 1))
	GEventBus.tower_placement_blocked.emit([], Vector2i(2, 1))
	GEventBus.item_pickup_rejected.emit("x", "y", 1, "full")
	assert_int(_dispatcher.get_dispatch_count()).is_equal(1)
	_dispatcher._last_denied_event_msec = Time.get_ticks_msec() - AudioCueDispatcher.DENIED_EVENT_MIN_GAP_MSEC - 1
	GEventBus.tower_placement_blocked.emit([], Vector2i(3, 1))
	assert_int(_dispatcher.get_dispatch_count()).is_equal(2)


func test_gap_constant_is_300_msec() -> void:
	assert_int(AudioCueDispatcher.DENIED_EVENT_MIN_GAP_MSEC).is_equal(300)


func test_ui_bus_cue_plays_while_the_tree_is_paused() -> void:
	# A stream-bearing UI cue must be audible on the Pause Menu: its pooled player must keep processing.
	var entry: AudioCueEntry = _entry(&"ui_denied", &"UI")
	entry.stream = load("res://assets/audio/sfx/ui_denied.wav") as AudioStream
	var map := AudioCueMap.new()
	map.entries = [entry]
	_dispatcher.set_cue_map(map)
	get_tree().paused = true
	_dispatcher.dispatch_cue(&"ui_denied")
	var playing_mode: int = -1
	for player: AudioStreamPlayer in _dispatcher._players:
		if player.playing:
			playing_mode = player.process_mode
	get_tree().paused = false
	assert_int(playing_mode).is_equal(Node.PROCESS_MODE_ALWAYS)


func test_binder_processes_while_paused() -> void:
	var binder: Node = _dispatcher.get_node("UiAudioBinder")
	assert_int(binder.process_mode).is_equal(Node.PROCESS_MODE_ALWAYS)


func test_real_map_has_the_five_ui_cues() -> void:
	var map: AudioCueMap = load(CUE_MAP_PATH) as AudioCueMap
	var by_event: Dictionary = {}
	for entry: AudioCueEntry in map.entries:
		by_event[entry.event_name] = entry
	var expected: Dictionary[StringName, StringName] = {
		&"ui_click": &"ui_confirm_cancel",
		&"ui_confirm": &"activation_confirm",
		&"ui_cancel": &"ui_confirm_cancel",
		&"ui_denied": &"denial_rejection",
		&"ui_hover": &"ui_hover",
	}
	for event: StringName in expected:
		assert_bool(by_event.has(event)).override_failure_message("%s missing" % event).is_true()
		var entry: AudioCueEntry = by_event[event]
		assert_that(entry.bus).is_equal(&"UI")
		assert_that(entry.polyphony_group).is_equal(expected[event])
		assert_bool(entry.spatial).is_false()
		assert_object(entry.stream).is_not_null()
	assert_bool((by_event[&"ui_click"] as AudioCueEntry).stream is AudioStreamRandomizer).is_true()


func test_voice_limiter_has_the_ui_families() -> void:
	for family: StringName in [&"ui_confirm_cancel", &"activation_confirm", &"denial_rejection", &"ui_hover"]:
		assert_bool(VoiceLimiter.DEFAULT_FAMILY_CAPS.has(family)).is_true()


func _stream_entry(event_name: StringName, bus: StringName) -> AudioCueEntry:
	var entry: AudioCueEntry = _entry(event_name, bus)
	entry.stream = load("res://assets/audio/sfx/ui_denied.wav") as AudioStream
	return entry


func test_ui_cue_while_paused_does_not_arm_the_ui_sidechain() -> void:
	# Music/SFX are already ducked by the pause controller; a UI duck armed while paused could not
	# advance until unpause and would dip the mix after resume.
	get_tree().paused = true
	_dispatcher.dispatch_cue(&"ui_denied")
	get_tree().paused = false
	assert_int(_dispatcher.voice_limiter.get_sidechain_state(VoiceLimiter.UI_TO_MUSIC_AND_SFX)).is_equal(VoiceLimiter.SidechainState.RESTING)


func test_ui_cue_while_unpaused_still_arms_the_ui_sidechain() -> void:
	_dispatcher.dispatch_cue(&"ui_denied")
	assert_int(_dispatcher.voice_limiter.get_sidechain_state(VoiceLimiter.UI_TO_MUSIC_AND_SFX)).is_not_equal(VoiceLimiter.SidechainState.RESTING)


func test_hover_tick_is_quieter_than_a_click_and_never_ducks_the_mix() -> void:
	var map: AudioCueMap = load(CUE_MAP_PATH) as AudioCueMap
	_dispatcher.set_cue_map(map)
	_dispatcher.dispatch_cue(&"ui_hover")
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"ui_hover")
	var hover_volume: float = _dispatcher.get_last_effective_volume_linear()
	assert_int(_dispatcher.voice_limiter.get_sidechain_state(VoiceLimiter.UI_TO_MUSIC_AND_SFX)).is_equal(VoiceLimiter.SidechainState.RESTING)
	_dispatcher.dispatch_cue(&"ui_click")
	assert_float(hover_volume).is_less(_dispatcher.get_last_effective_volume_linear() * 0.5)


func test_hover_tick_never_takes_a_player_from_another_ui_cue() -> void:
	var map := AudioCueMap.new()
	map.entries = [_stream_entry(&"ui_denied", &"UI"), _stream_entry(&"ui_hover", &"UI")]
	map.entries[0].stream = AudioStreamGenerator.new()
	_dispatcher.set_cue_map(map)
	for i: int in _dispatcher.get_pool_size():
		_dispatcher.dispatch_cue(&"ui_denied")
	_dispatcher.dispatch_cue(&"ui_hover")
	for player: AudioStreamPlayer in _dispatcher._players:
		assert_bool(player.stream == map.entries[0].stream).is_true()


func test_paused_ui_cue_never_steals_a_frozen_inherit_player() -> void:
	var map := AudioCueMap.new()
	map.entries = [_stream_entry(&"ui_denied", &"UI"), _stream_entry(&"tower_attacked", &"SFX")]
	_dispatcher.set_cue_map(map)
	var players: Array = _dispatcher._players
	var last_index: int = players.size() - 1
	for i in range(last_index):
		var player: AudioStreamPlayer = players[i]
		player.process_mode = Node.PROCESS_MODE_INHERIT
		player.stream = map.entries[1].stream
		player.play()
	_dispatcher._next_player_index = 0
	get_tree().paused = true
	_dispatcher.dispatch_cue(&"ui_denied")
	get_tree().paused = false
	for i in range(last_index):
		var player: AudioStreamPlayer = players[i]
		assert_int(player.process_mode).is_equal(Node.PROCESS_MODE_INHERIT)
		assert_bool(player.stream == map.entries[1].stream).is_true()
	var used: AudioStreamPlayer = players[last_index]
	assert_int(used.process_mode).is_equal(Node.PROCESS_MODE_ALWAYS)
	assert_bool(used.stream == map.entries[0].stream).is_true()


func test_recreating_the_binder_revives_a_dead_one() -> void:
	var binder: UiAudioBinder = _dispatcher.get_node("UiAudioBinder") as UiAudioBinder
	binder._dispatch = Callable()
	_dispatcher._create_ui_binder()
	assert_int(_dispatcher.get_children().filter(func(n: Node) -> bool: return n is UiAudioBinder).size()).is_equal(1)
	assert_bool(binder._dispatch.is_valid()).is_true()


func test_player_finish_and_family_replacement_release_real_voices() -> void:
	var cue: AudioCueEntry = _entry(&"tower_attacked", &"SFX")
	cue.polyphony_group = &"combat_impact"
	cue.stream = AudioStreamGenerator.new()
	var map: AudioCueMap = AudioCueMap.new()
	map.entries = [cue]
	_dispatcher.set_cue_map(map)
	_dispatcher.voice_limiter.set_family_cap(cue.polyphony_group, 1)
	_dispatcher.dispatch_cue(cue.event_name)
	var first: AudioStreamPlayer = _dispatcher._players[0]
	assert_float(first.pitch_scale).is_between(0.969, 1.031)
	_dispatcher.dispatch_cue(cue.event_name)
	assert_bool(first.playing).is_false()
	assert_int(_dispatcher.voice_limiter.get_total_active_voice_count()).is_equal(1)
	var second: AudioStreamPlayer = _dispatcher._players[1]
	second.stop()
	second.finished.emit()
	assert_int(_dispatcher.voice_limiter.get_total_active_voice_count()).is_equal(0)


func test_repeated_impacts_cannot_cut_off_warning_pool() -> void:
	var warning: AudioCueEntry = _entry(&"monster_windup_warning", &"SFX")
	var attack: AudioCueEntry = _entry(&"tower_attacked", &"SFX")
	warning.stream = AudioStreamGenerator.new()
	attack.stream = AudioStreamGenerator.new()
	var map: AudioCueMap = AudioCueMap.new()
	map.entries = [warning, attack]
	_dispatcher.set_cue_map(map)
	for i: int in _dispatcher._players.size():
		_dispatcher.dispatch_cue(warning.event_name)
	_dispatcher.dispatch_cue(attack.event_name)
	for player: AudioStreamPlayer in _dispatcher._players:
		assert_bool(player.stream == warning.stream).is_true()

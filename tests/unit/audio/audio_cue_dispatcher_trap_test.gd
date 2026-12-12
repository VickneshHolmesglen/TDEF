## Unit tests for the path-trap trigger cues (2026-12-13, path traps slice 3): each trap kind plays
## its own cue (spike thunk, tar squelch, jaw snap), a burst collapses to one cue per kind, and the
## shipped cue map carries a real stream for all three.
extends GdUnitTestSuite

var _dispatcher: AudioCueDispatcher


func before_test() -> void:
	_dispatcher = AudioCueDispatcher.new()
	add_child(_dispatcher)
	var map := AudioCueMap.new()
	map.entries = [
		_entry(&"trap_triggered_spikes"), _entry(&"trap_triggered_tar"), _entry(&"trap_triggered_snare"),
	]
	_dispatcher.set_cue_map(map)


func after_test() -> void:
	if _dispatcher != null and is_instance_valid(_dispatcher):
		_dispatcher.free()
	_dispatcher = null


func _entry(event_name: StringName) -> AudioCueEntry:
	var entry := AudioCueEntry.new()
	entry.event_name = event_name
	entry.bus = &"SFX"
	return entry


func test_trap_cue_each_kind_plays_its_own_cue() -> void:
	# Arrange
	GEventBus.trap_placed.emit(901, &"spike_trap", Vector2(96, 96))
	GEventBus.trap_placed.emit(902, &"tar_pit", Vector2(160, 96))
	GEventBus.trap_placed.emit(903, &"bear_trap", Vector2(224, 96))
	# Act / Assert
	GEventBus.trap_triggered.emit(901, 2, 14)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"trap_triggered_spikes")
	GEventBus.trap_triggered.emit(902, 1, 39)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"trap_triggered_tar")
	GEventBus.trap_triggered.emit(903, 1, 4)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"trap_triggered_snare")


func test_trap_cue_burst_of_one_kind_collapses_to_a_single_cue() -> void:
	# Arrange
	GEventBus.trap_placed.emit(911, &"tar_pit", Vector2(96, 96))
	GEventBus.trap_placed.emit(912, &"tar_pit", Vector2(160, 96))
	# Act
	GEventBus.trap_triggered.emit(911, 1, 39)
	GEventBus.trap_triggered.emit(912, 1, 39)
	GEventBus.trap_triggered.emit(911, 1, 38)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(1)


func test_trap_cue_removed_trap_is_forgotten() -> void:
	# Arrange
	GEventBus.trap_placed.emit(921, &"bear_trap", Vector2(96, 96))
	# Act
	GEventBus.trap_removed.emit(921, true)
	# Assert
	assert_bool(_dispatcher._trap_effects.has(921)).is_false()
	assert_bool(_dispatcher._trap_cells.has(921)).is_false()


func test_trap_cue_shipped_map_has_a_stream_for_every_trap_kind() -> void:
	# Arrange
	var map: AudioCueMap = load("res://assets/data/audio/audio_cue_map.tres") as AudioCueMap
	var streams: Dictionary = {}
	for entry: AudioCueEntry in map.entries:
		streams[entry.event_name] = entry.stream
	# Assert
	for res: TrapResource in PathTraps.catalog().values():
		var cue := StringName("trap_triggered_%s" % res.effect)
		assert_bool(streams.has(cue)).override_failure_message("missing cue %s" % cue).is_true()
		assert_object(streams.get(cue)).is_not_null()

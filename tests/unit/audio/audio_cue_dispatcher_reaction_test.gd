## Unit tests for the elemental-reaction cues (2026-12-13, elemental reactions slice 2): Combust and
## Shatter each play their own spatial cue, a burst of one kind collapses to one cue, unknown
## reactions stay silent, and the shipped cue map carries a real stream for both.
extends GdUnitTestSuite

var _dispatcher: AudioCueDispatcher


func before_test() -> void:
	_dispatcher = AudioCueDispatcher.new()
	add_child(_dispatcher)
	var map := AudioCueMap.new()
	map.entries = [_entry(&"elemental_reaction_combust"), _entry(&"elemental_reaction_shatter")]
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


func test_reaction_cue_each_reaction_plays_its_own_cue() -> void:
	# Act / Assert
	GEventBus.elemental_reaction.emit(MonsterManager.REACTION_COMBUST, Vector2(96, 96), 1)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"elemental_reaction_combust")
	GEventBus.elemental_reaction.emit(MonsterManager.REACTION_SHATTER, Vector2(160, 96), 2)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"elemental_reaction_shatter")


func test_reaction_cue_burst_of_one_kind_collapses_to_a_single_cue() -> void:
	# Act
	for i: int in 4:
		GEventBus.elemental_reaction.emit(MonsterManager.REACTION_COMBUST, Vector2(96 + i * 64, 96), i)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(1)


func test_reaction_cue_unknown_reaction_is_silent() -> void:
	# Act
	GEventBus.elemental_reaction.emit(&"overload", Vector2(96, 96), 1)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(0)


func test_reaction_cue_shipped_map_has_a_stream_for_every_reaction() -> void:
	# Arrange
	var map: AudioCueMap = load("res://assets/data/audio/audio_cue_map.tres") as AudioCueMap
	var streams: Dictionary = {}
	for entry: AudioCueEntry in map.entries:
		streams[entry.event_name] = entry.stream
	# Assert
	for reaction: StringName in [MonsterManager.REACTION_COMBUST, MonsterManager.REACTION_SHATTER,
			MonsterManager.REACTION_SCALD]:
		var cue := StringName("elemental_reaction_%s" % reaction)
		assert_bool(streams.has(cue)).is_true()
		assert_object(streams.get(cue)).is_not_null()

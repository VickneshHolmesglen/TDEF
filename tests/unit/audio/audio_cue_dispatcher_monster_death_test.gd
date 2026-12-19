## Unit tests for per-family monster death cues (monster sounds slice 1, 2026-12-20): each gait
## family plays its own death cue, a burst collapses per family (not across families), wave-end
## sweeps are silent, an unauthored family falls back to the generic cue, the cue is spatial, and
## the shipped map carries a three-variant stream for every family.
extends GdUnitTestSuite

const FAMILIES: Array[StringName] = [&"march", &"stomp", &"hop", &"scurry", &"flutter"]

var _dispatcher: AudioCueDispatcher


func before_test() -> void:
	_dispatcher = AudioCueDispatcher.new()
	add_child(_dispatcher)
	var map := AudioCueMap.new()
	map.entries = [_entry(&"monster_died"), _entry(&"monster_died_march"), _entry(&"monster_died_hop"),
			_entry(&"monster_died_flutter")]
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


func _death(monster_id: StringName, source: String = "tower", at: Vector2 = Vector2(96, 96)) -> MonsterDiedEvent:
	var death := MonsterDiedEvent.new()
	death.monster_id = monster_id
	death.kill_source = source
	death.world_position = at
	return death


func test_monster_sound_family_follows_gait_and_flight() -> void:
	# Assert
	assert_that(AudioCueDispatcher.monster_sound_family(&"goblin_runner")).is_equal(&"march")
	assert_that(AudioCueDispatcher.monster_sound_family(&"armored_brute")).is_equal(&"stomp")
	assert_that(AudioCueDispatcher.monster_sound_family(&"goblin_warlord_boss")).is_equal(&"stomp")
	assert_that(AudioCueDispatcher.monster_sound_family(&"bog_slime")).is_equal(&"hop")
	assert_that(AudioCueDispatcher.monster_sound_family(&"rift_hound")).is_equal(&"scurry")
	assert_that(AudioCueDispatcher.monster_sound_family(&"ashwing_moth")).is_equal(&"flutter")


func test_monster_death_cue_plays_the_family_variant() -> void:
	# Act
	GEventBus.monster_died.emit(_death(&"bog_slime"))
	# Assert
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"monster_died_hop")


func test_monster_death_cue_burst_collapses_per_family_not_across() -> void:
	# Act
	var batch: Array[MonsterDiedEvent] = [_death(&"goblin_runner"), _death(&"goblin_sapper"),
			_death(&"bog_slime"), _death(&"bog_slime"), _death(&"ashwing_moth")]
	GEventBus.monsters_died_batch.emit(batch)
	# Assert: one goblin yelp, one slime splat, one moth screech
	assert_int(_dispatcher.get_dispatch_count()).is_equal(3)


func test_monster_death_cue_wave_end_sweep_is_silent() -> void:
	# Act
	GEventBus.monster_died.emit(_death(&"goblin_runner", "wave_end"))
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(0)


func test_monster_death_cue_unauthored_family_falls_back_to_generic() -> void:
	# Act: the fixture map has no monster_died_stomp
	GEventBus.monster_died.emit(_death(&"armored_brute"))
	# Assert
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"monster_died")


func test_monster_death_cue_is_quieter_far_from_the_hero() -> void:
	# Arrange
	var near_entry: AudioCueEntry = _entry(&"monster_died_march")
	near_entry.spatial = true
	var map := AudioCueMap.new()
	map.entries = [near_entry]
	_dispatcher.set_cue_map(map)
	GEventBus.hero_position_changed.emit(Vector2i(1, 1))
	# Act
	_dispatcher._dispatch_monster_deaths([_death(&"goblin_runner", "hero", Vector2(96, 96))])
	var near_volume: float = _dispatcher.get_last_effective_volume_linear()
	_dispatcher._last_monster_died_msec.clear()
	_dispatcher._dispatch_monster_deaths([_death(&"goblin_runner", "hero", Vector2(96 + 64 * 10, 96))])
	# Assert
	assert_float(_dispatcher.get_last_effective_volume_linear()).is_less(near_volume)


func test_monster_death_cue_shipped_map_has_three_variants_per_family() -> void:
	# Arrange
	var map: AudioCueMap = load("res://assets/data/audio/audio_cue_map.tres") as AudioCueMap
	var by_event: Dictionary = {}
	for entry: AudioCueEntry in map.entries:
		by_event[entry.event_name] = entry
	var sources: String = FileAccess.get_file_as_string("res://assets/audio/sfx/SOURCES.md")
	# Assert
	for family: StringName in FAMILIES:
		var cue := StringName("monster_died_%s" % family)
		assert_bool(by_event.has(cue)).override_failure_message("%s missing" % cue).is_true()
		var entry: AudioCueEntry = by_event[cue]
		assert_bool(entry.stream is AudioStreamRandomizer).override_failure_message("%s not a randomizer" % cue).is_true()
		assert_int((entry.stream as AudioStreamRandomizer).streams_count).is_equal(3)
		assert_bool(entry.spatial).is_true()
		assert_str(sources).contains(String(cue))

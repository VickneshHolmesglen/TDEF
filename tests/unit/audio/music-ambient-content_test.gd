extends GdUnitTestSuite

## Content-integrity tests for the placeholder music/ambient stems and their
## wiring (music-ambient-stems spec §8: AC-1, AC-13/14 provenance, AudioSystem wiring).

const MAP_PATH: String = "res://assets/data/audio/music_ambient_map.tres"
const SOURCES_PATH: String = "res://assets/audio/sfx/SOURCES.md"
const STEM_FIELDS: Array[StringName] = [
	&"contemplative", &"measured", &"urgent", &"measured_urgent",
	&"ambient_base_bed", &"ambient_combat_layer", &"urgent_drums", &"urgent_fury", &"urgent_dread",
]


func test_real_map_has_every_slot_filled_with_loopable_length_streams() -> void:
	var map: MusicAmbientMap = load(MAP_PATH) as MusicAmbientMap
	assert_object(map).is_not_null()
	for field: StringName in STEM_FIELDS:
		var stream: AudioStream = map.get(field) as AudioStream
		assert_object(stream).override_failure_message("%s is null" % field).is_not_null()
		assert_bool(stream is AudioStreamOggVorbis).override_failure_message("%s is not Ogg Vorbis" % field).is_true()
		assert_float(stream.get_length()).override_failure_message("%s is under 8 s" % field).is_greater_equal(8.0)


## The stems and ambient beds are CC0 recordings; only the three battle layers are synthesized.
func test_sources_log_records_every_stem() -> void:
	var sources: String = FileAccess.get_file_as_string(SOURCES_PATH)
	for field: StringName in STEM_FIELDS:
		assert_str(sources).override_failure_message("%s not in SOURCES.md" % field).contains(String(field))
	assert_str(sources).contains("CC0 | https://opengameart.org")  # music stems


## A layer even slightly longer or shorter would drift off the beat with every loop.
func test_battle_layers_are_as_long_as_the_music_they_join() -> void:
	var map: MusicAmbientMap = load(MAP_PATH) as MusicAmbientMap
	var music: int = _played_frames(map.urgent)
	assert_int(_played_frames(map.urgent_drums)).is_equal(music)
	assert_int(_played_frames(map.urgent_fury)).is_equal(music)
	assert_int(_played_frames(map.urgent_dread)).is_equal(music)


## Counts what is really played: urgent.ogg's own header claims 60 ms too many.
func _played_frames(stream: AudioStream) -> int:
	var once: AudioStreamOggVorbis = stream.duplicate() as AudioStreamOggVorbis
	once.loop = false
	var playback: AudioStreamPlayback = once.instantiate_playback()
	playback.start(0.0)
	var frames: int = 0
	while playback.is_playing() and frames < 44100 * 300:
		frames += playback.mix_audio(1.0, 4096).size()
	return frames


func test_audio_system_applies_the_real_map_to_the_controller_it_creates() -> void:
	var audio: AudioSystem = AudioSystem.new()
	add_child(audio)
	assert_bool(audio.music_ambient.is_stem_playing(MusicAmbientController.MusicState.CONTEMPLATIVE)).is_true()
	assert_bool(audio.music_ambient.is_ambient_base_playing()).is_true()
	remove_child(audio)
	audio.free()

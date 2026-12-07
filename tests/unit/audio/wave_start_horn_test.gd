extends GdUnitTestSuite

## Wave start, slice 2 (auto-improve backlog): the wave_started cue plays the
## procedurally synthesized war horn (tools/audio/synth_war_horn.py), not the
## old 0.7 s Kenney jingle.

const CUE_PATH: String = "res://assets/data/audio/cues/wave_started.tres"
const HORN_PATH: String = "res://assets/audio/sfx/wave_started.wav"
const SOURCES_PATH: String = "res://assets/audio/sfx/SOURCES.md"


func test_wave_start_horn_cue_points_at_the_horn_stream() -> void:
	var entry: AudioCueEntry = load(CUE_PATH) as AudioCueEntry

	assert_object(entry).is_not_null()
	assert_str(String(entry.event_name)).is_equal("wave_started")
	assert_str(entry.stream.resource_path).is_equal(HORN_PATH)


func test_wave_start_horn_is_a_long_mono_two_blast_call() -> void:
	var stream: AudioStreamWAV = load(HORN_PATH) as AudioStreamWAV

	assert_object(stream).is_not_null()
	assert_bool(stream.stereo).is_false()
	assert_int(stream.mix_rate).is_equal(44100)
	# Two blasts (0.42 s + 1.55 s, 0.10 s apart) plus the hall tail: far longer than the 0.69 s jingle.
	assert_float(stream.get_length()).is_between(2.4, 3.2)


func test_wave_start_horn_is_logged_as_synthesized_in_sources() -> void:
	var sources: String = FileAccess.get_file_as_string(SOURCES_PATH)

	assert_str(sources).contains("tools/audio/synth_war_horn.py")
	assert_str(sources).not_contains("jingles_HIT03.ogg")

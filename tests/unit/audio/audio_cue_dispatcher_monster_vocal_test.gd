## Unit tests for monster vocals (monster sounds slice 2, 2026-12-20): a family grunt when a
## monster's attack lands on the hero (a whiff keeps the whiff cue), a pained yelp on a heavy hit
## that leaves the monster alive (light hits and killing blows stay quiet), per-family throttling,
## the cache being cleared on death/breach, and the shipped map carrying both cue sets.
extends GdUnitTestSuite

const FAMILIES: Array[StringName] = [&"march", &"stomp", &"hop", &"scurry", &"flutter"]

var _dispatcher: AudioCueDispatcher


func before_test() -> void:
	_dispatcher = AudioCueDispatcher.new()
	add_child(_dispatcher)
	var map := AudioCueMap.new()
	map.entries = [_entry(&"monster_attack_whiff"), _entry(&"monster_grunt_march"), _entry(&"monster_grunt_stomp"),
			_entry(&"monster_hurt_march"), _entry(&"monster_hurt_hop")]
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


func _spawn(entity_id: int, monster_id: StringName, hp_max: float = 100.0) -> void:
	var ev := MonsterSpawnedEvent.new()
	ev.entity_id = entity_id
	ev.monster_id = monster_id
	ev.grid_position = Vector2i(2, 2)
	ev.hp_max = hp_max
	_dispatcher._on_monster_spawned(ev)


## A dealt hit as MonsterManager reports it, then the next frame's flush.
func _hit(entity_id: int, amount: int, die: bool = false) -> void:
	GEventBus.monster_damage_number_requested.emit(DamageNumberEvent.create(entity_id, Vector2(96, 96), amount, false))
	if die:
		_dispatcher._forget_monster(entity_id)  # what the death event does
	_dispatcher.flush_pending_hurt(true)


func test_monster_vocal_landed_attack_plays_family_grunt() -> void:
	# Arrange
	_spawn(1, &"armored_brute")
	# Act
	GEventBus.monster_hero_attack_resolved.emit(1, true)
	# Assert
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"monster_grunt_stomp")


func test_monster_vocal_whiff_keeps_whiff_cue_and_no_grunt() -> void:
	# Arrange
	_spawn(1, &"goblin_runner")
	# Act
	GEventBus.monster_hero_attack_resolved.emit(1, false)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(1)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"monster_attack_whiff")


func test_monster_vocal_grunts_throttle_per_family_not_across() -> void:
	# Arrange
	_spawn(1, &"goblin_runner")
	_spawn(2, &"goblin_sapper")
	_spawn(3, &"armored_brute")
	# Act
	GEventBus.monster_hero_attack_resolved.emit(1, true)
	GEventBus.monster_hero_attack_resolved.emit(2, true)
	GEventBus.monster_hero_attack_resolved.emit(3, true)
	# Assert: one goblin grunt, one brute grunt
	assert_int(_dispatcher.get_dispatch_count()).is_equal(2)


func test_monster_vocal_heavy_hit_yelps_light_hit_does_not() -> void:
	# Arrange
	_spawn(1, &"goblin_runner", 100.0)
	# Act
	_hit(1, 24)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(0)
	# Act
	_hit(1, 25)
	# Assert
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"monster_hurt_march")


func test_monster_vocal_killing_blow_does_not_yelp() -> void:
	# Arrange
	_spawn(1, &"bog_slime", 100.0)
	# Act: the heavy hit kills; its death arrives before the next frame's flush
	_hit(1, 40, true)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(0)


func test_monster_vocal_yelp_waits_a_frame_and_plays_from_the_hit() -> void:
	# Arrange
	_spawn(1, &"goblin_runner", 100.0)
	# Act
	GEventBus.monster_damage_number_requested.emit(DamageNumberEvent.create(1, Vector2(96, 96), 60, false))
	_dispatcher.flush_pending_hurt()
	# Assert: same frame, nothing yet
	assert_int(_dispatcher.get_dispatch_count()).is_equal(0)
	_dispatcher.flush_pending_hurt(true)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"monster_hurt_march")


func test_monster_vocal_unknown_or_dead_monster_is_silent() -> void:
	# Arrange
	_spawn(1, &"goblin_runner")
	var death := MonsterDiedEvent.new()
	death.entity_id = 1
	death.monster_id = &"goblin_runner"
	death.kill_source = "wave_end"
	GEventBus.monster_died.emit(death)
	# Act
	GEventBus.monster_hero_attack_resolved.emit(1, true)
	GEventBus.monster_hero_attack_resolved.emit(99, true)
	_hit(1, 50)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(0)


func test_monster_vocal_unauthored_family_is_silent() -> void:
	# Arrange: the fixture map has no monster_grunt_hop
	_spawn(1, &"bog_slime")
	# Act
	GEventBus.monster_hero_attack_resolved.emit(1, true)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(0)


func test_monster_vocal_shipped_map_has_three_variants_per_family() -> void:
	# Arrange
	var map: AudioCueMap = load("res://assets/data/audio/audio_cue_map.tres") as AudioCueMap
	var found: Dictionary[StringName, AudioCueEntry] = {}
	for entry: AudioCueEntry in map.entries:
		found[entry.event_name] = entry
	# Assert
	for kind: String in ["grunt", "hurt"]:
		for family: StringName in FAMILIES:
			var cue := StringName("monster_%s_%s" % [kind, family])
			assert_bool(found.has(cue)).override_failure_message("missing %s" % cue).is_true()
			var entry: AudioCueEntry = found[cue]
			assert_bool(entry.spatial).is_true()
			var randomizer := entry.stream as AudioStreamRandomizer
			assert_object(randomizer).is_not_null()
			assert_int(randomizer.streams_count).is_equal(3)

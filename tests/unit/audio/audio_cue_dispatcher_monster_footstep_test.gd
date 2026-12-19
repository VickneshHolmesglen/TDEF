## Unit tests for stomp-family footsteps (monster sounds slice 3, 2026-12-20): brutes, elites and
## bosses thud once per lane cell entered, smaller families stay silent, footfalls are throttled
## across all stompers, louder near the hero, forgotten on death, and the shipped map carries the cue.
extends GdUnitTestSuite

var _dispatcher: AudioCueDispatcher


func before_test() -> void:
	_dispatcher = AudioCueDispatcher.new()
	add_child(_dispatcher)
	var map := AudioCueMap.new()
	var entry := AudioCueEntry.new()
	entry.event_name = AudioCueDispatcher.MONSTER_FOOTSTEP_CUE
	entry.bus = &"SFX"
	entry.spatial = true
	map.entries = [entry]
	_dispatcher.set_cue_map(map)
	_dispatcher._last_monster_footstep_msec = -AudioCueDispatcher.MONSTER_FOOTSTEP_MIN_GAP_MSEC


func after_test() -> void:
	if _dispatcher != null and is_instance_valid(_dispatcher):
		_dispatcher.free()
	_dispatcher = null


func _spawn(entity_id: int, monster_id: StringName) -> void:
	var ev := MonsterSpawnedEvent.new()
	ev.entity_id = entity_id
	ev.monster_id = monster_id
	ev.grid_position = Vector2i(2, 2)
	ev.hp_max = 100.0
	_dispatcher._on_monster_spawned(ev)


func test_monster_footstep_brute_cell_entry_plays_stomp() -> void:
	# Arrange
	_spawn(1, &"armored_brute")
	# Act
	GEventBus.monster_cell_entered.emit(1, Vector2i(3, 2), 1)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(1)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"monster_footstep_stomp")


func test_monster_footstep_small_families_stay_silent() -> void:
	# Arrange
	_spawn(1, &"goblin_runner")
	_spawn(2, &"bog_slime")
	_spawn(3, &"ashwing_moth")
	# Act
	for id: int in [1, 2, 3]:
		GEventBus.monster_cell_entered.emit(id, Vector2i(3, 2), 1)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(0)


func test_monster_footstep_elites_and_bosses_stomp() -> void:
	for monster_id: StringName in [&"forest_troll_elite", &"goblin_warlord_boss", &"rift_sentinel_boss"]:
		assert_that(AudioCueDispatcher.monster_sound_family(monster_id)).is_equal(&"stomp")


func test_monster_footstep_throttled_across_stompers() -> void:
	# Arrange
	_spawn(1, &"armored_brute")
	_spawn(2, &"armored_brute")
	# Act: both step in the same frame, then the first steps again
	GEventBus.monster_cell_entered.emit(1, Vector2i(3, 2), 1)
	GEventBus.monster_cell_entered.emit(2, Vector2i(4, 2), 2)
	GEventBus.monster_cell_entered.emit(1, Vector2i(4, 2), 2)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(1)
	# Act: after the window a new footfall plays
	_dispatcher._last_monster_footstep_msec -= AudioCueDispatcher.MONSTER_FOOTSTEP_MIN_GAP_MSEC
	GEventBus.monster_cell_entered.emit(2, Vector2i(5, 2), 3)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(2)


func test_monster_footstep_louder_near_hero() -> void:
	# Arrange
	_spawn(1, &"armored_brute")
	_dispatcher._hero_cell = Vector2i(3, 2)
	# Act
	GEventBus.monster_cell_entered.emit(1, Vector2i(3, 2), 1)
	var near: float = _dispatcher.get_last_effective_volume_linear()
	_dispatcher._last_monster_footstep_msec -= AudioCueDispatcher.MONSTER_FOOTSTEP_MIN_GAP_MSEC
	GEventBus.monster_cell_entered.emit(1, Vector2i(12, 2), 2)
	var far: float = _dispatcher.get_last_effective_volume_linear()
	# Assert
	assert_float(near).is_greater(far)


func test_monster_footstep_dead_brute_is_forgotten() -> void:
	# Arrange
	_spawn(1, &"armored_brute")
	_dispatcher._forget_monster(1)
	# Act
	GEventBus.monster_cell_entered.emit(1, Vector2i(3, 2), 1)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(0)


func test_monster_footstep_shipped_map_has_three_variants() -> void:
	var map: AudioCueMap = load(AudioCueDispatcher.DEFAULT_CUE_MAP_PATH) as AudioCueMap
	var found: AudioCueEntry = null
	for entry: AudioCueEntry in map.entries:
		if entry.event_name == AudioCueDispatcher.MONSTER_FOOTSTEP_CUE:
			found = entry
	assert_object(found).is_not_null()
	assert_bool(found.spatial).is_true()
	var rnd := found.stream as AudioStreamRandomizer
	assert_object(rnd).is_not_null()
	assert_int(rnd.streams_count).is_equal(3)

extends GdUnitTestSuite

## The Sanctuary town's sounds (2026-12-30): a loop per time of day and the buildings at work.

const BUILDINGS_DIR := "res://assets/data/sanctuary_buildings/"

var _day: TownDayResource
var _sounds: TownSounds
var _views: Dictionary[StringName, TownBuildingView]


func before_test() -> void:
	_day = load(TownDayResource.PATH)
	_views = {}
	for file: String in DirAccess.get_files_at(BUILDINGS_DIR):
		var view: TownBuildingView = auto_free(TownBuildingView.new())
		view.setup(load(BUILDINGS_DIR + file) as SanctuaryBuildingResource)
		add_child(view)
		_views[view.building.building_id] = view
	_sounds = auto_free(TownSounds.new())
	add_child(_sounds)
	_sounds.set_process(false)  # the tests move time themselves
	_sounds.setup(_views)


func _time(id: StringName) -> TownTimeResource:
	for time: TownTimeResource in _day.times:
		if time.id == id:
			return time
	return null


func _work(id: StringName) -> AudioStreamPlayer2D:
	return _sounds.get_node("Work_%s" % id) as AudioStreamPlayer2D


## Everything silent, and nobody due for a long while.
func _rest_all() -> void:
	for id: StringName in _views:
		_work(id).stop()
		_sounds._waits[id] = 1000.0


func test_every_time_of_day_has_a_loop_of_its_own() -> void:
	var heard: Dictionary[String, bool] = {}
	for time: TownTimeResource in _day.times:
		assert_object(time.ambience).override_failure_message("%s is silent" % time.id).is_not_null()
		heard[time.ambience.resource_path] = true
	assert_int(heard.size()).is_equal(_day.times.size())


func test_every_building_has_work_sounds_no_other_building_has() -> void:
	var heard: Dictionary[String, StringName] = {}
	for id: StringName in _views:
		assert_int(_views[id].building.work_sounds.size()).is_greater_equal(2)
		for take: AudioStream in _views[id].building.work_sounds:
			assert_bool(heard.has(take.resource_path)).is_false()
			heard[take.resource_path] = id


func test_first_time_of_day_plays_its_loop_without_the_bell() -> void:
	_sounds.set_time(_time(&"evening"))
	assert_object(_sounds.get_loop().stream).is_same(_time(&"evening").ambience)
	assert_bool(_sounds.get_loop().playing).is_true()
	assert_bool(_time(&"evening").ambience.loop).is_true()
	assert_str(_sounds.get_loop().bus).is_equal("Ambient")
	assert_bool(_work(&"castle").playing).is_false()


func test_moving_on_fades_one_loop_into_the_next_and_strikes_the_bell() -> void:
	# Arrange
	_sounds.set_time(_time(&"evening"))
	_sounds._process(TownSounds.MUFFLE_S)
	var before: AudioStreamPlayer = _sounds.get_loop()
	var full: float = before.volume_linear
	# Act
	_sounds.set_time(TownTimeResource.blend(_time(&"evening"), _time(&"night"), 0.0))
	# Assert
	var after: AudioStreamPlayer = _sounds.get_loop()
	assert_object(after.stream).is_same(_time(&"night").ambience)
	assert_float(before.volume_linear).is_equal_approx(full, 0.001)
	assert_float(after.volume_linear).is_equal_approx(0.0, 0.001)
	assert_bool(_work(&"castle").playing).is_true()
	_sounds._process(TownSounds.TURN_S * 0.5)
	assert_float(before.volume_linear).is_equal_approx(after.volume_linear, 0.001)
	_sounds._process(TownSounds.TURN_S * 0.5 + 0.01)
	assert_float(after.volume_linear).is_equal_approx(full, 0.001)
	assert_bool(before.playing).is_false()


func test_same_time_again_does_not_restart_the_loop() -> void:
	_sounds.set_time(_time(&"day"))
	var loop: AudioStreamPlayer = _sounds.get_loop()
	_sounds.set_time(_time(&"day"))
	assert_object(_sounds.get_loop()).is_same(loop)
	assert_bool(_work(&"castle").playing).is_false()


func test_a_building_is_heard_when_its_wait_is_over() -> void:
	_sounds.set_time(_time(&"day"))
	_rest_all()
	_sounds._waits[&"blacksmith"] = 0.5
	_sounds._process(0.4)
	assert_bool(_work(&"blacksmith").playing).is_false()
	_sounds._process(0.2)
	assert_bool(_work(&"blacksmith").playing).is_true()
	assert_bool(_views[&"blacksmith"].building.work_sounds.has(_work(&"blacksmith").stream)).is_true()
	assert_float(_sounds._waits[&"blacksmith"]).is_greater(10.0)


func test_at_night_only_the_night_folk_are_heard() -> void:
	_sounds.set_time(_time(&"night"))
	_rest_all()
	for id: StringName in _views:
		_sounds._waits[id] = 0.1
	_sounds._process(0.2)
	for id: StringName in _views:
		assert_bool(_work(id).playing).override_failure_message(id).is_equal(_views[id].building.works_at_night)
	assert_bool(_work(&"blacksmith").playing).is_false()
	assert_bool(_work(&"menagerie").playing).is_true()


func test_a_room_muffles_the_town_and_no_new_work_is_heard() -> void:
	# Arrange
	_sounds.set_time(_time(&"day"))
	_sounds._process(TownSounds.MUFFLE_S)
	var outside: float = _sounds.get_loop().volume_linear
	_rest_all()
	_sounds._waits[&"keep"] = 0.1
	# Act
	_sounds.set_indoors(true)
	_sounds._process(TownSounds.MUFFLE_S)
	# Assert
	assert_float(_sounds.get_loop().volume_linear).is_equal_approx(outside * TownSounds.INDOORS, 0.001)
	assert_bool(_work(&"keep").playing).is_false()
	_sounds.set_indoors(false)
	_sounds._process(TownSounds.MUFFLE_S)
	assert_float(_sounds.get_loop().volume_linear).is_equal_approx(outside, 0.001)
	assert_bool(_work(&"keep").playing).is_true()


func test_a_grown_building_is_heard_more_often() -> void:
	for tier: int in range(2, SanctuaryProgress.TIER_COUNT + 1):
		assert_float(TownSounds.wait_for(tier)).is_less(TownSounds.wait_for(tier - 1))

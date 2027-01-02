extends GdUnitTestSuite

## The events that were silent until 2027-01-02: each finds a real sound in the shipped
## cue map, and the ones that repeat or restate themselves stay quiet when they should.

var _dispatcher: AudioCueDispatcher


func before_test() -> void:
	_dispatcher = AudioCueDispatcher.new()
	add_child(_dispatcher)


func after_test() -> void:
	_dispatcher.free()


## The cue `act` plays, or &"" when it plays none.
func _heard(act: Callable) -> StringName:
	var before: int = _dispatcher.get_dispatch_count()
	act.call()
	return _dispatcher.get_last_played_event() if _dispatcher.get_dispatch_count() > before else &""


func test_every_monster_feat_has_its_own_sound() -> void:
	for feat: StringName in [&"dive", &"surface", &"charge", &"charge_boss", &"crystal", &"split", &"tremor",
			&"swoop", &"blow_broken"]:
		assert_str(String(_heard(GEventBus.monster_feat.emit.bind(feat, Vector2(200.0, 200.0))))) \
				.is_equal("monster_feat_%s" % feat)


func test_a_pack_diving_together_sounds_once() -> void:
	_heard(GEventBus.monster_feat.emit.bind(&"dive", Vector2.ZERO))
	assert_str(String(_heard(GEventBus.monster_feat.emit.bind(&"dive", Vector2(64.0, 0.0))))).is_empty()


func test_plain_events_play_their_cue() -> void:
	assert_str(String(_heard(GEventBus.monster_blinked.emit.bind(1, Vector2.ZERO, Vector2.ONE)))).is_equal("monster_blinked")
	assert_str(String(_heard(GEventBus.monster_ward_broken.emit.bind(1, Vector2.ZERO, 0)))).is_equal("monster_ward_broken")
	assert_str(String(_heard(GEventBus.monster_finished.emit.bind(1, Vector2.ZERO)))).is_equal("monster_finished")
	assert_str(String(_heard(GEventBus.final_kill_slowed.emit))).is_equal("final_kill_slowed")
	for star: int in [1, 2, 3]:
		assert_str(String(_heard(GEventBus.mission_star_landed.emit.bind(star)))).is_equal("mission_star_landed_%d" % star)


func test_a_landing_skill_sounds_like_its_element_or_a_plain_blow() -> void:
	assert_str(String(_heard(GEventBus.hero_skill_landed.emit.bind("fire", Vector2.ZERO)))).is_equal("hero_skill_landed_fire")
	assert_str(String(_heard(GEventBus.hero_skill_landed.emit.bind("ice", Vector2.ZERO)))).is_equal("hero_skill_landed_ice")
	assert_str(String(_heard(GEventBus.hero_skill_landed.emit.bind("physical", Vector2.ZERO)))).is_equal("hero_skill_landed")


func test_the_gate_sounds_only_when_it_loses_strength() -> void:
	assert_str(String(_heard(_dispatcher._on_gate_changed.bind(25, 25)))).is_empty()
	assert_str(String(_heard(_dispatcher._on_gate_changed.bind(24, 25)))).is_equal("gate_struck")
	assert_str(String(_heard(_dispatcher._on_gate_changed.bind(25, 25)))).is_empty()


func test_an_objective_sounds_once_when_settled_and_not_after_the_mission() -> void:
	var say: Callable = _dispatcher._on_objective_changed
	assert_str(String(_heard(say.bind(&"goal", 1, 3, MissionObjectives.Status.OPEN)))).is_empty()
	assert_str(String(_heard(say.bind(&"goal", 3, 3, MissionObjectives.Status.MET)))).is_equal("objective_met")
	assert_str(String(_heard(say.bind(&"goal", 3, 3, MissionObjectives.Status.MET)))).is_empty()
	assert_str(String(_heard(say.bind(&"goal", 3, 3, MissionObjectives.Status.FAILED)))).is_equal("objective_lost")
	_dispatcher._mission_over = true
	assert_str(String(_heard(say.bind(&"goal", 3, 3, MissionObjectives.Status.MET)))).is_empty()


func test_a_book_button_turns_a_page() -> void:
	assert_str(String(UiAudioBinder.cue_for(UiAudioBinder.KIND_PAGE))).is_equal("page_turned")


func test_each_earned_star_lands_once_in_order() -> void:
	var row: StarRow = auto_free(StarRow.create(18.0))
	var landed: Array[int] = []
	row.star_landed.connect(func(number: int) -> void: landed.append(number))
	row.stars = 2
	row._set_pop_time(-0.5)
	for i: int in 40:
		row._set_pop_time(-0.5 + 0.03 * i)
	assert_array(landed).is_equal([1, 2])

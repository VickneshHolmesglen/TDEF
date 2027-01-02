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


func test_small_events_play_their_cue() -> void:
	assert_str(String(_heard(GEventBus.hero_stepped.emit.bind(false)))).is_equal("hero_step")
	assert_str(String(_heard(GEventBus.hero_stepped.emit.bind(true)))).is_equal("hero_step_wade")
	for emote: StringName in Hero.EMOTES:
		assert_str(String(_heard(GEventBus.hero_emoted.emit.bind(emote)))).is_equal("hero_emoted_%s" % emote)
	for cue: StringName in [&"gold_tick", &"campaign_road_laid", &"boss_chest_rattled", &"villager_chat", &"merchant_greeting"]:
		assert_str(String(_heard(GEventBus.cue_requested.emit.bind(cue)))).is_equal(String(cue))
	for feat: StringName in [&"raise", &"bond"]:
		assert_str(String(_heard(GEventBus.monster_feat.emit.bind(feat, Vector2.ZERO)))).is_equal("monster_feat_%s" % feat)


func test_a_dare_sounds_when_taken_won_and_lost() -> void:
	assert_str(String(_heard(GEventBus.wave_dare_changed.emit.bind(&"x", WaveDares.State.OFFERED)))).is_empty()
	assert_str(String(_heard(GEventBus.wave_dare_changed.emit.bind(&"x", WaveDares.State.TAKEN)))).is_equal("dare_taken")
	assert_str(String(_heard(GEventBus.wave_dare_changed.emit.bind(&"x", WaveDares.State.WON)))).is_equal("dare_won")
	assert_str(String(_heard(GEventBus.wave_dare_changed.emit.bind(&"x", WaveDares.State.LOST)))).is_equal("dare_lost")


func test_every_skill_casts_with_the_sound_of_its_element_or_school() -> void:
	assert_str(String(AudioCueDispatcher._skill_cue(&"elem_frostbolt"))).is_equal("hero_skill_activated_frost_nova")
	assert_str(String(AudioCueDispatcher._skill_cue(&"elem_poison_nova"))).is_equal("hero_skill_activated_poison")
	assert_str(String(AudioCueDispatcher._skill_cue(&"rng_volley"))).is_equal("hero_bolt_shot")
	assert_str(String(AudioCueDispatcher._skill_cue(&"sup_rally"))).is_equal("hero_skill_activated_blessing")
	for cue: StringName in AudioCueDispatcher.CAST_BY_ELEMENT.values() + AudioCueDispatcher.CAST_BY_SCHOOL.values():
		assert_bool(_dispatcher._lookup.has(cue)).is_true()


func test_support_towers_hum_together_not_one_by_one() -> void:
	var pulse := TowerAuraPulseEvent.new()
	pulse.tower_id = 1
	assert_str(String(_heard(GEventBus.tower_aura_pulse.emit.bind(pulse)))).is_equal("tower_aura_pulse")
	assert_str(String(_heard(GEventBus.tower_aura_pulse.emit.bind(pulse)))).is_empty()


func test_only_heavy_walking_bosses_shake_the_ground() -> void:
	assert_bool(AudioCueDispatcher.is_heavy_boss(&"cairn_ogre_boss")).is_true()
	assert_bool(AudioCueDispatcher.is_heavy_boss(&"iron_colossus_elite")).is_false()
	assert_bool(AudioCueDispatcher.is_heavy_boss(&"goblin_runner")).is_false()

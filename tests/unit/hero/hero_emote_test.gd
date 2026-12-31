extends GdUnitTestSuite

## Idle life and emotes (GDD hero.md Rule 26f): when the hero may emote, the
## order, small idle moves, and what cuts a pose short.

const STEP: float = 0.05

var _hero: Hero
var _emotes: Array[StringName] = []


func before_test() -> void:
	_emotes.clear()
	_hero = auto_free(Hero.new()) as Hero
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero.apply_placeholder_base_stats()
	_hero._phase = Hero.HeroPhase.SCOUT
	GEventBus.hero_emoted.connect(_record)


func after_test() -> void:
	GEventBus.hero_emoted.disconnect(_record)


func _record(emote: StringName) -> void:
	_emotes.append(emote)


func _model() -> UnitModel3D:
	var model := auto_free(UnitModel3D.new()) as UnitModel3D
	add_child(model)
	model.build(Hero.MODEL_ID)
	model.enable_idle_life()
	return model


## Advances the model for `seconds`, walking `moved` px per frame.
func _run(model: UnitModel3D, seconds: float, moved: Vector2 = Vector2.ZERO) -> void:
	for i: int in roundi(seconds / STEP):
		model.advance(Vector3.ZERO, moved, STEP, 1.0)


func test_hero_emote_key_plays_every_emote_in_turn() -> void:
	for i: int in Hero.EMOTES.size() + 1:
		assert_bool(_hero.try_emote()).is_true()
	assert_array(_emotes).is_equal([&"wave", &"salute", &"dance", &"laugh", &"wave"])


func test_hero_emote_refused_while_busy() -> void:
	_hero._input_direction = Vector2.RIGHT
	assert_bool(_hero.try_emote()).is_false()
	_hero._input_direction = Vector2.ZERO
	_hero._repairing = true
	assert_bool(_hero.try_emote()).is_false()
	_hero._repairing = false
	_hero._swing_started = true
	assert_bool(_hero.try_emote()).is_false()
	_hero._swing_started = false
	_hero._phase = Hero.HeroPhase.DEAD
	assert_bool(_hero.try_emote()).is_false()
	assert_array(_emotes).is_empty()


func test_hero_every_emote_has_a_pose_and_words() -> void:
	for emote: StringName in Hero.EMOTES:
		assert_int(Hero.EMOTE_STEPS[emote]).is_less(HeroSwing.KEYS.size())
		var bubble := auto_free(HeroEmoteBubble.new()) as HeroEmoteBubble
		add_child(bubble)
		bubble.setup(emote, func() -> Vector2: return Vector2.ZERO)
		assert_str(bubble.get_text()).is_not_empty().not_contains("HERO_EMOTE")


func test_hero_model_pastime_keys_are_complete_and_in_order() -> void:
	for step: int in range(HeroSwing.FIDGETS[0], HeroSwing.KEYS.size()):
		var last: float = -INF
		for key: Array in HeroSwing.KEYS[step]:
			assert_int(key.size()).is_equal(HeroSwing.OFF_ELBOW + 1)
			assert_float(key[HeroSwing.TIME]).is_greater(last)
			last = key[HeroSwing.TIME]


func test_hero_model_relaxed_hero_makes_small_moves_in_turn() -> void:
	var model: UnitModel3D = _model()
	model.set_relaxed(true)
	var seen: Array[int] = []
	for i: int in 700:
		_run(model, STEP)
		var step: int = model.get_swing().get_step()
		if step != -1 and (seen.is_empty() or seen[-1] != step):
			seen.append(step)
	assert_array(seen.slice(0, 4)).is_equal([8, 9, 10, 8])


func test_hero_model_tense_hero_makes_no_small_moves() -> void:
	var model: UnitModel3D = _model()
	_run(model, 12.0)
	assert_int(model.get_swing().get_start_count()).is_equal(0)


func test_hero_model_monster_in_reach_cuts_a_small_move_short() -> void:
	var model: UnitModel3D = _model()
	model.set_relaxed(true)
	_run(model, UnitModel3D.FIDGET_FIRST_SECONDS + 0.2)
	assert_int(model.get_swing().get_step()).is_equal(HeroSwing.FIDGETS[0])
	model.set_relaxed(false)
	_run(model, HeroSwing.RELEASE_SECONDS + 2.0 * STEP)
	assert_bool(model.get_swing().is_active()).is_false()


func test_hero_model_walking_drops_an_emote_but_not_a_blow() -> void:
	var model: UnitModel3D = _model()
	model.play_swing(HeroSwing.DANCE, Vector2.DOWN, 0.25, 1.0)
	_run(model, 0.4)
	_run(model, 0.3, Vector2(4.0, 0.0))
	assert_bool(model.get_swing().is_active()).is_false()
	model.play_swing(2, Vector2.DOWN, 0.3, 1.0)
	_run(model, 0.3, Vector2(4.0, 0.0))
	assert_int(model.get_swing().get_step()).is_equal(2)


func test_hero_model_pose_leaves_head_and_hand_as_they_were() -> void:
	var model: UnitModel3D = _model()
	_run(model, 0.1)
	var before: Dictionary[int, Quaternion] = {}
	for bone: String in ["head", "hand.R"]:
		var index: int = model._skeleton.find_bone(bone)
		before[index] = model._skeleton.get_bone_pose_rotation(index)
	var head: int = model._skeleton.find_bone("head")
	model.play_swing(HeroSwing.LAUGH, Vector2.DOWN, 0.3, 1.0)
	_run(model, 0.5)
	assert_float(model._skeleton.get_bone_pose_rotation(head).angle_to(before[head])).is_greater(0.05)
	_run(model, 2.0)
	for index: int in before:
		assert_float(model._skeleton.get_bone_pose_rotation(index).angle_to(before[index])).is_less(0.01)


func test_controls_hint_steps_aside_during_a_wave() -> void:
	var line := auto_free(ControlsHintLine.new()) as ControlsHintLine
	add_child(line)
	line._on_mission_phase_changed("SCOUT", "WAVE_ACTIVE", 0.0)
	assert_bool(line.visible).is_false()
	line._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	assert_bool(line.visible).is_true()
	remove_child(line)


func test_emote_action_is_bound() -> void:
	assert_int(InputMap.action_get_events(&"emote").size()).is_equal(2)

extends GdUnitTestSuite

## Dodge roll (GDD hero.md Rule 26a): distance, direction, invulnerability,
## cooldown and its reset on a dodged blow, plus the HUD bar and the effects.

const STEP: float = 1.0 / 60.0

var _hero: Hero
var _tuning: HeroTuning
var _spy: EventBusSpy


func before_test() -> void:
	_hero = Hero.new()
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero.global_position = Vector2(400.0, 300.0)
	_hero._phase = Hero.HeroPhase.COMBAT
	_tuning = HeroTuning.load_default()
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.hero_rolled)


func after_test() -> void:
	_spy.disconnect_all()
	remove_child(_hero)
	_hero.free()


func test_hero_roll_follows_the_walk_input_and_announces_itself() -> void:
	_hero._input_direction = Vector2(0.0, 2.0)
	assert_bool(_hero.try_roll()).is_true()
	assert_vector(_hero._roll_direction).is_equal(Vector2.DOWN)
	assert_int(_spy.count("hero_rolled")).is_equal(1)


func test_hero_roll_from_standing_goes_where_the_hero_last_walked() -> void:
	_hero._input_direction = Vector2.LEFT
	_hero._handle_movement()
	_hero._input_direction = Vector2.ZERO
	_hero.try_roll()
	assert_vector(_hero._roll_direction).is_equal(Vector2.LEFT)


func test_hero_roll_speed_covers_the_tuned_distance_whatever_the_input() -> void:
	_hero._input_direction = Vector2.RIGHT
	_hero.try_roll()
	_hero._input_direction = Vector2.UP  # steering mid-roll does nothing
	_hero._handle_movement()
	var speed: float = _tuning.roll_distance_cells * GGrid.get_cell_size() / _tuning.roll_duration_s
	assert_float(_hero.velocity.x).is_equal_approx(speed, 0.01)
	assert_float(_hero.velocity.y).is_equal_approx(0.0, 0.01)
	_hero._tick_roll(_tuning.roll_duration_s + STEP)
	_hero._handle_movement()
	assert_float(_hero.velocity.x).is_equal_approx(0.0, 0.01)


func test_hero_is_invulnerable_only_for_the_first_part_of_a_roll() -> void:
	assert_bool(_hero.is_invulnerable()).is_false()
	_hero.try_roll()
	_hero._tick_roll(_tuning.roll_invulnerable_s - STEP)
	assert_bool(_hero.is_invulnerable()).is_true()
	_hero._tick_roll(2.0 * STEP)
	assert_bool(_hero.is_invulnerable()).is_false()


func test_hero_roll_waits_for_its_cooldown() -> void:
	_hero.try_roll()
	assert_bool(_hero.try_roll()).is_false()
	_hero._tick_roll(_tuning.roll_cooldown_s - STEP)
	assert_bool(_hero.try_roll()).is_false()
	_hero._tick_roll(2.0 * STEP)
	assert_bool(_hero.try_roll()).is_true()


func test_hero_dodging_a_blow_readies_the_next_roll_once_this_one_ends() -> void:
	_hero.try_roll()
	GEventBus.hero_dodged_blow.emit(7)
	assert_bool(_hero.try_roll()).is_false()
	_hero._tick_roll(_tuning.roll_duration_s + STEP)
	assert_bool(_hero.try_roll()).is_true()


func test_hero_can_roll_while_scouting_but_not_once_dead() -> void:
	_hero.reset_to_defaults()  # what a mission launch leaves behind
	assert_bool(_hero.try_roll()).is_true()
	_hero.reset_to_defaults()  # a retry starts with a fresh roll
	_hero._phase = Hero.HeroPhase.DEAD
	assert_bool(_hero.try_roll()).is_false()


func test_hero_dodge_action_is_bound_to_key_mouse_and_gamepad() -> void:
	var kinds: Array[String] = []
	for event: InputEvent in InputMap.action_get_events(&"dodge"):
		kinds.append(event.get_class())
	assert_array(kinds).contains_exactly_in_any_order(
			["InputEventKey", "InputEventMouseButton", "InputEventJoypadButton"])


func test_hero_roll_sounds_are_in_the_cue_map() -> void:
	var cue_map := load("res://assets/data/audio/audio_cue_map.tres") as AudioCueMap
	var names: Array[StringName] = []
	for entry: AudioCueEntry in cue_map.entries:
		names.append(entry.event_name)
	assert_array(names).contains([&"hero_rolled", &"hero_dodged_blow"])


func test_hero_roll_dust_drops_every_puff_then_frees_itself() -> void:
	var dust := HeroRollDust.new()
	add_child(dust)
	dust.set_process(false)
	dust.setup(Vector2.RIGHT, 0.35, func() -> Vector2: return Vector2(50.0, 50.0), func() -> bool: return false)
	dust._process(0.36)
	assert_int(dust.get_puff_count()).is_equal(HeroRollDust.PUFF_COUNT)
	dust._process(HeroRollDust.PUFF_LIFE_SECONDS)
	assert_bool(dust.is_queued_for_deletion()).is_true()


func test_hero_model_somersault_ends_upright() -> void:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(Hero.MODEL_ID)
	model.play_roll(Vector2.UP, 0.35, 1.3)
	model._pose_roll(0.5)
	assert_float(model._curl.transform.basis.y.y).is_less(0.0)  # head down half way round
	model._pose_roll(1.0)
	assert_bool(model._curl.transform.is_equal_approx(Transform3D.IDENTITY)).is_true()

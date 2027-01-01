extends GdUnitTestSuite

## Sprint (GDD hero.md Rule 26b): speed, when it holds, the blow that breaks it,
## the basic attacks it gives up, plus the run pose and the dust trail.

const STEP: float = 1.0 / 60.0

var _hero: Hero
var _tuning: HeroTuning
var _spy: EventBusSpy


func before_test() -> void:
	_hero = Hero.new()
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero.apply_placeholder_base_stats()
	_hero.global_position = Vector2(400.0, 300.0)
	_hero._phase = Hero.HeroPhase.COMBAT
	_hero._max_hp = 100.0
	_hero._current_hp = 100.0
	_tuning = HeroTuning.load_default()
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.hero_winded)
	_spy.watch(GEventBus.hero_auto_attacked)


func after_test() -> void:
	_spy.disconnect_all()
	remove_child(_hero)
	_hero.free()


func _run_right() -> void:
	_hero._sprint_held = true
	_hero._input_direction = Vector2.RIGHT
	_hero._handle_movement()


func test_hero_sprint_multiplies_the_walk_speed() -> void:
	_run_right()
	assert_bool(_hero.is_sprinting()).is_true()
	assert_float(_hero.velocity.x).is_equal_approx(
			_hero.get_effective_stat(&"move_speed") * _tuning.sprint_speed_multiplier, 0.01)
	assert_float(_hero.velocity.x).is_greater(0.0)


func test_hero_sprint_needs_the_key_and_a_walk_direction() -> void:
	_run_right()
	_hero._input_direction = Vector2.ZERO
	_hero._handle_movement()
	assert_bool(_hero.is_sprinting()).is_false()
	_run_right()
	_hero._sprint_held = false
	_hero._handle_movement()
	assert_bool(_hero.is_sprinting()).is_false()
	assert_float(_hero.velocity.x).is_equal_approx(_hero.get_effective_stat(&"move_speed"), 0.01)


func test_hero_blow_breaks_a_sprint_until_the_hero_has_caught_breath() -> void:
	_run_right()
	GEventBus.hero_damage_taken.emit(5, 0)
	assert_bool(_hero.is_sprinting()).is_false()
	assert_int(_spy.count("hero_winded")).is_equal(1)
	_run_right()
	assert_bool(_hero.is_sprinting()).is_false()
	_hero._physics_process(_tuning.sprint_winded_s - STEP)
	assert_bool(_hero.is_sprinting()).is_false()
	_hero._physics_process(2.0 * STEP)
	assert_bool(_hero.is_sprinting()).is_true()


func test_hero_blow_on_a_walking_hero_does_not_wind() -> void:
	GEventBus.hero_damage_taken.emit(5, 0)
	assert_int(_spy.count("hero_winded")).is_equal(0)
	_run_right()
	assert_bool(_hero.is_sprinting()).is_true()


func test_hero_sprinting_starts_no_basic_attack_but_lands_one_already_swinging() -> void:
	_hero._monster_cache[7] = {"cell": GGrid.world_to_cell(_hero.global_position), "path_step": 1, "hp": 50, "tier": 0}
	_hero.monster_position_source = func(_id: int) -> Vector2: return _hero.global_position
	_run_right()
	_hero._on_attack_timer_timeout()
	assert_int(_spy.count("hero_auto_attacked")).is_equal(0)
	assert_float(_hero._attack_timer.wait_time).is_equal_approx(_tuning.sprint_attack_recovery_s, 0.001)
	_hero._swing_started = true
	_hero._on_attack_timer_timeout()
	assert_int(_spy.count("hero_auto_attacked")).is_equal(1)
	_hero._sprint_held = false
	_hero._handle_movement()
	_hero._on_attack_timer_timeout()
	assert_int(_spy.count("hero_auto_attacked")).is_equal(2)


func test_hero_sprint_carries_on_through_a_roll_at_the_roll_speed() -> void:
	_run_right()
	assert_bool(_hero.try_roll()).is_true()
	_hero._handle_movement()
	assert_float(_hero.velocity.x).is_equal_approx(_hero._roll_speed(), 0.01)
	assert_bool(_hero.is_sprinting()).is_true()


func test_hero_retry_starts_without_a_sprint_or_being_winded() -> void:
	_run_right()
	GEventBus.hero_damage_taken.emit(5, 0)
	_hero.reset_to_defaults()
	assert_bool(_hero.is_sprinting()).is_false()
	assert_float(_hero._winded_remaining).is_equal(0.0)


func test_hero_dead_does_not_sprint() -> void:
	_hero._phase = Hero.HeroPhase.DEAD
	_run_right()
	assert_bool(_hero.is_sprinting()).is_false()


func test_hero_sprint_action_is_bound_to_key_and_gamepad() -> void:
	var kinds: Array[String] = []
	for event: InputEvent in InputMap.action_get_events(&"sprint"):
		kinds.append(event.get_class())
	assert_array(kinds).contains_exactly_in_any_order(["InputEventKey", "InputEventJoypadButton"])


func test_hero_model_leans_into_a_sprint_and_straightens_after() -> void:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(Hero.MODEL_ID)
	model.set_sprinting(true)
	for _i: int in 30:
		model.advance(Vector3.ZERO, Vector2(6.0, 0.0), STEP, 1.3)
	assert_float(model._gait.rotation.z).is_equal_approx(deg_to_rad(UnitModel3D.SPRINT_LEAN_DEGREES), 0.01)
	model.set_sprinting(false)
	for _i: int in 30:
		model.advance(Vector3.ZERO, Vector2(4.0, 0.0), STEP, 1.3)
	assert_float(model._gait.rotation.z).is_equal_approx(0.0, 0.01)


func test_hero_sprint_dust_follows_the_feet_then_frees_itself() -> void:
	var feet: Array[Vector2] = [Vector2.ZERO]
	var dust := HeroSprintDust.new()
	add_child(dust)
	dust.set_process(false)
	var wet: Array[bool] = [false]
	dust.setup(func() -> Vector2: return feet[0], func() -> bool: return wet[0])
	dust._process(STEP)
	assert_int(dust.get_puff_count()).is_equal(0)  # nothing while standing
	for i: int in 3:
		feet[0] = Vector2((i + 1) * HeroSprintDust.PUFF_SPACING_PX, 0.0)
		dust._process(STEP)
	assert_int(dust.get_puff_count()).is_equal(3)
	wet[0] = true  # no dust from water
	feet[0].x += HeroSprintDust.PUFF_SPACING_PX
	dust._process(STEP)
	assert_int(dust.get_puff_count()).is_equal(3)
	dust.stop()
	dust._process(HeroSprintDust.PUFF_LIFE_SECONDS)
	assert_bool(dust.is_queued_for_deletion()).is_true()

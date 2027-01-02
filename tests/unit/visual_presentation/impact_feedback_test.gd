extends GdUnitTestSuite

## ImpactFeedback: trauma-based screen shake and hit stop (impact pass, slice 1).

const STEP: float = 1.0 / 60.0

var _camera: Camera2D
var _impact: ImpactFeedback
var _max_hp: float = 100.0


func _max_hp_of(_entity_id: int) -> float:
	return _max_hp


func _run(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		_impact.step(minf(left, ImpactFeedback.MAX_STEP))
		left -= ImpactFeedback.MAX_STEP


func _died(tier: int) -> MonsterDiedEvent:
	var ev := MonsterDiedEvent.new()
	ev.tier = tier
	return ev


func before_test() -> void:
	_max_hp = 100.0
	_camera = Camera2D.new()
	add_child(_camera)
	_impact = ImpactFeedback.new()
	_impact.setup(_camera, _max_hp_of)
	add_child(_impact)
	_impact.set_process(false)  # stepped by hand for determinism


func after_test() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, null)
	if is_instance_valid(_impact):
		_impact.free()
	_camera.free()
	Engine.time_scale = 1.0


func test_impact_trauma_for_hit_ordinary_hit_is_zero() -> void:
	assert_float(ImpactFeedback.trauma_for_hit(10.0, 100.0, false)).is_equal(0.0)
	assert_float(ImpactFeedback.trauma_for_hit(24.0, 100.0, false)).is_equal(0.0)


func test_impact_trauma_for_hit_scales_with_share_of_max_hp() -> void:
	var at_quarter: float = ImpactFeedback.trauma_for_hit(25.0, 100.0, false)
	var at_half: float = ImpactFeedback.trauma_for_hit(50.0, 100.0, false)
	var overkill: float = ImpactFeedback.trauma_for_hit(500.0, 100.0, false)
	assert_float(at_quarter).is_equal_approx(ImpactFeedback.HEAVY_HIT_TRAUMA_MIN, 0.001)
	assert_float(at_half).is_greater(at_quarter)
	assert_float(overkill).is_equal_approx(ImpactFeedback.HEAVY_HIT_TRAUMA_MAX, 0.001)


func test_impact_trauma_for_hit_crit_always_registers() -> void:
	assert_float(ImpactFeedback.trauma_for_hit(1.0, 100.0, true)).is_equal_approx(ImpactFeedback.CRIT_TRAUMA_BONUS, 0.001)
	assert_float(ImpactFeedback.trauma_for_hit(1.0, 0.0, true)).is_equal_approx(ImpactFeedback.CRIT_TRAUMA_BONUS, 0.001)


func test_impact_shake_offset_falls_off_with_trauma_squared() -> void:
	assert_float(ImpactFeedback.shake_offset_for(1.0)).is_equal(ImpactFeedback.MAX_SHAKE_OFFSET)
	assert_float(ImpactFeedback.shake_offset_for(0.5)).is_equal_approx(ImpactFeedback.MAX_SHAKE_OFFSET * 0.25, 0.001)
	assert_float(ImpactFeedback.shake_offset_for(2.0)).is_equal(ImpactFeedback.MAX_SHAKE_OFFSET)


func test_impact_shake_stacks_clamps_and_decays_back_to_a_still_camera() -> void:
	_impact.shake(0.7)
	_impact.shake(0.7)
	assert_float(_impact.get_trauma()).is_equal(1.0)
	var moved: bool = false
	for i in range(5):
		_impact.step(STEP)
		if _camera.offset != Vector2.ZERO:
			moved = true
		assert_float(_camera.offset.length()).is_less_equal(ImpactFeedback.MAX_SHAKE_OFFSET * 1.5)
	assert_bool(moved).is_true()
	_run(1.0)
	assert_float(_impact.get_trauma()).is_equal(0.0)
	assert_vector(_camera.offset).is_equal(Vector2.ZERO)


func test_impact_reduce_motion_skips_shake() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	_impact.shake(1.0)
	_impact.step(STEP)
	assert_float(_impact.get_trauma()).is_equal(0.0)
	assert_vector(_camera.offset).is_equal(Vector2.ZERO)


func test_impact_hit_stop_slows_time_then_restores_one_x() -> void:
	_impact.hit_stop(0.1)
	assert_bool(_impact.is_hit_stopped()).is_true()
	assert_float(Engine.time_scale).is_equal_approx(ImpactFeedback.HIT_STOP_SCALE, 0.0001)
	_run(0.05)
	_impact.hit_stop(0.01)  # a shorter stop must not cut the running one short
	_run(0.03)
	assert_bool(_impact.is_hit_stopped()).is_true()
	_run(0.05)
	assert_bool(_impact.is_hit_stopped()).is_false()
	assert_float(Engine.time_scale).is_equal(1.0)


func test_impact_hit_stop_restores_the_game_speed_setting() -> void:
	var speed := GameSpeed.new()
	add_child(speed)
	speed.set_speed_index(2)  # 3x
	_impact.hit_stop(0.05)
	assert_float(Engine.time_scale).is_equal_approx(3.0 * ImpactFeedback.HIT_STOP_SCALE, 0.0001)
	_run(0.1)
	assert_float(Engine.time_scale).is_equal(3.0)
	speed.free()


func test_impact_slow_motion_holds_eases_back_and_keeps_the_game_speed_setting() -> void:
	var speed := GameSpeed.new()
	add_child(speed)
	speed.set_speed_index(1)  # 2x
	_impact.slow_motion()
	assert_float(Engine.time_scale).is_equal_approx(2.0 * ImpactFeedback.SLOW_MOTION_SCALE, 0.0001)
	_impact.hit_stop(0.1)  # a boss kill stops time inside its own slow motion
	assert_float(Engine.time_scale).is_equal_approx(2.0 * ImpactFeedback.HIT_STOP_SCALE, 0.0001)
	_run(0.3)
	assert_float(Engine.time_scale).is_equal_approx(2.0 * ImpactFeedback.SLOW_MOTION_SCALE, 0.0001)
	_run(ImpactFeedback.SLOW_MOTION_HOLD - 0.3 + ImpactFeedback.SLOW_MOTION_EASE * 0.5)
	assert_float(Engine.time_scale).is_between(2.0 * ImpactFeedback.SLOW_MOTION_SCALE + 0.1, 1.9)
	_run(ImpactFeedback.SLOW_MOTION_EASE)
	assert_float(_impact.slow_motion_left()).is_equal(0.0)
	assert_float(Engine.time_scale).is_equal(2.0)
	speed.free()


func test_impact_pausing_ends_the_slow_motion() -> void:
	_impact.slow_motion()
	_impact.notification(Node.NOTIFICATION_PAUSED)
	assert_float(_impact.slow_motion_left()).is_equal(0.0)
	assert_float(Engine.time_scale).is_equal(1.0)


func test_impact_kills_shake_and_stop_by_tier() -> void:
	GEventBus.monster_died.emit(_died(0))
	assert_float(_impact.get_trauma()).is_equal(0.0)
	assert_bool(_impact.is_hit_stopped()).is_false()
	GEventBus.monster_died.emit(_died(1))
	assert_float(_impact.get_trauma()).is_equal_approx(ImpactFeedback.KILL_TRAUMA[1], 0.001)
	assert_bool(_impact.is_hit_stopped()).is_true()
	_impact.reset()
	var batch: Array[MonsterDiedEvent] = [_died(2)]
	GEventBus.monsters_died_batch.emit(batch)
	assert_float(_impact.get_trauma()).is_equal_approx(ImpactFeedback.KILL_TRAUMA[2], 0.001)


func test_impact_heavy_hit_shakes_but_ordinary_hit_does_not() -> void:
	var tick := DamageNumberEvent.create(7, Vector2.ZERO, 60, false)
	tick.over_time = true
	GEventBus.monster_damage_number_requested.emit(tick)  # burn, poison, bleed: no shake
	GEventBus.monster_damage_number_requested.emit(DamageNumberEvent.create(7, Vector2.ZERO, 10, false))
	assert_float(_impact.get_trauma()).is_equal(0.0)
	GEventBus.monster_damage_number_requested.emit(DamageNumberEvent.create(7, Vector2.ZERO, 60, false))
	assert_float(_impact.get_trauma()).is_greater(0.0)
	assert_bool(_impact.is_hit_stopped()).is_true()


func test_impact_heavy_hit_stops_are_rate_limited() -> void:
	GEventBus.monster_damage_number_requested.emit(DamageNumberEvent.create(7, Vector2.ZERO, 60, false))
	_run(ImpactFeedback.HEAVY_HIT_STOP + 0.01)
	assert_bool(_impact.is_hit_stopped()).is_false()
	GEventBus.monster_damage_number_requested.emit(DamageNumberEvent.create(7, Vector2.ZERO, 60, false))
	assert_bool(_impact.is_hit_stopped()).is_false()
	_run(ImpactFeedback.HEAVY_HIT_STOP_GAP)
	GEventBus.monster_damage_number_requested.emit(DamageNumberEvent.create(7, Vector2.ZERO, 60, false))
	assert_bool(_impact.is_hit_stopped()).is_true()


func test_impact_a_long_frame_does_not_swallow_the_hit_stop() -> void:
	_impact.hit_stop(0.1)
	_impact.step(0.5)  # one hitch frame
	assert_bool(_impact.is_hit_stopped()).is_true()


func test_impact_reset_returns_camera_and_speed() -> void:
	_impact.shake(1.0)
	_impact.hit_stop(1.0)
	_impact.step(STEP)
	_impact.reset()
	assert_vector(_camera.offset).is_equal(Vector2.ZERO)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_bool(_impact.is_hit_stopped()).is_false()


func test_impact_boss_phase_change_shakes_and_stops() -> void:
	# Act
	GEventBus.boss_phase_changed.emit(7, &"goblin_warlord_boss", 2, Vector2.ZERO)
	# Assert
	assert_float(_impact.get_trauma()).is_equal_approx(ImpactFeedback.BOSS_PHASE_TRAUMA, 0.0001)
	assert_bool(_impact.is_hit_stopped()).is_true()

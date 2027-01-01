extends GdUnitTestSuite

## FinalKillMoment: only the kill that wins the mission gets slow motion and the close-up.
## The events are handed to the node directly: MISSION_COMPLETE on the real bus
## would reach the autoloads.

const KILL_AT := Vector2(600.0, 400.0)

var _camera: Camera2D
var _impact: ImpactFeedback
var _kill_camera: BossEntranceCamera
var _moment: FinalKillMoment


func before_test() -> void:
	_camera = Camera2D.new()
	add_child(_camera)
	_impact = ImpactFeedback.new()
	_impact.setup(_camera, Callable())
	add_child(_impact)
	_impact.set_process(false)
	_kill_camera = BossEntranceCamera.new()
	_kill_camera.setup(_camera)
	add_child(_kill_camera)
	_kill_camera.set_process(false)
	_moment = FinalKillMoment.new()
	_moment.setup(_impact, _kill_camera)
	add_child(_moment)


func after_test() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, null)
	_moment.free()
	_kill_camera.free()
	_impact.free()
	_camera.free()
	Engine.time_scale = 1.0


func _died(source: String) -> MonsterDiedEvent:
	var ev := MonsterDiedEvent.new()
	ev.world_position = KILL_AT
	ev.kill_source = source
	return ev


func _win() -> void:
	_moment._on_mission_phase_changed("WAVE_ACTIVE", FinalKillMoment.WON_PHASE, 0.0)


func test_final_kill_plays_slow_motion_and_close_up_once() -> void:
	_win()
	_moment._on_monster_died(_died("hero"))
	assert_float(Engine.time_scale).is_equal_approx(ImpactFeedback.SLOW_MOTION_SCALE, 0.0001)
	assert_bool(_kill_camera.is_playing()).is_true()
	assert_float(FinalKillMoment.seconds_left(get_tree())).is_greater(1.0)
	_impact.reset()
	_moment._on_monster_died(_died("hero"))
	assert_float(FinalKillMoment.seconds_left(get_tree())).is_equal(0.0)


func test_final_kill_in_a_batch_counts() -> void:
	_win()
	_moment._on_monsters_died_batch([_died("tower"), _died("tower")])
	assert_float(FinalKillMoment.seconds_left(get_tree())).is_greater(1.0)


func test_final_kill_ignores_ordinary_kills_and_force_removals() -> void:
	_moment._on_monster_died(_died("tower"))
	_win()
	_moment._on_monster_died(_died("wave_end"))
	assert_float(FinalKillMoment.seconds_left(get_tree())).is_equal(0.0)
	assert_bool(_kill_camera.is_playing()).is_false()


func test_final_kill_needs_the_kill_in_the_winning_frame() -> void:
	_win()  # the last monster got through the gate
	await get_tree().process_frame
	await get_tree().process_frame
	_moment._on_monster_died(_died("tower"))
	assert_float(FinalKillMoment.seconds_left(get_tree())).is_equal(0.0)


func test_final_kill_reduce_motion_keeps_the_camera_still() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	_win()
	_moment._on_monster_died(_died("tower"))
	assert_bool(_kill_camera.is_playing()).is_false()
	assert_float(FinalKillMoment.seconds_left(get_tree())).is_greater(1.0)

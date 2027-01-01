extends GdUnitTestSuite

## BossEntranceCamera: the camera eases in on a spawning boss, holds, eases back.

const MAP := Rect2(Vector2.ZERO, Vector2(1024.0, 768.0))
const HOME := Vector2(512.0, 384.0)

var _camera: Camera2D
var _entrance: BossEntranceCamera


func _run(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		_entrance.step(minf(left, BossEntranceCamera.MAX_STEP))
		left -= BossEntranceCamera.MAX_STEP


func before_test() -> void:
	_camera = Camera2D.new()
	_camera.position = HOME
	_camera.zoom = Vector2(0.9, 0.9)
	add_child(_camera)
	_entrance = BossEntranceCamera.new()
	_entrance.setup(_camera)
	add_child(_entrance)
	_entrance.set_process(false)  # stepped by hand for determinism


func after_test() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, null)
	_entrance.queue_free()
	_camera.queue_free()


func test_boss_entrance_play_holds_close_up_on_boss() -> void:
	# Arrange: a boss well inside the map
	var boss := Vector2(600.0, 400.0)
	# Act
	assert_bool(_entrance.play(boss, MAP)).is_true()
	_run(BossEntranceCamera.IN_SECONDS + 0.2)
	# Assert
	assert_vector(_camera.position).is_equal_approx(boss, Vector2(0.01, 0.01))
	assert_vector(_camera.zoom).is_equal_approx(Vector2(0.9, 0.9) * BossEntranceCamera.ZOOM_FACTOR, Vector2(0.001, 0.001))


func test_boss_entrance_full_pan_returns_to_fitted_view() -> void:
	_entrance.play(Vector2(900.0, 100.0), MAP)
	_run(BossEntranceCamera.IN_SECONDS + BossEntranceCamera.HOLD_SECONDS + BossEntranceCamera.OUT_SECONDS + 0.1)
	assert_bool(_entrance.is_playing()).is_false()
	assert_vector(_camera.position).is_equal(HOME)
	assert_vector(_camera.zoom).is_equal(Vector2(0.9, 0.9))


func test_boss_entrance_framed_centre_keeps_view_inside_map() -> void:
	# A boss at the off-grid lane entrance (top-left corner, outside the map)
	var centre: Vector2 = BossEntranceCamera.framed_centre(Vector2(-40.0, -40.0), MAP, 2.0)
	# Half the zoomed view (map / 2 / 2) from each edge
	assert_vector(centre).is_equal(Vector2(256.0, 192.0))
	var inside: Vector2 = BossEntranceCamera.framed_centre(Vector2(500.0, 380.0), MAP, 2.0)
	assert_vector(inside).is_equal(Vector2(500.0, 380.0))


func test_boss_entrance_weight_eases_in_holds_and_eases_out() -> void:
	assert_float(BossEntranceCamera.weight_at(0.0)).is_equal(0.0)
	var mid_in: float = BossEntranceCamera.weight_at(BossEntranceCamera.IN_SECONDS * 0.5)
	assert_float(mid_in).is_between(0.4, 0.6)
	assert_float(BossEntranceCamera.weight_at(BossEntranceCamera.IN_SECONDS + 0.5)).is_equal(1.0)
	var end: float = BossEntranceCamera.IN_SECONDS + BossEntranceCamera.HOLD_SECONDS + BossEntranceCamera.OUT_SECONDS
	assert_float(BossEntranceCamera.weight_at(end)).is_equal(0.0)


func test_boss_entrance_second_boss_during_pan_is_ignored() -> void:
	_entrance.play(Vector2(600.0, 400.0), MAP)
	_run(0.2)
	assert_bool(_entrance.play(Vector2(100.0, 100.0), MAP)).is_false()
	_run(5.0)
	assert_vector(_camera.position).is_equal(HOME)


func test_boss_entrance_reduce_motion_skips_pan() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	assert_bool(_entrance.play(Vector2(600.0, 400.0), MAP)).is_false()
	_run(0.3)
	assert_vector(_camera.position).is_equal(HOME)


func test_boss_entrance_leaves_shake_offset_alone() -> void:
	# ImpactFeedback owns Camera2D.offset; the pan must not touch it.
	_camera.offset = Vector2(3.0, -2.0)
	_entrance.play(Vector2(600.0, 400.0), MAP)
	_run(1.0)
	assert_vector(_camera.offset).is_equal(Vector2(3.0, -2.0))


func test_boss_entrance_grid_reinit_cancels_without_restoring() -> void:
	_entrance.play(Vector2(600.0, 400.0), MAP)
	_run(0.6)
	# A retry re-fits the camera, then grid_initialized fires
	_camera.position = Vector2(10.0, 20.0)
	_entrance._on_grid_initialized(16, 12, 64.0)
	_run(1.0)
	assert_bool(_entrance.is_playing()).is_false()
	assert_vector(_camera.position).is_equal(Vector2(10.0, 20.0))


func _died(tier: int, source: String) -> MonsterDiedEvent:
	var ev := MonsterDiedEvent.new()
	ev.tier = tier
	ev.kill_source = source
	ev.world_position = Vector2(900.0, 100.0)
	return ev


## Where a world point sits relative to the middle of the screen.
func _on_screen(world: Vector2) -> Vector2:
	return (world - _camera.position) * _camera.zoom


func test_boss_kill_punches_zoom_and_keeps_boss_in_place_on_screen() -> void:
	var died: MonsterDiedEvent = _died(BossEntranceCamera.BOSS_TIER, "tower")
	var before: Vector2 = _on_screen(died.world_position)
	_entrance._on_monster_died(died)
	_run(BossEntranceCamera.PUNCH_IN_SECONDS + 0.05)
	assert_vector(_camera.zoom).is_equal_approx(Vector2(0.9, 0.9) * BossEntranceCamera.PUNCH_ZOOM, Vector2(0.001, 0.001))
	assert_vector(_on_screen(died.world_position)).is_equal_approx(before, Vector2(0.01, 0.01))
	_run(1.0)
	assert_bool(_entrance.is_punching()).is_false()
	assert_vector(_camera.position).is_equal(HOME)
	assert_vector(_camera.zoom).is_equal(Vector2(0.9, 0.9))


func test_boss_kill_in_a_batch_punches() -> void:
	_entrance._on_monsters_died_batch([_died(0, "tower"), _died(BossEntranceCamera.BOSS_TIER, "tower"), _died(0, "tower")])
	assert_bool(_entrance.is_punching()).is_true()


func test_elite_kills_and_swept_bosses_do_not_punch() -> void:
	_entrance._on_monster_died(_died(1, "tower"))
	_entrance._on_monster_died(_died(BossEntranceCamera.BOSS_TIER, "wave_end"))
	assert_bool(_entrance.is_punching()).is_false()


func test_boss_kill_punch_skipped_under_reduce_motion() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	assert_bool(_entrance.punch(Vector2(600.0, 400.0))).is_false()
	_run(0.1)
	assert_vector(_camera.zoom).is_equal(Vector2(0.9, 0.9))


func test_second_punch_midway_still_returns_to_fitted_view() -> void:
	_entrance.punch(Vector2(900.0, 100.0))
	_run(0.3)
	_entrance.punch(Vector2(100.0, 700.0))
	_run(1.0)
	assert_vector(_camera.position).is_equal(HOME)
	assert_vector(_camera.zoom).is_equal(Vector2(0.9, 0.9))


func test_winning_boss_kill_punches_on_top_of_the_close_up() -> void:
	# The two listeners may run in either order
	for punch_first: bool in [true, false]:
		if punch_first:
			_entrance.punch(Vector2(600.0, 400.0))
			_run(0.1)
		assert_bool(_entrance.play(Vector2(600.0, 400.0), MAP)).is_true()
		if not punch_first:
			_entrance.punch(Vector2(600.0, 400.0))
		_run(1.0)
		assert_bool(_entrance.is_punching()).is_false()
		assert_vector(_camera.zoom).is_equal_approx(Vector2(0.9, 0.9) * BossEntranceCamera.ZOOM_FACTOR, Vector2(0.001, 0.001))
		_run(2.0)
		assert_vector(_camera.position).is_equal(HOME)
		assert_vector(_camera.zoom).is_equal(Vector2(0.9, 0.9))


func test_grid_reinit_drops_a_punch_without_restoring() -> void:
	_entrance.punch(Vector2(600.0, 400.0))
	_run(0.1)
	_camera.position = Vector2(10.0, 20.0)
	_entrance._on_grid_initialized(16, 12, 64.0)
	_run(1.0)
	assert_vector(_camera.position).is_equal(Vector2(10.0, 20.0))

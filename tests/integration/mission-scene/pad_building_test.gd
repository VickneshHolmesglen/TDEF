## Gamepad building (PadBuildCursor + MissionScene + MissionHud): a whole build, trap,
## tower-options and wave start with nothing but gamepad events.
extends GdUnitTestSuite

const RIGHT: Vector2i = Vector2i(1, 0)

var _runner: GdUnitSceneRunner
var _scene: Node2D
var _cursor: PadBuildCursor
var _hud: MissionHud


func before_test() -> void:
	GMissionSelect.reset_to_defaults()
	GMissionSelect._restore_completed = true
	_runner = scene_runner("res://src/scenes/MissionScene.tscn")
	@warning_ignore("unsafe_cast")
	_scene = _runner.scene() as Node2D
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	_cursor = _scene._pad_cursor
	_hud = _scene._hud as MissionHud


func after_test() -> void:
	GMissionSelect.reset_to_defaults()


func _tap(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		_scene.get_viewport().push_input(event)


func _focused() -> Control:
	return _scene.get_viewport().gui_get_focus_owner()


func _free_cell(type: Grid.CellType = Grid.CellType.PLACEABLE) -> Vector2i:
	for y: int in range(2, 10):
		for x: int in range(3, 14):
			var cell := Vector2i(x, y)
			if GGrid.get_cell_type(cell) != type:
				continue
			if type == Grid.CellType.PATH or _scene._tower_system.get_placement_preview_at(
					&"archer", GGrid.cell_to_world(cell)).valid:
				return cell
	return PadBuildCursor.NO_CELL


func _go_to(cell: Vector2i) -> void:
	_cursor.step(cell - _cursor.get_cell())


func test_a_whole_build_with_the_gamepad() -> void:
	_tap(JOY_BUTTON_A)
	assert_bool(_cursor.is_active()).is_true()
	assert_bool(_scene._hero.input_enabled).is_false()
	assert_object(_focused()).is_null()
	_go_to(_free_cell())
	_tap(JOY_BUTTON_A)
	# The press that opened the list must not also buy the tile it lands on.
	assert_str(String(_focused().name)).starts_with("Tower_")
	assert_str(String(_scene._selected_blueprint_id)).is_empty()
	_tap(JOY_BUTTON_A)
	assert_str(String(_scene._selected_blueprint_id)).is_not_empty()
	assert_object(_focused()).is_null()
	_tap(JOY_BUTTON_A)
	assert_int(_scene._tower_system.placed_towers.size()).is_equal(1)
	assert_int(_scene._tower_in_cell(_cursor.get_cell())).is_not_equal(-1)
	assert_str(String(_scene._selected_blueprint_id)).is_empty()


func test_a_on_a_tower_focuses_target_and_x_takes_the_tower_back() -> void:
	_tap(JOY_BUTTON_A)
	_go_to(_free_cell())
	for i: int in 3:
		_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_A)
	assert_object(_focused()).is_same(_hud._planning_cluster._target_button)
	_tap(JOY_BUTTON_B)
	assert_object(_focused()).is_null()
	assert_bool(_cursor.is_active()).is_true()
	_tap(JOY_BUTTON_X)
	assert_int(_scene._tower_system.placed_towers.size()).is_equal(0)


func test_a_on_the_lane_offers_traps_and_lays_one() -> void:
	_tap(JOY_BUTTON_A)
	_go_to(_free_cell(Grid.CellType.PATH))
	_tap(JOY_BUTTON_A)
	assert_str(String(_focused().name)).starts_with("Trap_")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_A)
	assert_int(_scene._path_traps.trap_count()).is_equal(1)


func test_b_steps_back_one_level_at_a_time() -> void:
	_tap(JOY_BUTTON_A)
	_go_to(_free_cell())
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_B)
	assert_str(String(_scene._selected_blueprint_id)).is_empty()
	assert_bool(_cursor.is_active()).is_true()
	_tap(JOY_BUTTON_B)
	assert_bool(_cursor.is_active()).is_false()
	assert_bool(_scene._hero.input_enabled).is_true()


func test_y_starts_the_wave_and_the_cursor_closes() -> void:
	_tap(JOY_BUTTON_A)
	var ready: Array[int] = [0]
	var count: Callable = func() -> void: ready[0] += 1
	GEventBus.player_ready.connect(count)
	_tap(JOY_BUTTON_Y)
	GEventBus.player_ready.disconnect(count)
	assert_int(ready[0]).is_equal(1)
	GEventBus.mission_phase_changed.emit("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	assert_bool(_cursor.is_active()).is_false()
	_tap(JOY_BUTTON_A)
	assert_bool(_cursor.is_active()).is_false()


func test_mouse_input_takes_over_and_drops_the_armed_tower() -> void:
	_tap(JOY_BUTTON_A)
	_go_to(_free_cell())
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_A)
	var jitter := InputEventMouseMotion.new()
	jitter.screen_relative = Vector2(1.0, 0.0)
	_scene.get_viewport().push_input(jitter)
	assert_bool(_cursor.is_active()).is_true()
	var motion := InputEventMouseMotion.new()
	motion.screen_relative = Vector2(20.0, 0.0)
	_scene.get_viewport().push_input(motion)
	assert_bool(_cursor.is_active()).is_false()
	assert_str(String(_scene._selected_blueprint_id)).is_empty()


func test_holding_a_direction_steps_once_then_repeats() -> void:
	_tap(JOY_BUTTON_A)
	_go_to(Vector2i(4, 4))
	_cursor.tick(0.016, RIGHT)
	_cursor.tick(0.1, RIGHT)
	assert_vector(_cursor.get_cell()).is_equal(Vector2i(5, 4))
	_cursor.tick(PadBuildCursor.REPEAT_DELAY, RIGHT)
	assert_vector(_cursor.get_cell()).is_equal(Vector2i(6, 4))
	# Rolling into a diagonal adds the new axis only.
	_cursor.tick(0.016, Vector2i(1, 1))
	assert_vector(_cursor.get_cell()).is_equal(Vector2i(6, 5))


func test_the_cursor_stops_at_the_map_edge() -> void:
	_tap(JOY_BUTTON_A)
	_cursor.step(Vector2i(-99, -99))
	assert_vector(_cursor.get_cell()).is_equal(Vector2i.ZERO)
	_cursor.step(Vector2i(99, 99))
	assert_bool(GGrid.is_in_bounds(_cursor.get_cell())).is_true()
	assert_bool(GGrid.is_in_bounds(_cursor.get_cell() + Vector2i.ONE)).is_false()


func test_lb_holds_the_countdown_and_rb_switches_auto_start() -> void:
	var toggles: Array[bool] = []
	var count: Callable = func() -> void: toggles.append(true)
	GEventBus.countdown_hold_toggled.connect(count)
	_tap(JOY_BUTTON_LEFT_SHOULDER)  # no cursor open: a skill button
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	GEventBus.countdown_hold_toggled.disconnect(count)
	assert_int(toggles.size()).is_equal(1)
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	assert_bool(_hud._auto_start.is_enabled()).is_true()
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	assert_bool(_hud._auto_start.is_enabled()).is_false()


func test_switched_on_hold_and_auto_do_not_widen_the_status_card() -> void:
	var body: Control = _hud._speed_button.get_parent()
	var width: float = body.size.x
	_hud._on_countdown_hold_changed(true)
	_hud._show_auto_start(true)
	assert_float(body.get_combined_minimum_size().x).is_less_equal(width)
	_hud._on_countdown_hold_changed(false)
	assert_float(body.get_combined_minimum_size().x).is_less_equal(width)


func test_prompts_follow_the_step_and_hide_for_the_mouse() -> void:
	_tap(JOY_BUTTON_DPAD_LEFT)
	_scene._refresh_pad_prompts()
	assert_array(_hud._pad_prompts.get_prompts()).is_equal([["A", "HUD_PAD_BUILD"]])
	_tap(JOY_BUTTON_A)
	_scene._refresh_pad_prompts()
	assert_int(_hud._pad_prompts.get_prompts().size()).is_equal(5)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	_scene.get_viewport().push_input(click)
	_scene._refresh_pad_prompts()
	assert_bool(_hud._pad_prompts.visible).is_false()


func test_a_during_a_wave_overcharges_the_nearest_ready_tower() -> void:
	var near: Vector2i = _free_cell()
	assert_bool(_scene._tower_system.place_tower(&"archer", near)).is_true()
	var far: Vector2i = _free_cell()
	assert_bool(_scene._tower_system.place_tower(&"archer", far)).is_true()
	var near_id: int = GGrid.get_occupant(near)
	var far_id: int = GGrid.get_occupant(far)
	_scene._hero.global_position = GGrid.cell_to_world(near)
	GEventBus.mission_phase_changed.emit("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_scene._refresh_pad_target()
	assert_object(_scene._pad_target_ring).is_null()  # no gamepad in use yet
	_tap(JOY_BUTTON_A)
	assert_bool(_scene._tower_system.is_overcharged(near_id)).is_true()
	assert_bool(_scene._tower_system.is_overcharged(far_id)).is_false()
	_scene._refresh_pad_target()
	assert_int(_scene._pad_target_id).is_equal(far_id)
	assert_object(_scene._pad_target_ring).is_not_null()
	_tap(JOY_BUTTON_A)
	assert_bool(_scene._tower_system.is_overcharged(far_id)).is_true()
	# Both cooling: back to the nearest, and the hint counts down.
	_scene._refresh_pad_target()
	_scene._refresh_pad_prompts()
	assert_int(_scene._pad_target_id).is_equal(near_id)
	assert_str(_hud._pad_prompts.get_prompts()[0][1]).is_equal(tr("HUD_PAD_OVERCHARGE_WAIT") % 20)
	GEventBus.mission_phase_changed.emit("WAVE_ACTIVE", "INTERMISSION", 0.0)
	_scene._refresh_pad_target()
	assert_int(_scene._pad_target_id).is_equal(-1)


func test_the_gamepad_never_overcharges_a_support_tower() -> void:
	var cell: Vector2i = _free_cell()
	assert_bool(_scene._tower_system.place_tower(&"rally_banner", cell)).is_true()
	assert_int(_scene._tower_system.overcharge_target(GGrid.cell_to_world(cell))).is_equal(-1)


func test_a_click_on_a_support_tower_mid_wave_costs_nothing_and_says_why() -> void:
	var cell: Vector2i = _free_cell()
	assert_bool(_scene._tower_system.place_tower(&"rally_banner", cell)).is_true()
	var tower_id: int = GGrid.get_occupant(cell)
	GEventBus.mission_phase_changed.emit("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	var reasons: Array[StringName] = []
	var spent: Array[int] = []
	var on_denied: Callable = func(_id: int, reason: StringName, _left: float, _cost: int) -> void: reasons.append(reason)
	var on_gold: Callable = func(delta: int, _source: StringName) -> void: spent.append(delta)
	GEventBus.tower_overcharge_denied.connect(on_denied)
	GEventBus.resources_changed.connect(on_gold)
	var vis: TowerInstance = _scene._tower_visuals[tower_id]
	_scene.overcharge_tower_at(vis.position)
	GEventBus.tower_overcharge_denied.disconnect(on_denied)
	GEventBus.resources_changed.disconnect(on_gold)
	assert_array(reasons).is_equal([TowerSystem.OVERCHARGE_NO_EFFECT])
	assert_array(spent).is_empty()
	assert_bool(_scene._tower_system.is_overcharged(tower_id)).is_false()

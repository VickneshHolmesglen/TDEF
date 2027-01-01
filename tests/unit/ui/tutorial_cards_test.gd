## Unit tests for the tutorial cards: the build-spot marker and spotlight of
## FirstMissionHints, and ContextTips. Handlers are called directly, as in
## game_speed_and_hints_test.gd: real phase events would reach every autoload.
extends GdUnitTestSuite

const GROUND_ONLY_NAMED: Array[StringName] = [&"archer", &"firebolt_turret", &"frostbolt_turret"]
const ANTI_AIR_NAMED: Array[StringName] = [&"longshot_sniper", &"venomdart_turret", &"storm_turret", &"skyhook_ballista"]

var _hints: FirstMissionHints
var _tips: ContextTips


func before_test() -> void:
	_forget_everything()


func after_test() -> void:
	if is_instance_valid(_hints):
		_hints.free()
	if is_instance_valid(_tips):
		_tips.free()
	CoachCard.pad_in_use = false
	_forget_everything()
	GGrid.initialize(GridConfig.new())


func _forget_everything() -> void:
	CoachCard.set_tips_enabled(false)
	CoachCard.set_tips_enabled(true)


## A 7x5 open field with a road along row 2.
func _road_field() -> Array:
	var config := GridConfig.new()
	config.cols = 7
	config.rows = 5
	var road: Array[Vector2i] = []
	for col: int in 7:
		road.append(Vector2i(col, 2))
		for row: int in 5:
			config.cells[Vector2i(col, row)] = Grid.CellType.PATH if row == 2 else Grid.CellType.PLACEABLE
	GGrid.initialize(config)
	return [road]


func _make_tips() -> ContextTips:
	_tips = ContextTips.new()
	add_child(_tips)
	return _tips


# --- FirstMissionHints: where to build ---------------------------------------

func test_best_spot_lies_beside_the_middle_of_the_road() -> void:
	var routes: Array = _road_field()
	var spot: Rect2 = FirstMissionHints.best_spot(Vector2i.ONE, 2.0, routes)
	var cell: Vector2i = GGrid.world_to_cell(spot.get_center())
	assert_int(cell.x).is_equal(3)
	assert_int(absi(cell.y - 2)).is_equal(1)


func test_best_spot_is_one_a_tower_really_fits_on() -> void:
	var routes: Array = _road_field()
	var spot: Rect2 = FirstMissionHints.best_spot(Vector2i.ONE, 2.0, routes)
	GGrid.place_tower(1, GGrid.world_to_cell(spot.get_center()), Vector2i.ONE)
	var next: Rect2 = FirstMissionHints.best_spot(Vector2i.ONE, 2.0, routes)
	assert_bool(GGrid.is_square_placeable(next.get_center(), Vector2i.ONE)).is_true()
	assert_bool(next.is_equal_approx(spot)).is_false()


func test_best_spot_without_a_road_is_empty() -> void:
	_road_field()
	assert_bool(FirstMissionHints.best_spot(Vector2i.ONE, 2.0, []).has_area()).is_false()


func test_picking_a_tower_moves_on_to_placing_and_a_trap_goes_back() -> void:
	_hints = FirstMissionHints.new()
	add_child(_hints)
	_hints._on_mission_phase_changed("", "SCOUT", 0.0)
	_hints._on_tower_blueprint_selected(&"archer")
	assert_int(_hints.get_step()).is_equal(FirstMissionHints.Step.PLACE)
	_hints._on_trap_selected(&"spikes")
	assert_int(_hints.get_step()).is_equal(FirstMissionHints.Step.BUILD)


func test_spotlight_frames_the_control_of_the_step_and_goes_with_the_card() -> void:
	var button: Button = auto_free(Button.new())
	add_child(button)
	button.position = Vector2(40.0, 60.0)
	button.size = Vector2(100.0, 30.0)
	_hints = FirstMissionHints.new()
	_hints.target_source = func(step: FirstMissionHints.Step) -> Rect2:
		return button.get_global_rect() if step == FirstMissionHints.Step.BUILD else Rect2()
	add_child(_hints)
	_hints._on_mission_phase_changed("", "SCOUT", 0.0)
	_hints._process(0.0)
	assert_object(_hints._spotlight.get_rect_shown()).is_equal(button.get_global_rect())
	_hints._on_mission_phase_changed("SCOUT", "DEFEAT", 0.0)
	_hints._process(0.0)
	assert_bool(_hints._spotlight.visible).is_false()


func test_hints_stay_away_when_tips_are_switched_off() -> void:
	CoachCard.set_tips_enabled(false)
	_hints = FirstMissionHints.new()
	add_child(_hints)
	assert_int(_hints.get_step()).is_equal(FirstMissionHints.Step.DONE)
	assert_bool(GEventBus.tower_placed.is_connected(_hints._on_tower_placed)).is_false()


# --- CoachCard ----------------------------------------------------------------

func test_every_text_names_real_controls_on_both_devices() -> void:
	var keys: Array[StringName] = []
	for step: FirstMissionHints.Step in [FirstMissionHints.Step.BUILD, FirstMissionHints.Step.PLACE,
			FirstMissionHints.Step.READY, FirstMissionHints.Step.HERO, FirstMissionHints.Step.INTERMISSION]:
		keys.append_array(FirstMissionHints.keys_for(step))
	for id: StringName in ContextTips.TIPS:
		keys.append_array(ContextTips.keys_for(id))
	for key: StringName in keys:
		for pad: bool in [false, true]:
			var text: String = CoachCard.text_for(key, pad)
			assert_str(text).is_not_equal(String(key)).is_not_empty().not_contains("{")
			var unbound: bool = text.replace("F1 - F9", "").split(" ").has(ControlsGrid.NONE)
			assert_bool(unbound).override_failure_message("%s names a control without a binding: %s" % [key, text]).is_false()


func test_repair_tip_names_the_key_or_the_button() -> void:
	assert_str(CoachCard.text_for(&"TIP_REPAIR_BODY", false)).contains("hold E ")
	assert_str(CoachCard.text_for(&"TIP_REPAIR_BODY", true)).contains(tr("CONTROLS_DPAD_UP"))


func test_flyer_tip_names_towers_that_do_what_it_says() -> void:
	var text: String = CoachCard.text_for(&"TIP_FLYER_BODY", false)
	var blueprints: Dictionary = GGameDataRegistry.get_all_tower_blueprints()
	for id: StringName in GROUND_ONLY_NAMED + ANTI_AIR_NAMED:
		var data: TowerBlueprintData = blueprints[id]
		assert_str(text).contains(data.display_name.trim_suffix(" Turret").trim_suffix(" Tower"))
		assert_bool(data.weapon.projectile_type in TowerSystem.GROUND_ONLY_TYPES).is_equal(id in GROUND_ONLY_NAMED)


func test_card_steps_left_of_whatever_it_would_cover() -> void:
	_make_tips()
	var side := Rect2(700.0, 0.0, 400.0, 2000.0)
	_tips.side_source = func() -> Array[Rect2]: return [side]
	_tips.show_card(&"TIP_GATE_TITLE", &"TIP_GATE_BODY")
	assert_bool(_tips.get_rect().intersects(side)).is_false()


# --- ContextTips ----------------------------------------------------------------

func test_first_flyer_brings_its_tip_once_per_install() -> void:
	_make_tips()
	_tips._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	var moth := MonsterSpawnedEvent.new()
	moth.monster_id = &"ashwing_moth"
	_tips._on_monster_spawned(moth)
	_tips._on_monster_spawned(moth)
	_tips._process(0.0)
	assert_str(_tips.get_current()).is_equal("flyer")
	assert_bool(_tips.visible).is_true()
	_tips.free()
	_make_tips()
	_tips._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_tips._on_monster_spawned(moth)
	_tips._process(0.0)
	assert_str(_tips.get_current()).is_empty()


func test_tips_come_one_at_a_time_and_after_the_first_mission_hints() -> void:
	_make_tips()
	_tips._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_hints = FirstMissionHints.new()
	add_child(_hints)
	_tips.hints = _hints
	_hints.visible = true
	_tips.request(&"gate")
	_tips.request(&"repair")
	_tips._process(0.0)
	assert_str(_tips.get_current()).is_empty()
	_hints.visible = false
	_tips._process(0.0)
	assert_str(_tips.get_current()).is_equal("gate")
	_tips._process(CoachCard.INFO_HOLD_SECONDS + 0.1)
	_tips.visible = false  # the fade
	assert_str(_tips.get_current()).is_empty()
	_tips._process(ContextTips.PAUSE)
	assert_str(_tips.get_current()).is_equal("repair")


func test_a_tip_that_waited_too_long_is_dropped_but_not_marked_seen() -> void:
	_make_tips()
	_tips._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_tips.request(&"cache")
	_tips._process(ContextTips.MAX_WAIT + 1.0)
	assert_str(_tips.get_current()).is_empty()
	assert_array(ContextTips.get_seen()).is_empty()
	_tips.request(&"cache")
	_tips._process(0.0)
	assert_str(_tips.get_current()).is_equal("cache")


func test_a_wave_tip_leaves_when_the_wave_ends() -> void:
	_make_tips()
	_tips._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_tips.request(&"repair")
	_tips._process(0.0)
	_tips._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	assert_str(_tips.get_current()).is_empty()


func test_the_boon_tip_goes_once_a_boon_is_picked() -> void:
	_make_tips()
	_tips._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	_tips._on_boon_offer_changed([&"sharpened_heads"] as Array[StringName], 1)
	_tips._process(0.0)
	assert_str(_tips.get_current()).is_equal("boon")
	_tips._on_boon_offer_changed([] as Array[StringName], 0)
	assert_str(_tips.get_current()).is_empty()


func test_tips_read_at_the_same_pace_at_triple_speed() -> void:
	Engine.time_scale = 3.0
	assert_float(CoachCard.real_seconds(0.3)).is_equal_approx(0.1, 0.0001)
	Engine.time_scale = 1.0


func test_switched_off_tips_never_show() -> void:
	CoachCard.set_tips_enabled(false)
	_make_tips()
	assert_bool(GEventBus.monster_spawned.is_connected(_tips._on_monster_spawned)).is_false()
	assert_bool(_tips.is_processing()).is_false()

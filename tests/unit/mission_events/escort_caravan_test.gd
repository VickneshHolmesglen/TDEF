extends GdUnitTestSuite
## Escort missions (design/quick-specs/escort-mission-2026-12-25.md): legs and
## camps, who strikes the caravan, mending, losing it, the forked lane, and the
## Mission Select option.

const ESCORT: PackedStringArray = ["escort"]
## The Gap's wave count.
const WAVES: int = 8
const FORK: Vector2i = Vector2i(3, 5)

var _grid: Grid
var _manager: MonsterManager
var _caravan: EscortCaravan
var _lane: Array[Vector2i] = []
var _spy: EventBusSpy


func before_test() -> void:
	_grid = Grid.new()
	add_child(_grid)
	_grid.initialize(_config())
	_lane = _row_lane()
	_manager = auto_free(MonsterManager.new())
	_caravan = EscortCaravan.new()
	_caravan.grid = _grid
	_caravan.monster_manager = _manager
	_caravan.lane_source = func() -> Array[Vector2i]: return _lane
	add_child(_caravan)
	_caravan.set_physics_process(false)
	_spy = EventBusSpy.new()
	for bus_signal: Signal in [GEventBus.caravan_set_out, GEventBus.caravan_strength_changed,
			GEventBus.caravan_camped, GEventBus.caravan_lost, GEventBus.caravan_delivered]:
		_spy.watch(bus_signal)


func after_test() -> void:
	_spy.disconnect_all()
	_caravan.free()
	_grid.free()


## A 12x11 field with a straight lane along row 5 and a fork from column 3 to 8.
func _config() -> GridConfig:
	var config := GridConfig.new()
	config.cols = 12
	config.rows = 11
	for row: int in 11:
		for col: int in 12:
			config.cells[Vector2i(col, row)] = Grid.CellType.PLACEABLE
	for col: int in range(1, 11):
		config.cells[Vector2i(col, 5)] = Grid.CellType.PATH
	config.cells[Vector2i(0, 5)] = Grid.CellType.SPAWN
	config.cells[Vector2i(11, 5)] = Grid.CellType.GOAL
	config.fork_cell = FORK
	for col: int in range(4, 8):
		config.fork_main.append(Vector2i(col, 5))
	for cell: Vector2i in _side_cells():
		config.fork_side.append(cell)
		config.cells[cell] = Grid.CellType.PATH
	return config


func _side_cells() -> Array[Vector2i]:
	return [Vector2i(3, 4), Vector2i(3, 3), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2),
			Vector2i(6, 2), Vector2i(7, 2), Vector2i(8, 2), Vector2i(8, 3), Vector2i(8, 4)]


func _row_lane() -> Array[Vector2i]:
	var lane: Array[Vector2i] = []
	for col: int in 12:
		lane.append(Vector2i(col, 5))
	return lane


func _launch(modifiers: PackedStringArray = ESCORT) -> void:
	_caravan._on_mission_launched("the_gap", modifiers, 1)


func _start_wave(number: int) -> void:
	_caravan._on_wave_started(number, WAVES, 1.0)


func _monster(id: int, offset: Vector2 = Vector2.ZERO, tier: int = 0) -> MonsterEntity:
	var entity: MonsterEntity = auto_free(MonsterEntity.new())
	entity.entity_id = id
	entity.resource = MonsterResource.new()
	entity.resource.tier = tier
	entity.lifecycle_state = MonsterEntity.State.ACTIVE
	entity.position = _caravan.get_position() + offset
	add_child(entity)
	_manager.active_monsters.append(entity)
	return entity


func _run(seconds: float) -> void:
	for i: int in roundi(seconds / 0.1):
		_caravan.tick(0.1)


func test_escort_without_the_modifier_there_is_no_caravan() -> void:
	_launch(PackedStringArray())
	_start_wave(1)
	assert_bool(_caravan.is_active()).is_false()
	assert_vector(_caravan.get_position()).is_equal(Vector2.INF)
	assert_int(_spy.count("caravan_set_out")).is_equal(0)


func test_escort_sets_out_near_the_gate_facing_the_portal() -> void:
	_launch()
	var gate: Vector2 = _grid.cell_to_world(Vector2i(11, 5))
	var length: float = gate.distance_to(_grid.cell_to_world(Vector2i(0, 5)))
	assert_int(_spy.count("caravan_set_out")).is_equal(1)
	assert_float(gate.distance_to(_caravan.get_position())).is_equal_approx(length * _caravan.numbers.start_share, 0.5)
	assert_float(_caravan.get_point_ahead(50.0).x).is_less(_caravan.get_position().x)


func test_escort_waits_for_the_routes_when_launched_before_them() -> void:
	var lane: Array[Vector2i] = _lane
	_lane = []
	_launch()
	assert_bool(_caravan.is_active()).is_false()
	_lane = lane
	_caravan._on_templates_ready(1, 0.0)
	assert_bool(_caravan.is_active()).is_true()


func test_escort_travels_one_leg_per_wave_and_ends_at_its_last_camp() -> void:
	_launch()
	var gate: Vector2 = _grid.cell_to_world(Vector2i(11, 5))
	var length: float = 11.0 * _grid.get_cell_size()
	_run(5.0)
	assert_float(gate.distance_to(_caravan.get_position())).is_equal_approx(
			length * _caravan.numbers.start_share, 0.5)  # nothing moves before the first wave
	for wave: int in range(1, WAVES + 1):
		var camp: Vector2 = _caravan.get_way_to_next_camp()[-1]  # shown while it rests
		_start_wave(wave)
		_run(60.0)
		assert_vector(_caravan.get_position()).is_equal_approx(camp, Vector2(0.5, 0.5))
		_caravan._on_wave_completed(wave, 0, false)
	assert_int(_spy.count("caravan_camped")).is_equal(WAVES)
	assert_float(gate.distance_to(_caravan.get_position())).is_equal_approx(length * _caravan.numbers.end_share, 0.5)
	assert_int(_caravan.get_way_to_next_camp().size()).is_equal(0)


func test_escort_finishes_the_leg_after_a_quick_wave() -> void:
	_launch()
	_start_wave(1)
	var camp: Vector2 = _caravan.get_way_to_next_camp()[-1]
	_caravan._on_wave_completed(1, 0, false)
	_run(30.0)
	assert_vector(_caravan.get_position()).is_equal_approx(camp, Vector2(0.5, 0.5))


func test_escort_monsters_beside_it_strike_by_tier_and_hold_it_up() -> void:
	_launch()
	_start_wave(1)
	var at: Vector2 = _caravan.get_position()
	_monster(1)
	_monster(2, Vector2(20.0, 0.0), 1)
	_monster(3, Vector2(-20.0, 0.0), 2)
	_monster(4, Vector2(-400.0, 0.0), 2)  # out of reach
	var numbers: EscortCaravanResource = _caravan.numbers
	var per_round: int = numbers.blow_standard + numbers.blow_elite + numbers.blow_boss
	_caravan.tick(0.1)
	assert_int(_caravan.get_strength()).is_equal(numbers.strength - per_round)
	_run(numbers.blow_interval_s - 0.3)
	assert_int(_caravan.get_strength()).is_equal(numbers.strength - per_round)
	_run(0.5)
	assert_int(_caravan.get_strength()).is_equal(numbers.strength - 2 * per_round)
	assert_vector(_caravan.get_position()).is_equal(at)


func test_escort_stunned_taunted_burrowed_and_flying_monsters_leave_it_alone() -> void:
	_launch()
	_start_wave(1)
	_monster(1).stun_remaining = 5.0
	_monster(2).taunt_remaining = 5.0
	_monster(3).burrowed = true
	_monster(4).resource.movement_type = "flying"
	assert_bool(_manager.active_monsters[3].resource.is_flying()).is_true()
	_run(0.5)
	assert_int(_caravan.get_strength()).is_equal(_caravan.numbers.strength)


func test_escort_losing_it_is_reported_once() -> void:
	_launch()
	_start_wave(1)
	for id: int in 8:
		_monster(id, Vector2.ZERO, 2)
	_run(6.0)
	assert_int(_caravan.get_strength()).is_equal(0)
	assert_int(_spy.count("caravan_lost")).is_equal(1)
	assert_bool(_caravan.is_active()).is_false()
	_caravan._on_mission_phase_changed("WAVE_ACTIVE", "MISSION_COMPLETE", 0.0)
	assert_int(_spy.count("caravan_delivered")).is_equal(0)
	_launch()  # retry
	assert_bool(_caravan.is_active()).is_true()
	assert_int(_caravan.get_strength()).is_equal(_caravan.numbers.strength)


func test_escort_loss_ends_the_mission_in_defeat() -> void:
	var waves: WaveManager = auto_free(WaveManager.new())
	add_child(waves)
	waves._phase = WaveManager.Phase.WAVE_ACTIVE
	GEventBus.caravan_lost.emit(Vector2.ZERO)
	assert_int(waves._phase).is_equal(WaveManager.Phase.DEFEAT)
	waves._phase = WaveManager.Phase.MISSION_COMPLETE
	GEventBus.caravan_lost.emit(Vector2.ZERO)
	assert_int(waves._phase).is_equal(WaveManager.Phase.MISSION_COMPLETE)


func test_escort_mends_after_a_wave_and_under_the_hammer() -> void:
	_launch()
	_start_wave(1)
	for id: int in 4:
		_monster(id, Vector2.ZERO, 2)
	_caravan.tick(0.1)
	var numbers: EscortCaravanResource = _caravan.numbers
	var worn: int = numbers.strength - 4 * numbers.blow_boss
	assert_bool(_caravan.is_repairable_from(_caravan.get_position(), 1.0)).is_true()
	assert_bool(_caravan.is_repairable_from(_caravan.get_position() + Vector2(400.0, 0.0), 1.0)).is_false()
	_caravan.repair_blow()
	assert_int(_caravan.get_strength()).is_equal(worn + numbers.hammer_points)
	_caravan._on_wave_completed(1, 0, false)
	assert_int(_caravan.get_strength()).is_equal(
			worn + numbers.hammer_points + ceili(numbers.strength * numbers.camp_repair_share))
	for i: int in numbers.strength:
		_caravan.repair_blow()
	assert_int(_caravan.get_strength()).is_equal(numbers.strength)
	assert_bool(_caravan.is_repairable_from(_caravan.get_position(), 1.0)).is_false()


func test_escort_lane_switch_is_blocked_only_inside_the_fork() -> void:
	_launch()
	assert_bool(_caravan.is_in_fork()).is_false()
	_start_wave(4)  # half way: past the merge, on the main lane
	_run(60.0)
	assert_bool(_caravan.is_in_fork()).is_true()


func test_escort_keeps_its_place_on_the_new_route_after_a_switch() -> void:
	_launch()
	var at: Vector2 = _caravan.get_position()
	_lane = [Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5), FORK]
	_lane.append_array(_side_cells())
	for col: int in range(8, 12):
		_lane.append(Vector2i(col, 5))
	_caravan._on_lane_switched(FORK, 1)
	assert_vector(_caravan.get_position()).is_equal_approx(at, Vector2(0.5, 0.5))
	_start_wave(6)
	_run(60.0)
	assert_bool(_side_cells().has(_grid.world_to_cell(_caravan.get_position()))).is_true()


func test_escort_reward_only_with_the_modifier() -> void:
	assert_float(EscortCaravan.reward_mult_for(PackedStringArray())).is_equal(1.0)
	assert_float(EscortCaravan.reward_mult_for(ESCORT)).is_equal(_caravan.numbers.reward_mult)
	assert_float(_caravan.numbers.reward_mult).is_greater(1.0)


func test_escort_lantern_lights_the_night() -> void:
	_launch()
	var night: NightLights = auto_free(NightLights.new())
	night.numbers = load(NightLights.NUMBERS_PATH)
	night.night = true
	night.refresh()
	assert_bool(night.is_dark_at(_caravan.get_position())).is_true()
	night.caravan_position_source = _caravan.get_position
	night.refresh()
	assert_bool(night.is_dark_at(_caravan.get_position())).is_false()


func test_escort_option_needs_a_clear_and_excludes_endless() -> void:
	var ms: MissionSelect = auto_free(MissionSelect.new())
	ms.campaign_locks_enabled = true
	ms._restore_completed = true
	ms.select_mission("the_gap")
	ms.set_difficulty_tier(1)
	ms.set_escort(true)
	assert_bool(ms.is_escort_selected()).is_false()
	ms.record_completion("the_gap", 1, 100.0)
	ms.set_endless(true)
	ms.set_escort(true)
	assert_bool(ms.is_escort_selected()).is_true()
	assert_bool(ms.is_endless_selected()).is_false()
	ms.set_endless(true)
	assert_bool(ms.is_escort_selected()).is_false()
	ms.set_escort(true)
	ms.set_difficulty_tier(2)  # not cleared yet
	assert_bool(ms.is_escort_selected()).is_false()


func test_escort_launch_sends_the_modifier() -> void:
	var ms: MissionSelect = auto_free(MissionSelect.new())
	ms._restore_completed = true
	ms.campaign_locks_enabled = false
	ms.select_mission("the_gap")
	ms.set_escort(true)
	var sent: Array[PackedStringArray] = []
	var listen: Callable = func(_id: String, modifiers: PackedStringArray, _tier: int) -> void: sent.append(modifiers)
	GEventBus.mission_launched.connect(listen)
	ms.confirm_launch()
	GEventBus.mission_launched.disconnect(listen)
	assert_int(sent.size()).is_equal(1)
	assert_bool(sent[0].has("escort")).is_true()

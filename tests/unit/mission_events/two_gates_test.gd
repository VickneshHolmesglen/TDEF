extends GdUnitTestSuite
## Two-gate missions (design/quick-specs/two-gates-2026-12-26.md): generated
## layouts and routes, who goes for which gate, strength, marks, losing a gate,
## and the Mission Select option.

const TWO: PackedStringArray = ["two_gates"]
const WAVES: int = 8
const EAST: Vector2i = Vector2i(9, 5)
const NORTH: Vector2i = Vector2i(6, 0)

var _grid: Grid
var _manager: MonsterManager
var _gates: TwoGates
var _spy: EventBusSpy


func before_test() -> void:
	_grid = Grid.new()
	add_child(_grid)
	_grid.initialize(_config())
	_manager = auto_free(MonsterManager.new())
	_gates = TwoGates.new()
	_gates.grid = _grid
	_gates.monster_manager = _manager
	add_child(_gates)
	_spy = EventBusSpy.new()
	for bus_signal: Signal in [GEventBus.gates_placed, GEventBus.gate_marked,
			GEventBus.gate_strength_changed, GEventBus.gate_lost]:
		_spy.watch(bus_signal)


func after_test() -> void:
	_spy.disconnect_all()
	_gates.free()
	_grid.free()


## A 10x8 field: a straight lane along row 5, and a way north from column 3.
func _config() -> GridConfig:
	var config := GridConfig.new()
	config.cols = 10
	config.rows = 8
	config.cell_size = 64.0
	var cells: Dictionary[Vector2i, int] = {}
	for col: int in 10:
		for row: int in 8:
			var inside: bool = col > 0 and col < 9 and row > 0 and row < 7
			cells[Vector2i(col, row)] = Grid.CellType.PLACEABLE if inside else Grid.CellType.BLOCKED
	for col: int in range(1, 9):
		cells[Vector2i(col, 5)] = Grid.CellType.PATH
	for cell: Vector2i in [Vector2i(3, 4), Vector2i(3, 3), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2),
			Vector2i(6, 2), Vector2i(6, 1)]:
		cells[cell] = Grid.CellType.PATH
	cells[Vector2i(0, 5)] = Grid.CellType.SPAWN
	cells[NORTH] = Grid.CellType.GOAL
	cells[EAST] = Grid.CellType.GOAL
	config.cells = cells
	return config


func _launch(modifiers: PackedStringArray = TWO) -> void:
	_gates._on_mission_launched("the_gap", modifiers, 1)


func _pathfinding() -> PathfindingSystem:
	var pathfinding := PathfindingSystem.new()
	pathfinding._inject(_grid, GEventBus)
	add_child(pathfinding)
	auto_free(pathfinding)
	pathfinding._on_mission_phase_changed("", "SCOUT", 0.0)
	return pathfinding


func test_two_gates_without_the_modifier_nothing_changes() -> void:
	_launch([])
	assert_bool(_gates.is_active()).is_false()
	assert_that(_gates.choose_gate(false)).is_equal(TwoGates.NO_GATE)
	assert_that(_gates.choose_gate(true)).is_equal(TwoGates.NO_GATE)
	GEventBus.gate_reached.emit(EAST, 2, false)
	_gates._on_wave_completed(1, 0, false)
	assert_int(_spy.count("gate_strength_changed")).is_equal(0)
	assert_int(_spy.count("gate_marked")).is_equal(0)


func test_two_gates_start_whole_with_the_main_lanes_gate_marked() -> void:
	_launch()
	assert_array(_gates.get_gates()).contains_exactly([EAST, NORTH])
	assert_that(_gates.get_marked_gate()).is_equal(EAST)
	assert_int(_gates.get_strength(EAST)).is_equal(_gates.numbers.strength)
	assert_int(_gates.get_strength(NORTH)).is_equal(_gates.numbers.strength)


func test_two_gates_every_fourth_strays_and_leaders_never_do() -> void:
	_launch()
	var chosen: Array[Vector2i] = []
	for i: int in 8:
		assert_that(_gates.choose_gate(true)).is_equal(EAST)
		chosen.append(_gates.choose_gate(false))
	assert_int(chosen.count(NORTH)).is_equal(2)
	assert_that(chosen[3]).is_equal(NORTH)


func test_two_gates_leaks_cost_the_gate_they_reach_by_tier() -> void:
	_launch()
	GEventBus.gate_reached.emit(EAST, 0, false)
	GEventBus.gate_reached.emit(EAST, 1, false)
	GEventBus.gate_reached.emit(NORTH, 2, false)
	GEventBus.gate_reached.emit(Vector2i(0, 5), 2, false)  # a thief back at its portal
	assert_int(_gates.get_strength(EAST)).is_equal(11)
	assert_int(_gates.get_strength(NORTH)).is_equal(5)
	assert_int(_spy.count("gate_lost")).is_equal(0)


func test_two_gates_falls_once() -> void:
	_launch()
	for i: int in 3:
		GEventBus.gate_reached.emit(NORTH, 2, false)
	assert_int(_gates.get_strength(NORTH)).is_equal(0)
	assert_int(_spy.count("gate_lost")).is_equal(1)


func test_two_gates_mend_between_waves_up_to_full() -> void:
	_launch()
	_gates._on_wave_started(1, WAVES, 1.0)
	GEventBus.gate_reached.emit(EAST, 1, false)
	GEventBus.gate_reached.emit(EAST, 1, false)
	GEventBus.gate_reached.emit(NORTH, 0, false)
	_gates._on_wave_completed(1, 0, false)
	assert_int(_gates.get_strength(EAST)).is_equal(11)
	assert_int(_gates.get_strength(NORTH)).is_equal(15)


func test_two_gates_mark_never_stays_a_third_wave() -> void:
	_launch()
	var marks: Array[Vector2i] = [_gates.get_marked_gate()]
	for wave: int in range(1, 40):
		_gates._on_wave_started(wave, 40, 1.0)
		_gates._on_wave_completed(wave, 0, false)
		marks.append(_gates.get_marked_gate())
	for i: int in range(2, marks.size()):
		assert_bool(marks[i] == marks[i - 1] and marks[i] == marks[i - 2]).is_false()
	assert_bool(marks.has(EAST) and marks.has(NORTH)).is_true()
	var before: int = _spy.count("gate_marked")
	_gates._on_wave_completed(40, 0, false)  # the last wave: nothing more to announce
	assert_int(_spy.count("gate_marked")).is_equal(before)


func test_two_gates_names_follow_the_map_edge() -> void:
	assert_str(TwoGates.name_key(EAST, _grid)).is_equal("GATE_EAST")
	assert_str(TwoGates.name_key(NORTH, _grid)).is_equal("GATE_NORTH")
	assert_str(TwoGates.name_key(Vector2i(6, 7), _grid)).is_equal("GATE_SOUTH")


func test_two_gates_routes_lead_to_the_gate_asked_for() -> void:
	var pathfinding: PathfindingSystem = _pathfinding()
	var spawn := Vector2i(0, 5)
	for gate: Vector2i in [EAST, NORTH]:
		var route: Array[Vector2i] = pathfinding.find_path_to(spawn, gate)
		assert_that(route[0]).is_equal(Vector2i(1, 5))
		assert_that(route.back()).is_equal(gate)
	assert_int(pathfinding.get_all_routes().size()).is_equal(2)
	# A caller changing its copy leaves the kept route alone.
	pathfinding.find_path_to(spawn, NORTH).clear()
	assert_that(pathfinding.find_path_to(spawn, NORTH).back()).is_equal(NORTH)
	var ends: Dictionary[Vector2i, bool] = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i: int in 20:
		var lane: Array[Vector2i] = pathfinding.random_lane(rng)
		assert_that(lane[0]).is_equal(spawn)
		ends[lane.back()] = true
	assert_int(ends.size()).is_equal(2)


func test_two_gates_spawns_walk_and_fly_to_the_chosen_gate() -> void:
	add_child(_manager)
	_manager._grid = _grid
	_manager._pathfinding = _pathfinding()
	_launch()
	_gates._mark(NORTH, 2)
	for monster_id: StringName in [&"goblin_runner", &"ashwing_moth"]:
		var res: MonsterResource = GGameDataRegistry.get_monster_resource(monster_id)
		_manager._resource_table[monster_id] = res
		var entity: MonsterEntity = _manager.spawn_monster(monster_id, Vector2i(0, 5), 1, 1)
		assert_that(entity.current_path.back()).is_equal(NORTH)
	_manager.clear_all_entities()
	remove_child(_manager)


func test_two_gates_layouts_work_on_every_map() -> void:
	var pathfinding: PathfindingSystem = _pathfinding()
	for mission_id: String in GGameDataRegistry.get_all_mission_entries():
		var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
		var slowest_ms: float = 0.0
		var off_lane: int = 0
		for seed_value: int in 25:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 1
			var began: int = Time.get_ticks_usec()
			var config: GridConfig = MapGenerator.generate(entry.grid_config.cols, entry.grid_config.rows,
					entry.grid_config.cell_size, rng, 1, entry.path_winding, entry.terrain_profile, false, true)
			slowest_ms = maxf(slowest_ms, (Time.get_ticks_usec() - began) / 1000.0)
			var where: String = "%s seed %d" % [mission_id, seed_value + 1]
			_grid.initialize(config)
			assert_int(_grid.get_goal_cells().size()).override_failure_message(where).is_equal(2)
			assert_int(_grid.get_spawn_cells().size()).override_failure_message(where).is_equal(1)
			if _grid.get_goal_cells().size() != 2:
				continue
			pathfinding._on_mission_phase_changed("", "SCOUT", 0.0)
			var routes: Array = pathfinding.get_all_routes()
			for i: int in 2:
				assert_that(routes[i].back()).override_failure_message(where).is_equal(_grid.get_goal_cells()[i])
				# The way of its own each gate has.
				var own: int = routes[i].filter(func(cell: Vector2i) -> bool: return not routes[1 - i].has(cell)).size()
				assert_int(own).override_failure_message(where + ": gates share the lane").is_greater_equal(6)
				off_lane += routes[i].filter(func(cell: Vector2i) -> bool:
						return _grid.get_cell_type(cell) == Grid.CellType.PLACEABLE).size()
		print("%s: slowest %.0f ms, %d open cells on 50 routes" % [mission_id, slowest_ms, off_lane])
		assert_float(slowest_ms).is_less(1500.0)


func test_two_gates_generator_leaves_other_maps_as_they_were() -> void:
	for seed_value: int in 5:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		_grid.initialize(MapGenerator.generate(16, 12, 64.0, rng, 2))
		assert_int(_grid.get_goal_cells().size()).is_equal(1)
		assert_int(_grid.get_spawn_cells().size()).is_equal(2)


func test_two_gates_option_needs_a_clear_and_excludes_endless_and_escort() -> void:
	var ms: MissionSelect = auto_free(MissionSelect.new())
	ms.campaign_locks_enabled = true
	ms._restore_completed = true
	ms.select_mission("the_gap")
	ms.set_difficulty_tier(1)
	ms.set_two_gates(true)
	assert_bool(ms.is_two_gates_selected()).is_false()
	ms.record_completion("the_gap", 1, 100.0)
	ms.set_night(true)
	ms.set_escort(true)
	ms.set_two_gates(true)
	assert_bool(ms.is_two_gates_selected()).is_true()
	assert_bool(ms.is_escort_selected()).is_false()
	assert_bool(ms.is_night_selected()).is_true()
	ms.set_escort(true)
	assert_bool(ms.is_two_gates_selected()).is_false()
	ms.set_two_gates(true)
	ms.set_endless(true)
	assert_bool(ms.is_two_gates_selected()).is_false()
	ms.set_two_gates(true)
	assert_bool(ms.is_endless_selected()).is_false()
	ms.set_difficulty_tier(2)  # not cleared yet
	assert_bool(ms.is_two_gates_selected()).is_false()


func test_two_gates_launch_sends_the_modifier_and_builds_the_layout() -> void:
	var ms: MissionSelect = auto_free(MissionSelect.new())
	ms._restore_completed = true
	ms.campaign_locks_enabled = false
	ms.select_mission("the_twinpass")  # two entrances and no fork of its own
	ms.set_two_gates(true)
	var sent: Array[PackedStringArray] = []
	var listen: Callable = func(_id: String, modifiers: PackedStringArray, _tier: int) -> void: sent.append(modifiers)
	GEventBus.mission_launched.connect(listen)
	ms.confirm_launch()
	GEventBus.mission_launched.disconnect(listen)
	assert_bool(sent[0].has("two_gates")).is_true()
	assert_int(GGrid.get_goal_cells().size()).is_equal(2)
	assert_int(GGrid.get_spawn_cells().size()).is_equal(1)
	assert_float(TwoGates.reward_mult_for(sent[0])).is_equal(1.25)


func test_two_gates_losing_one_is_a_defeat_even_with_the_last_monster() -> void:
	var waves: WaveManager = auto_free(WaveManager.new())
	add_child(waves)
	waves._phase = WaveManager.Phase.WAVE_ACTIVE
	waves._on_gate_lost(EAST)
	assert_int(waves._phase).is_equal(WaveManager.Phase.DEFEAT)
	waves._phase = WaveManager.Phase.MISSION_COMPLETE
	waves._on_gate_lost(EAST)
	assert_int(waves._phase).is_equal(WaveManager.Phase.MISSION_COMPLETE)


func test_two_gates_hud_lines_show_strength_and_mark() -> void:
	GGrid.initialize(_config())
	var lines: GateLines = auto_free(GateLines.new())
	add_child(lines)
	assert_bool(lines.visible).is_false()
	_launch()
	assert_bool(lines.visible).is_true()
	assert_str(lines.get_text(EAST)).starts_with(GateLines.MARK)
	GEventBus.gate_reached.emit(NORTH, 1, false)
	assert_str(lines.get_text(NORTH)).contains("12/15")
	_launch([])
	assert_bool(lines.visible).is_false()


func test_two_gates_visual_bar_mark_and_fall() -> void:
	var visual: GateVisual = auto_free(GateVisual.new())
	add_child(visual)
	visual.setup(NORTH, true, _grid, Callable())
	visual.show_marked(true)
	assert_bool(visual.is_marked()).is_true()
	visual.show_strength(6, 15, -9)
	assert_int(visual.find_children("*", "TowerHealthBar", true, false).size()).is_equal(1)
	visual.fall()
	assert_bool(visual.is_marked()).is_false()


func test_gate_visual_wears_down_with_every_leak() -> void:
	var visual: GateVisual = auto_free(GateVisual.new())
	add_child(visual)
	visual.setup(EAST, false, _grid, Callable())
	assert_float(visual.get_damage()).is_equal(0.0)
	visual.take_leak(1, 25)
	assert_float(visual.get_damage()).is_equal_approx(0.04, 0.001)
	visual.take_leak(10, 25)
	assert_float(visual.get_damage()).is_equal_approx(0.44, 0.001)
	visual.take_leak(40, 25)
	assert_float(visual.get_damage()).is_equal(1.0)
	# No strength to lose, so no bar.
	assert_array(visual.find_children("*", "TowerHealthBar", true, false)).is_empty()


func test_gate_visual_mends_with_its_strength() -> void:
	var visual: GateVisual = auto_free(GateVisual.new())
	add_child(visual)
	visual.setup(EAST, false, _grid, Callable())
	visual.show_strength(6, 15, -9)
	assert_float(visual.get_damage()).is_equal_approx(0.6, 0.001)
	visual.show_strength(8, 15, 2)
	assert_float(visual.get_damage()).is_equal_approx(7.0 / 15.0, 0.001)


func test_two_gates_three_swarm_members_cost_a_gate_one_leak() -> void:
	_launch()
	var before: int = _gates.get_strength(EAST)
	for i: int in 7:
		GEventBus.gate_reached.emit(EAST, 0, true)
	GEventBus.gate_reached.emit(NORTH, 0, true)
	assert_int(_gates.get_strength(EAST)).is_equal(before - 2)
	assert_int(_gates.get_strength(NORTH)).is_equal(before)

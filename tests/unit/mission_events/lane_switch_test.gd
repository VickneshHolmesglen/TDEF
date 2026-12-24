extends GdUnitTestSuite

## Forked lanes (lane-switch spec 2026-12-25): the generated fork, the switch,
## the routes monsters take, the brambles and the signpost.

const FORK := Vector2i(3, 5)
const FORK_MAPS: Array[String] = ["the_broodwarrens", "the_duskwood", "the_coilmarsh"]

var _grid: Grid
var _pathfinding: PathfindingSystem
var _switch: LaneSwitch
var _spy: EventBusSpy


func before_test() -> void:
	_grid = Grid.new()
	add_child(_grid)
	_grid.initialize(_config())
	_pathfinding = PathfindingSystem.new()
	_pathfinding._inject(_grid, GEventBus)
	add_child(_pathfinding)
	_switch = LaneSwitch.new()
	_switch.grid = _grid
	_switch.pathfinding = _pathfinding
	add_child(_switch)
	_switch.reset()
	_pathfinding._on_mission_phase_changed("", "SCOUT", 0.0)
	_spy = EventBusSpy.new()
	for bus_signal: Signal in [GEventBus.lane_switched, GEventBus.lane_switch_denied, GEventBus.lane_brambles_changed]:
		_spy.watch(bus_signal)


func after_test() -> void:
	_spy.disconnect_all()
	_switch.free()
	_pathfinding.free()
	_grid.free()


## A 12x11 field: the main lane runs straight along row 5; the side lane
## leaves it at FORK, runs along row 2 and comes back at column 8.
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
	for cell: Vector2i in [Vector2i(3, 4), Vector2i(3, 3), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2),
			Vector2i(6, 2), Vector2i(7, 2), Vector2i(8, 2), Vector2i(8, 3), Vector2i(8, 4)]:
		config.fork_side.append(cell)
		config.cells[cell] = Grid.CellType.PATH
	return config


func _route() -> Array[Vector2i]:
	return _pathfinding.find_path(Vector2i(0, 5), 0)


func test_lane_switch_route_follows_the_open_lane() -> void:
	assert_bool(_route().has(Vector2i(5, 5))).is_true()
	assert_bool(_switch.try_switch()).is_true()
	assert_bool(_route().has(Vector2i(5, 5))).is_false()
	for cell: Vector2i in _grid.get_fork_lane(1):
		assert_bool(_route().has(cell)).is_true()
	assert_bool(_switch.try_switch()).is_true()
	assert_bool(_route().has(Vector2i(5, 5))).is_true()


func test_lane_switch_waits_only_during_a_wave() -> void:
	_switch._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	assert_bool(_switch.try_switch()).is_true()
	assert_bool(_switch.try_switch()).is_false()
	assert_int(_spy.count("lane_switch_denied")).is_equal(1)
	_switch.tick(_switch.numbers.cooldown_s)
	assert_bool(_switch.try_switch()).is_true()
	_switch._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	assert_float(_switch.get_cooldown_left()).is_equal(0.0)


func test_lane_switch_rested_lane_grows_brambles_and_used_lane_loses_them() -> void:
	assert_bool(_grid.is_overgrown(Vector2i(5, 2))).is_true()
	assert_bool(_grid.is_overgrown(Vector2i(5, 5))).is_false()
	# A wave down the overgrown side lane: it is trodden, the main lane rests.
	_switch.try_switch()
	_switch._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	assert_bool(_grid.is_overgrown(Vector2i(5, 2))).is_true()
	_switch._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	assert_bool(_grid.is_overgrown(Vector2i(5, 2))).is_false()
	assert_bool(_grid.is_overgrown(Vector2i(5, 5))).is_true()
	# Both used in one wave: neither rests.
	_switch._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_switch.try_switch()
	_switch._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	assert_bool(_grid.is_overgrown(Vector2i(5, 2)) or _grid.is_overgrown(Vector2i(5, 5))).is_false()


func test_lane_switch_reroutes_only_walkers_short_of_the_fork() -> void:
	var before: Array[Vector2i] = _route()
	_switch.try_switch()
	# Step 1 walks toward column 2, step 2 toward the fork itself, step 3 is past it.
	for step: int in [1, 2]:
		var moved: Array[Vector2i] = _pathfinding.rerouted(before, step, FORK)
		assert_array(moved.slice(0, 3)).is_equal(before.slice(0, 3))
		assert_array(moved).is_equal(_route())
	assert_array(_pathfinding.rerouted(before, 3, FORK)).is_equal(before)


func test_lane_switch_retry_opens_the_main_lane_again() -> void:
	_switch.try_switch()
	_grid.initialize(_config())
	_switch.reset()
	assert_int(_grid.get_open_lane()).is_equal(0)
	assert_bool(_grid.is_closed_lane(Vector2i(5, 2))).is_true()


func test_lane_switch_does_nothing_on_a_map_without_a_fork() -> void:
	var plain: GridConfig = _config()
	plain.fork_cell = GridConfig.NO_FORK
	plain.fork_main.clear()
	plain.fork_side.clear()
	_grid.initialize(plain)
	_switch.reset()
	assert_bool(_switch.try_switch()).is_false()
	assert_bool(_switch.is_signpost_at(_grid.cell_to_world(FORK))).is_false()
	_switch._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_switch._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	assert_int(_spy.count("lane_switched")).is_equal(0)


func test_lane_fork_generated_maps_split_and_routes_match_both_lanes() -> void:
	for mission_id: String in FORK_MAPS:
		var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
		assert_bool(entry.lane_fork).is_true()
		var slowest_ms: float = 0.0
		var lengths: Array[int] = []
		for seed_value: int in 25:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 1
			var began: int = Time.get_ticks_usec()
			var config: GridConfig = MapGenerator.generate(entry.grid_config.cols, entry.grid_config.rows,
					entry.grid_config.cell_size, rng, 1, entry.path_winding, entry.terrain_profile, true)
			slowest_ms = maxf(slowest_ms, (Time.get_ticks_usec() - began) / 1000.0)
			var where: String = "%s seed %d" % [mission_id, seed_value + 1]
			assert_bool(config.fork_cell != GridConfig.NO_FORK).override_failure_message(where + ": no fork").is_true()
			if config.fork_cell == GridConfig.NO_FORK:
				continue
			lengths.append(mini(config.fork_main.size(), config.fork_side.size()))
			_grid.initialize(config)
			_switch.reset()
			_pathfinding._on_mission_phase_changed("", "SCOUT", 0.0)
			for lane: int in 2:
				var route: Array[Vector2i] = _pathfinding.find_path(_grid.get_spawn_cells()[0], 0)
				var at: int = route.find(config.fork_cell)
				var open: Array[Vector2i] = _grid.get_fork_lane(lane)
				assert_array(route.slice(at + 1, at + 1 + open.size())).override_failure_message(where).is_equal(open)
				_switch.try_switch()
		print("%s: slowest %.0f ms, shorter lane %s" % [mission_id, slowest_ms, str(lengths)])
		assert_float(slowest_ms).is_less(1500.0)


func test_lane_fork_leaves_other_maps_as_they_were() -> void:
	for seed_value: int in 5:
		var rng_a := RandomNumberGenerator.new()
		rng_a.seed = seed_value
		var config: GridConfig = MapGenerator.generate(16, 12, 64.0, rng_a)
		assert_that(config.fork_cell).is_equal(GridConfig.NO_FORK)


func test_lane_fork_entry_needs_a_single_entrance() -> void:
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry("the_duskwood").duplicate()
	assert_array(entry.validate()).is_empty()
	entry.spawn_count = 2
	assert_array(entry.validate()).is_not_empty()


func test_lane_fork_visual_shows_the_key_then_the_wait() -> void:
	var fx := LaneForkVisual.new()
	add_child(fx)
	fx.setup(_grid, _switch.get_cooldown_left, Callable())
	fx._process(0.0)
	assert_str(fx.get_hint_text()).is_equal(tr("LANE_SWITCH_HINT"))
	_switch._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_switch.try_switch()
	fx.show_open(1)
	fx._process(0.0)
	assert_str(fx.get_hint_text()).contains("12")
	fx.free()


func test_lane_switch_texts_are_translated() -> void:
	for key: String in ["MISSION_LANE_FORK", "HUD_TOAST_LANE_FORK", "LANE_SWITCH_HINT", "LANE_SWITCHED"]:
		assert_str(tr(key)).is_not_equal(key)

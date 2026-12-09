## Mission events slice 1 (2026-12-08): supply caches. A cache may drop at a
## wave start (from FIRST_WAVE, pity after PITY_MISSES misses), lands on an
## open flat cell MIN..MAX_DISTANCE_CELLS from the hero, opens when the hero
## stands on it (gold + heal) and expires after LIFETIME.
extends GdUnitTestSuite

const CELL := 64.0
const COLS := 12
const ROWS := 10
## Row 9 is a PATH lane; every other cell is PLACEABLE.
const PATH_ROW := 9

var _grid: Grid
var _caches: SupplyCaches
var _hero_pos: Vector2 = Vector2.ZERO
var _healed: Array[int] = []
var _gold_events: Array = []
var _dropped: Array[int] = []
var _collected: Array = []
var _expired: Array[int] = []


func before_test() -> void:
	var cfg := GridConfig.new()
	cfg.cols = COLS
	cfg.rows = ROWS
	cfg.cell_size = CELL
	var cells: Dictionary[Vector2i, int] = {}
	for x: int in COLS:
		for y: int in ROWS:
			cells[Vector2i(x, y)] = Grid.CellType.PATH if y == PATH_ROW else Grid.CellType.PLACEABLE
	cfg.cells = cells
	_grid = Grid.new()
	_grid.initialize(cfg)
	_hero_pos = _grid.cell_to_world(Vector2i(0, 0))
	_healed.clear()
	_gold_events.clear()
	_dropped.clear()
	_collected.clear()
	_expired.clear()
	_caches = SupplyCaches.new()
	_caches.grid = _grid
	_caches.hero_position_source = func() -> Vector2: return _hero_pos
	_caches.hero_heal_sink = func(amount: int) -> void: _healed.append(amount)
	_caches.hero_max_hp_source = func() -> float: return 100.0
	add_child(_caches)
	_caches.set_process(false)
	_caches.set_seed(7)
	GEventBus.resources_changed.connect(_on_gold)
	GEventBus.supply_cache_dropped.connect(_on_dropped)
	GEventBus.supply_cache_collected.connect(_on_collected)
	GEventBus.supply_cache_expired.connect(_on_expired)


func after_test() -> void:
	GEventBus.resources_changed.disconnect(_on_gold)
	GEventBus.supply_cache_dropped.disconnect(_on_dropped)
	GEventBus.supply_cache_collected.disconnect(_on_collected)
	GEventBus.supply_cache_expired.disconnect(_on_expired)
	_caches.free()
	_grid.free()


func _on_gold(gold: int, source: StringName) -> void:
	_gold_events.append([gold, source])


func _on_dropped(cache_id: int, _position: Vector2, _lifetime: float) -> void:
	_dropped.append(cache_id)


func _on_collected(cache_id: int, _position: Vector2, gold: int, heal: int) -> void:
	_collected.append([cache_id, gold, heal])


func _on_expired(cache_id: int) -> void:
	_expired.append(cache_id)


func test_supply_caches_first_wave_never_drops() -> void:
	for i: int in 10:
		assert_int(_caches.roll_drop(1)).is_equal(-1)
	assert_array(_dropped).is_empty()


func test_supply_caches_pity_drops_within_three_eligible_waves() -> void:
	for seed_value: int in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]:
		_caches.reset()
		_caches.set_seed(seed_value)
		var dropped_id: int = -1
		for wave: int in [2, 3, 4]:
			dropped_id = _caches.roll_drop(wave)
			if dropped_id != -1:
				break
		assert_int(dropped_id).override_failure_message("seed %d never dropped" % seed_value).is_not_equal(-1)


func test_supply_caches_lands_on_open_cell_in_distance_band() -> void:
	for i: int in 20:
		var cell: Vector2i = _caches.pick_cell()
		var cells_away: float = _grid.cell_to_world(cell).distance_to(_hero_pos) / CELL
		assert_bool(_grid.is_placeable(cell)).is_true()
		assert_float(cells_away).is_between(SupplyCaches.MIN_DISTANCE_CELLS, SupplyCaches.MAX_DISTANCE_CELLS)


func test_supply_caches_skips_cells_with_towers() -> void:
	# Fill every placeable cell with a tower except (11, 0).
	var tower_id: int = 1
	for x: int in COLS:
		for y: int in PATH_ROW:
			if Vector2i(x, y) != Vector2i(11, 0):
				_grid.place_tower(tower_id, Vector2i(x, y), Vector2i.ONE)
				tower_id += 1
	assert_vector(Vector2(_caches.pick_cell())).is_equal(Vector2(11, 0))


func test_supply_caches_one_cache_at_a_time() -> void:
	var first: int = _caches.drop_at(Vector2i(5, 5), 2)
	assert_int(first).is_not_equal(-1)
	for wave: int in [3, 4, 5, 6]:
		assert_int(_caches.roll_drop(wave)).is_equal(-1)
	assert_array(_caches.get_active_ids()).contains_exactly([first])


func test_supply_caches_hero_on_cache_pays_gold_and_heals() -> void:
	var cache_id: int = _caches.drop_at(Vector2i(4, 4), 5)
	_hero_pos = _grid.cell_to_world(Vector2i(4, 4)) + Vector2(20.0, 0.0)

	_caches.tick(0.1)

	assert_array(_caches.get_active_ids()).is_empty()
	assert_array(_gold_events).contains_exactly([[20, SupplyCaches.GOLD_SOURCE]])
	assert_array(_healed).contains_exactly([20])
	assert_array(_collected).contains_exactly([[cache_id, 20, 20]])


func test_supply_caches_hero_out_of_reach_does_not_open() -> void:
	_caches.drop_at(Vector2i(4, 4), 5)
	_hero_pos = _grid.cell_to_world(Vector2i(5, 4))

	_caches.tick(0.1)

	assert_int(_caches.get_active_ids().size()).is_equal(1)
	assert_array(_gold_events).is_empty()


func test_supply_caches_expires_after_lifetime() -> void:
	var cache_id: int = _caches.drop_at(Vector2i(6, 6), 3)

	_caches.tick(SupplyCaches.LIFETIME - 1.0)
	assert_float(_caches.get_time_left(cache_id)).is_equal_approx(1.0, 0.001)
	_caches.tick(1.5)

	assert_array(_caches.get_active_ids()).is_empty()
	assert_array(_expired).contains_exactly([cache_id])
	assert_array(_gold_events).is_empty()


func test_supply_caches_mission_end_clears_caches() -> void:
	var cache_id: int = _caches.drop_at(Vector2i(6, 6), 3)

	GEventBus.mission_phase_changed.emit("WAVE_ACTIVE", "DEFEAT", 0.0)

	assert_array(_caches.get_active_ids()).is_empty()
	assert_array(_expired).contains_exactly([cache_id])


func test_supply_caches_wave_started_event_rolls_a_drop() -> void:
	for wave: int in [2, 3, 4]:
		GEventBus.wave_started.emit(wave, 8, 1.0)
	assert_int(_dropped.size()).is_equal(1)


func test_supply_caches_gold_scales_with_wave() -> void:
	assert_int(SupplyCaches.gold_for_wave(2)).is_equal(14)
	assert_int(SupplyCaches.gold_for_wave(10)).is_equal(30)


func test_supply_cache_visual_lands_then_frees_after_opening() -> void:
	var fx := SupplyCacheVisual.new()
	add_child(fx)
	fx.set_process(false)
	fx.setup(20.0)
	if not ReduceMotion.enabled():
		assert_bool(fx.has_landed()).is_false()
	fx._process(SupplyCacheVisual.DROP_SECONDS + 0.05)
	assert_bool(fx.has_landed()).is_true()
	assert_float(fx.get_time_fraction()).is_greater(0.99)

	fx.open(20)
	fx._process(SupplyCacheVisual.OPEN_SECONDS + 0.05)

	assert_bool(fx.is_queued_for_deletion()).is_true()


func test_supply_caches_heal_capped_at_missing_hp() -> void:
	_caches.hero_current_hp_source = func() -> float: return 95.0
	var cache_id: int = _caches.drop_at(Vector2i(4, 4), 2)
	_hero_pos = _grid.cell_to_world(Vector2i(4, 4))

	_caches.tick(0.1)

	assert_array(_healed).contains_exactly([5])
	assert_array(_collected).contains_exactly([[cache_id, 14, 5]])


func test_supply_caches_full_hp_hero_gets_gold_only() -> void:
	_caches.hero_current_hp_source = func() -> float: return 100.0
	var cache_id: int = _caches.drop_at(Vector2i(4, 4), 2)
	_hero_pos = _grid.cell_to_world(Vector2i(4, 4))

	_caches.tick(0.1)

	assert_array(_healed).is_empty()
	assert_array(_collected).contains_exactly([[cache_id, 14, 0]])
	assert_array(_gold_events).contains_exactly([[14, SupplyCaches.GOLD_SOURCE]])


func test_supply_caches_never_drop_in_the_gap() -> void:
	# Arrange: the first mission turns mission events off (user, 2026-12-08)
	_caches._on_mission_launched("the_gap", PackedStringArray(), 1)

	# Act
	for wave: int in [2, 3, 4, 5, 6]:
		GEventBus.wave_started.emit(wave, 8, 1.0)

	# Assert
	assert_bool(_caches.events_enabled).is_false()
	assert_int(_dropped.size()).is_equal(0)


func test_supply_caches_drop_again_on_other_maps() -> void:
	# Arrange: a the_gap run first, then a later map
	_caches._on_mission_launched("the_gap", PackedStringArray(), 1)
	_caches._on_mission_launched("the_foothills", PackedStringArray(), 1)

	# Act
	for wave: int in [2, 3, 4]:
		GEventBus.wave_started.emit(wave, 8, 1.0)

	# Assert
	assert_bool(_caches.events_enabled).is_true()
	assert_int(_dropped.size()).is_equal(1)


func test_only_the_gap_turns_mission_events_off() -> void:
	var entries: Dictionary[String, MissionEntry] = GGameDataRegistry.get_all_mission_entries()
	assert_bool(entries.has("the_gap")).is_true()
	for mission_id: String in entries:
		assert_bool(MissionEntry.events_enabled_for(entries[mission_id])) \
				.override_failure_message("mission events on %s" % mission_id) \
				.is_equal(mission_id != "the_gap")
	assert_bool(MissionEntry.events_enabled_for(null)).is_true()

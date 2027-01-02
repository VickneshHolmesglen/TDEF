extends GdUnitTestSuite

## War totems (war-totems spec 2027-01-03): when and where they rise, what each
## kind does to the monsters in reach, and how the hero or a bomb breaks them.

const LANE_ROW: int = 5
const SPOT := Vector2i(8, 4)
const TWIN_SPOT := Vector2i(12, 4)

var _grid: Grid
var _mm: MonsterManager
var _totems: WarTotems
var _numbers: WarTotemResource
var _spy: EventBusSpy


func before_test() -> void:
	var config := GridConfig.new()
	config.cols = 20
	config.rows = 11
	for col: int in config.cols:
		for row: int in config.rows:
			config.cells[Vector2i(col, row)] = Grid.CellType.PATH if row == LANE_ROW else Grid.CellType.PLACEABLE
	_grid = Grid.new()
	add_child(_grid)
	_grid.initialize(config)
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _grid
	_mm._is_wave_active = true
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_totems = WarTotems.new()
	_totems.grid = _grid
	_totems.monster_manager = _mm
	_totems.lane_source = _lane
	add_child(_totems)
	_totems.set_physics_process(false)
	_totems._rng.seed = 5
	_numbers = _totems.numbers
	_spy = EventBusSpy.new()
	for bus_signal: Signal in [GEventBus.war_totem_rose, GEventBus.war_totem_struck, GEventBus.war_totem_ended,
			GEventBus.war_totems_bound, GEventBus.war_totem_fell, GEventBus.war_totem_stood_up,
			GEventBus.resources_changed, GEventBus.hero_war_totem_in_reach_changed]:
		_spy.watch(bus_signal)


func after_test() -> void:
	_spy.disconnect_all()
	_mm.clear_all_entities()
	_totems.free()
	_mm.free()
	_grid.free()


func _last(signal_name: String) -> Array:
	return (_spy.emissions[signal_name] as Array).back()


func _lane() -> Array[Vector2i]:
	var lane: Array[Vector2i] = []
	for col: int in 20:
		lane.append(Vector2i(col, LANE_ROW))
	return lane


func _spawn(id: String, cells_away: float) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	var entity: MonsterEntity = _mm.spawn_on_route(res.monster_id, _lane(), 1, 1)
	entity.global_position = _grid.cell_to_world(SPOT) + Vector2(cells_away * 64.0, 0.0)
	return entity


func _stand(kind: StringName) -> void:
	_totems.raise(kind, SPOT, 4)
	_totems.tick(_numbers.rise_s)


func test_a_totem_rises_in_every_second_wave_from_the_fourth_after_a_while() -> void:
	for wave: int in [1, 2, 3, 5, 7]:
		_totems._on_wave_started(wave, 8, 1.0)
		_totems.tick(_numbers.delay_s + 0.1)
		assert_array(_totems.get_kinds()).is_empty()
	_totems._on_wave_started(4, 8, 1.0)
	_totems.tick(_numbers.delay_s - 0.1)
	assert_array(_totems.get_kinds()).is_empty()
	_totems.tick(0.2)
	assert_array(_totems.get_kinds()).has_size(1)
	var first: StringName = _totems.get_kinds()[0]
	_totems._on_wave_completed(4, 0, false)
	assert_array(_totems.get_kinds()).is_empty()
	assert_array(_last("war_totem_ended").slice(1)).is_equal([false, 0])  # crumbles unpaid
	assert_int(_spy.count("resources_changed")).is_equal(0)
	_totems._on_wave_started(6, 8, 1.0)
	_totems.tick(_numbers.delay_s + 0.1)
	assert_array(_totems.get_kinds()).has_size(1).not_contains([first])


func test_a_calm_map_has_none() -> void:
	_totems._on_mission_launched("the_gap", [], 1)
	_totems._on_wave_started(4, 8, 1.0)
	_totems.tick(_numbers.delay_s + 0.1)
	assert_array(_totems.get_kinds()).is_empty()


func test_it_rises_on_open_ground_among_the_most_towers() -> void:
	for i: int in 3:
		_grid.place_tower(i + 1, Vector2i(9 + i, 4), Vector2i.ONE)
	for seed_value: int in 20:
		_totems._rng.seed = seed_value
		var cell: Vector2i = WarTotems.pick_cell(_grid, _lane(), _numbers, _totems._rng)
		assert_bool(AmbushGroups.is_open_ground(_grid, cell)).is_true()
		assert_int(absi(cell.y - LANE_ROW)).is_between(1, WarTotems.LANE_GAP_CELLS)
		for i: int in 3:  # every tower is near
			assert_float(Vector2(cell).distance_to(Vector2i(9 + i, 4))).is_less_equal(_numbers.tower_draw_cells)
	var none: Array[Vector2i] = []
	assert_that(WarTotems.pick_cell(_grid, none, _numbers, _totems._rng)).is_equal(WarTotems.NO_CELL)


func test_fury_hastens_only_what_is_in_reach_and_no_boss() -> void:
	var near: MonsterEntity = _spawn("goblin_runner", 1.0)
	var far: MonsterEntity = _spawn("goblin_runner", 4.0)
	var boss: MonsterEntity = _spawn("goblin_warlord_boss", 1.0)
	_totems.raise(WarTotems.FURY, SPOT, 4)
	_totems.tick(0.1)
	assert_float(near.haste_remaining).is_equal(0.0)  # still rising
	_totems.tick(_numbers.rise_s)
	_totems.tick(0.1)
	assert_float(_mm._effective_speed(near)).is_equal_approx(near.scaled_speed * 1.4, 0.01)
	assert_float(far.haste_remaining).is_equal(0.0)
	assert_float(boss.haste_remaining).is_equal(0.0)
	_mm._pass2c_archetype_behaviours(_numbers.linger_s + 0.1)
	assert_float(_mm._effective_speed(near)).is_equal_approx(near.scaled_speed, 0.01)


func test_mending_heals_three_percent_a_second() -> void:
	var near: MonsterEntity = _spawn("goblin_runner", 1.0)
	near.current_hp = near.scaled_hp * 0.5
	_stand(WarTotems.MENDING)
	for i: int in 2:
		_totems.tick(_numbers.pulse_s)
	assert_float(near.current_hp / near.scaled_hp).is_equal_approx(0.53, 0.001)
	near.current_hp = near.scaled_hp
	_totems.tick(_numbers.pulse_s)
	assert_float(near.current_hp).is_equal(near.scaled_hp)


func test_stone_turns_tower_damage_away_until_it_breaks() -> void:
	var near: MonsterEntity = _spawn("goblin_runner", 1.0)
	_stand(WarTotems.STONE)
	_totems.tick(0.1)
	_mm._pass2d_shield_guard()
	assert_float(near.guard_reduction).is_equal_approx(0.35, 0.001)
	for i: int in _numbers.blows:
		_totems.strike(SPOT)
	_totems.tick(1.0)
	_mm._pass2c_archetype_behaviours(_numbers.linger_s + 0.1)
	_mm._pass2d_shield_guard()
	assert_float(near.guard_reduction).is_equal(0.0)


func test_the_last_blow_breaks_it_and_pays() -> void:
	_totems.raise(WarTotems.STONE, SPOT, 6)
	for i: int in _numbers.blows - 1:
		assert_bool(_totems.strike(SPOT)).is_false()
	assert_int(_spy.count("war_totem_struck")).is_equal(_numbers.blows - 1)
	assert_bool(_totems.strike(SPOT)).is_true()
	assert_array(_last("war_totem_ended")).is_equal([_grid.cell_to_world(SPOT), true, 20])
	assert_array(_last("resources_changed")).is_equal([20, WarTotems.GOLD_SOURCE])
	assert_bool(_totems.strike(SPOT)).is_false()
	assert_int(_spy.count("resources_changed")).is_equal(1)


func test_a_bomb_breaks_it_only_in_its_blast() -> void:
	_stand(WarTotems.FURY)
	_totems._on_hero_bomb_exploded(_grid.cell_to_world(SPOT) + Vector2(200.0, 0.0), 120.0, 0)
	assert_array(_totems.get_kinds()).is_equal([WarTotems.FURY])
	_totems._on_hero_bomb_exploded(_grid.cell_to_world(SPOT) + Vector2(100.0, 0.0), 120.0, 0)
	assert_array(_totems.get_kinds()).is_empty()
	assert_int(_spy.count("resources_changed")).is_equal(1)


func test_the_hero_hammers_the_totem_before_a_damaged_tower() -> void:
	var hero := Hero.new()
	add_child(hero)
	hero.set_process(false)
	hero.set_physics_process(false)
	hero.apply_placeholder_base_stats()
	hero._phase = Hero.HeroPhase.COMBAT
	hero.global_position = _grid.cell_to_world(SPOT) + Vector2(60.0, 0.0)
	var towers := TowerSystem.new()
	towers._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	var tower := TowerMissionState.new()
	tower.tower_id = 1
	tower.world_position = hero.global_position
	tower.foundation = FoundationComponent.new()
	tower.max_hp = 100.0
	tower.current_hp = 50.0
	towers.placed_towers[1] = tower
	var repair := HeroRepair.new()
	repair.hero = hero
	repair.tower_system = towers
	repair.totems = _totems
	add_child(repair)
	repair.set_physics_process(false)
	_stand(WarTotems.FURY)
	repair.tick(0.01, false)
	assert_bool(repair.is_at_totem()).is_true()
	assert_array(_last("hero_war_totem_in_reach_changed")).is_equal([_grid.cell_to_world(SPOT)])
	var blow: float = HeroTuning.load_default().repair_blow_s
	for i: int in _numbers.blows:
		assert_array(_totems.get_kinds()).is_equal([WarTotems.FURY])
		repair.tick(blow, true)
	assert_array(_totems.get_kinds()).is_empty()
	assert_float(tower.current_hp).is_equal(50.0)
	repair.tick(blow, true)  # then the tower
	assert_int(repair.get_target()).is_equal(1)
	assert_bool(repair.is_at_totem()).is_false()
	repair.free()
	towers.free()
	hero.free()


func _stand_pair() -> void:
	_totems.raise_pair(WarTotems.FURY, SPOT, WarTotems.STONE, TWIN_SPOT, 8)
	_totems.tick(_numbers.rise_s)


func _break(cell: Vector2i) -> void:
	for i: int in _numbers.blows:
		_totems.strike(cell)


func test_from_wave_eight_two_kinds_rise_a_short_walk_apart() -> void:
	for seed_value: int in 20:
		_totems._rng.seed = seed_value
		_totems._on_wave_started(8, 8, 1.0)
		_totems.tick(_numbers.delay_s + 0.1)
		var kinds: Array[StringName] = _totems.get_kinds()
		assert_array(kinds).has_size(2)
		assert_str(kinds[0]).is_not_equal(kinds[1])
		var cells: Array[Vector2i] = _totems.get_cells()
		assert_float(Vector2(cells[0]).distance_to(cells[1])) \
				.is_between(_numbers.pair_min_cells, _numbers.pair_max_cells)
		assert_array(_last("war_totems_bound")) \
				.is_equal([_totems.get_center(cells[0]), _totems.get_center(cells[1]), _numbers.bound_window_s])


func test_without_room_for_a_twin_one_rises_alone() -> void:
	_numbers = _numbers.duplicate() as WarTotemResource
	_totems.numbers = _numbers
	_numbers.pair_min_cells = 50.0
	_numbers.pair_max_cells = 60.0
	_totems._on_wave_started(8, 8, 1.0)
	_totems.tick(_numbers.delay_s + 0.1)
	assert_array(_totems.get_kinds()).has_size(1)
	assert_int(_spy.count("war_totems_bound")).is_equal(0)
	_break(_totems.get_cells()[0])
	assert_array(_totems.get_kinds()).is_empty()


func test_one_of_a_pair_lies_powerless_then_rises_again_whole() -> void:
	var near: MonsterEntity = _spawn("goblin_runner", 1.0)
	_stand_pair()
	_break(SPOT)
	assert_bool(_totems.is_fallen(SPOT)).is_true()
	assert_bool(_totems.is_fallen(TWIN_SPOT)).is_false()
	assert_int(_spy.count("resources_changed")).is_equal(0)
	assert_bool(_totems.strike(SPOT)).is_false()
	assert_that(_totems.reachable_from(_grid.cell_to_world(SPOT))).is_equal(WarTotems.NO_CELL)
	_totems.tick(_numbers.bound_window_s - 0.1)
	assert_float(near.haste_remaining).is_equal(0.0)
	_totems.tick(0.2)
	assert_array(_last("war_totem_stood_up")).is_equal([_grid.cell_to_world(SPOT), _numbers.rise_s])
	assert_that(_totems.reachable_from(_grid.cell_to_world(SPOT))).is_equal(SPOT)
	_totems.tick(_numbers.rise_s)
	_totems.tick(0.1)
	assert_float(near.haste_remaining).is_greater(0.0)
	for i: int in _numbers.blows - 1:
		assert_bool(_totems.strike(SPOT)).is_false()
	assert_bool(_totems.strike(SPOT)).is_true()


func test_a_pair_felled_in_time_is_gone_and_pays_for_two() -> void:
	_stand_pair()
	_break(SPOT)
	_totems.tick(_numbers.bound_window_s - 0.1)
	_break(TWIN_SPOT)
	assert_array(_totems.get_kinds()).is_empty()
	assert_int(_spy.count("war_totem_ended")).is_equal(2)
	assert_array(_last("war_totem_ended")).is_equal([_grid.cell_to_world(TWIN_SPOT), true, 48])
	assert_int(_spy.count("resources_changed")).is_equal(1)
	_totems.tick(20.0)
	assert_int(_spy.count("war_totem_stood_up")).is_equal(0)


func test_one_bomb_over_both_ends_a_pair() -> void:
	_stand_pair()
	var between: Vector2 = (_grid.cell_to_world(SPOT) + _grid.cell_to_world(TWIN_SPOT)) * 0.5
	_totems._on_hero_bomb_exploded(between, 140.0, 0)
	assert_array(_totems.get_kinds()).is_empty()
	assert_int(_spy.count("resources_changed")).is_equal(1)


func test_a_pair_left_with_one_down_crumbles_unpaid() -> void:
	_stand_pair()
	_break(SPOT)
	_totems._on_wave_completed(8, 0, false)
	assert_array(_totems.get_kinds()).is_empty()
	assert_int(_spy.count("war_totem_ended")).is_equal(2)
	assert_int(_spy.count("resources_changed")).is_equal(0)


func test_a_toppled_model_leans_and_stands_up_again() -> void:
	var visual := WarTotemVisual.new()
	add_child(visual)
	visual.setup(WarTotems.FURY, Vector2(300.0, 300.0), 176.0, 2.0, Callable())
	visual._process(2.1)
	visual.topple(10.0)
	visual._process(1.0)
	assert_float(visual.get_height_share()).is_equal_approx(WarTotemVisual.TOPPLED_SHARE, 0.001)
	assert_float(visual._lean()).is_greater(0.0)
	visual.show_hint(true)
	assert_bool(visual.is_hint_shown()).is_false()
	visual.stand_up(2.0)
	visual._process(2.1)
	assert_int(visual.get_state()).is_equal(WarTotemVisual.State.STANDING)
	assert_float(visual.get_height_share()).is_equal(1.0)
	assert_float(visual._lean()).is_equal(0.0)
	visual.free()


func test_the_model_rises_shows_its_hint_and_goes() -> void:
	var visual := WarTotemVisual.new()
	add_child(visual)
	visual.setup(WarTotems.MENDING, Vector2(300.0, 300.0), 176.0, 2.0, Callable())
	assert_float(visual.get_height_share()).is_equal(0.0)
	visual._process(2.1)
	assert_int(visual.get_state()).is_equal(WarTotemVisual.State.STANDING)
	visual.show_hint(true)
	assert_bool(visual.is_hint_shown()).is_true()
	visual.strike(3, 7)
	visual.finish(true)
	assert_bool(visual.is_hint_shown()).is_false()
	visual._process(Splinters.CHIP_SECONDS + 0.1)
	assert_bool(visual.is_queued_for_deletion()).is_true()
	for kind: StringName in WarTotems.KINDS + WarTotems.LAND_KINDS:
		assert_bool(ResourceLoader.exists(WarTotemVisual.MODEL_PATH % kind)).is_true()
		assert_str(tr("HUD_TOAST_WAR_TOTEM_" + String(kind).to_upper())).not_contains("HUD_TOAST")


func _add_tower(towers: TowerSystem, id: int, cells_away: float) -> TowerMissionState:
	var tower := TowerMissionState.new()
	tower.tower_id = id
	tower.world_position = _grid.cell_to_world(SPOT) + Vector2(cells_away * 64.0, 0.0)
	tower.foundation = FoundationComponent.new()
	tower.weapon = WeaponComponent.new()
	tower.power = PowerComponent.new()
	tower.max_hp = 200.0
	tower.current_hp = 200.0
	towers.placed_towers[id] = tower
	return tower


func _towers() -> TowerSystem:
	var towers: TowerSystem = auto_free(TowerSystem.new())
	towers._grid = _grid
	_totems.tower_system = towers
	_spy.watch(GEventBus.war_totem_gripped)
	_spy.watch(GEventBus.tower_destroyed)
	return towers


func test_the_lands_own_totem_rises_first_and_only_there() -> void:
	_totems._on_mission_launched("the_ashfields", [], 1)
	_totems._on_wave_started(4, 8, 1.0)
	_totems.tick(_numbers.delay_s + 0.1)
	assert_array(_totems.get_kinds()).is_equal([WarTotems.EMBER])
	var seen: Dictionary[StringName, bool] = {}
	for i: int in 60:
		_totems._on_wave_started(8, 8, 1.0)
		_totems.tick(_numbers.delay_s + 0.1)
		assert_str(_totems.get_kinds()[0]).is_not_equal(_totems.get_kinds()[1])
		for kind: StringName in _totems.get_kinds():
			seen[kind] = true
	assert_array(seen.keys()).contains_exactly_in_any_order([WarTotems.FURY, WarTotems.MENDING, WarTotems.STONE, WarTotems.EMBER])
	_totems._on_mission_launched("the_foothills", [], 1)
	for i: int in 30:
		_totems._on_wave_started(4, 8, 1.0)
		_totems.tick(_numbers.delay_s + 0.1)
		assert_array(WarTotems.KINDS).contains(_totems.get_kinds())


func test_every_map_names_a_known_land_totem() -> void:
	for entry: MissionEntry in GGameDataRegistry.get_all_mission_entries().values():
		assert_bool(entry.land_totem == &"" or entry.land_totem in WarTotems.LAND_KINDS).is_true()


func test_ember_burns_down_the_nearest_tower_then_the_next() -> void:
	var towers: TowerSystem = _towers()
	var near: TowerMissionState = _add_tower(towers, 1, 1.0)
	var next: TowerMissionState = _add_tower(towers, 2, 2.0)
	var far: TowerMissionState = _add_tower(towers, 3, 4.0)
	_stand(WarTotems.EMBER)
	for i: int in 2:
		_totems.tick(_numbers.pulse_s)
	assert_float(near.current_hp).is_equal_approx(192.0, 0.01)  # 4 % of 200 in a second
	assert_float(next.current_hp).is_equal(200.0)
	assert_array(_last("war_totem_gripped")[1]).is_equal([near.world_position])
	for i: int in 48:
		_totems.tick(_numbers.pulse_s)
	assert_int(_spy.count("tower_destroyed")).is_equal(1)
	_totems.tick(_numbers.pulse_s)
	assert_float(next.current_hp).is_less(200.0)
	assert_float(far.current_hp).is_equal(200.0)
	towers.placed_towers.clear()
	_totems.tick(_numbers.pulse_s)
	assert_array(_last("war_totem_gripped")[1]).is_empty()


func test_frost_slows_the_towers_in_reach_until_it_breaks() -> void:
	var towers: TowerSystem = _towers()
	var near: TowerMissionState = _add_tower(towers, 1, 1.0)
	var far: TowerMissionState = _add_tower(towers, 2, 4.0)
	_stand(WarTotems.FROST)
	_totems.tick(0.1)
	assert_float(towers._haste_of(near)).is_equal_approx(0.7, 0.001)
	assert_float(towers._haste_of(far)).is_equal_approx(1.0, 0.001)
	_break(SPOT)
	_totems.tick(1.0)
	near.tick_modifiers(_numbers.linger_s + 0.1)
	assert_float(towers._haste_of(near)).is_equal_approx(1.0, 0.001)


func test_the_fallen_leave_slimelets_round_a_mire_totem() -> void:
	var slimelet := load("res://assets/data/monsters/bog_slimelet.tres") as MonsterResource
	_mm._resource_table[slimelet.monster_id] = slimelet
	var near: MonsterEntity = _spawn("goblin_runner", 1.0)
	var far: MonsterEntity = _spawn("goblin_runner", 4.0)
	_stand(WarTotems.MIRE)
	_totems.tick(0.1)
	var health: float = near.scaled_hp
	_mm._emit_death(far, &"tower")
	_mm._spawn_pending_splits()
	assert_int(_slimelets().size()).is_equal(0)
	_mm._emit_death(near, &"tower")
	_mm._spawn_pending_splits()
	assert_int(_slimelets().size()).is_equal(2)
	assert_float(_slimelets()[0].scaled_hp).is_equal_approx(health * 0.2, 0.01)
	for slime: MonsterEntity in _slimelets():  # and they leave none themselves
		slime.global_position = _grid.cell_to_world(SPOT)
		slime.lifecycle_state = MonsterEntity.State.ACTIVE
	_totems.tick(_numbers.pulse_s)
	assert_float(_slimelets()[0].mire_remaining).is_greater(0.0)
	for slime: MonsterEntity in _slimelets():
		_mm._emit_death(slime, &"tower")
	assert_array(_mm._pending_splits).is_empty()


func _slimelets() -> Array[MonsterEntity]:
	return _mm.active_monsters.filter(func(entity: MonsterEntity) -> bool:
			return entity.resource.monster_id == &"bog_slimelet" and entity.lifecycle_state != MonsterEntity.State.DEAD)


func test_the_hold_on_a_tower_shows_until_the_pulses_stop() -> void:
	var visual: WarTotemVisual = auto_free(WarTotemVisual.new())
	add_child(visual)
	visual.setup(WarTotems.EMBER, Vector2(300.0, 300.0), 176.0, 2.0, Callable())
	visual._process(2.1)
	visual.grip([Vector2(60.0, 0.0)])
	assert_int(visual.get_held_count()).is_equal(1)
	visual._process(WarTotemVisual.GRIP_SECONDS + 0.1)
	assert_int(visual.get_held_count()).is_equal(0)

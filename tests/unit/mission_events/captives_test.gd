extends GdUnitTestSuite

## Captives (captives spec 2027-01-03): who drags a villager in, what killing the
## captor or letting it through does, and how the freed villager mans a tower.

const LANE_ROW: int = 5

var _grid: Grid
var _mm: MonsterManager
var _towers: TowerSystem
var _captives: Captives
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
	_towers = TowerSystem.new()
	_towers._grid = _grid
	_captives = Captives.new()
	_captives.monster_manager = _mm
	_captives.tower_system = _towers
	add_child(_captives)
	_captives.set_physics_process(false)
	_spy = EventBusSpy.new()
	for bus_signal: Signal in [GEventBus.captive_taken, GEventBus.captive_freed, GEventBus.captive_lost,
			GEventBus.captive_manned_tower, GEventBus.monster_spawned]:
		_spy.watch(bus_signal)


func after_test() -> void:
	_spy.disconnect_all()
	_mm.clear_all_entities()
	_captives.free()
	_towers.free()
	_mm.free()
	_grid.free()


func _lane() -> Array[Vector2i]:
	var lane: Array[Vector2i] = []
	for col: int in 20:
		lane.append(Vector2i(col, LANE_ROW))
	return lane


func _spawn(id: String, wave: int) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_on_route(res.monster_id, _lane(), wave, 1)


func _add_tower(id: int, cell: Vector2i, projectile: String = "SINGLE") -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = id
	state.foundation = FoundationComponent.new()
	state.weapon = WeaponComponent.new()
	state.weapon.projectile_type = projectile
	state.world_position = _grid.cell_to_world(cell)
	_towers.placed_towers[id] = state
	return state


func _kill(entity: MonsterEntity) -> void:
	_mm._emit_death(entity, &"tower")
	_mm._pass4_death_and_absorbed_flush()


func _only() -> Captives.Captive:
	assert_array(_captives.get_captives()).has_size(1)
	return _captives.get_captives()[0]


func test_one_monster_of_every_second_wave_from_the_third_drags_a_villager() -> void:
	var so_far: Array[int] = [0, 0, 1, 1, 2, 2, 3]
	for wave: int in range(1, 8):
		_spawn("goblin_runner", wave)
		_spawn("goblin_runner", wave)
		assert_array(_captives.get_captives()).has_size(so_far[wave - 1])
	var trades: Array = _captives.get_captives().map(func(captive: Captives.Captive) -> StringName: return captive.trade)
	assert_array(trades).is_equal(Captives.TRADES)
	for captive: Captives.Captive in _captives.get_captives():
		assert_bool(ResourceLoader.exists("res://assets/art/units3d/%s.glb" % captive.villager)).is_true()


func test_the_captor_is_tougher_and_slower_and_reported_so() -> void:
	var captor: MonsterEntity = _spawn("goblin_runner", 3)
	var reported: MonsterSpawnedEvent = (_spy.emissions["monster_spawned"] as Array)[0][0]
	var other: MonsterEntity = _spawn("goblin_runner", 3)
	assert_int(_only().captor_id).is_equal(captor.entity_id)
	assert_float(captor.scaled_hp).is_equal_approx(other.scaled_hp * _captives.numbers.captor_hp_mult, 0.01)
	assert_float(captor.current_hp).is_equal(captor.scaled_hp)
	assert_float(reported.hp_max).is_equal(captor.scaled_hp)
	assert_float(captor.scaled_speed).is_equal_approx(other.scaled_speed * _captives.numbers.captor_speed_mult, 0.001)


func test_who_cannot_keep_a_captive_leaves_it_to_the_next() -> void:
	for id: String in ["ashwing_moth", "goblin_cutpurse", "goblin_sapper", "shade_stalker", "rift_warper",
			"bog_slime", "spore_skitterling", "forest_troll_elite", "goblin_warlord_boss"]:
		_spawn(id, 3)
	assert_array(_captives.get_captives()).is_empty()
	var captor: MonsterEntity = _spawn("armored_brute", 4)  # nobody fit in wave 3: the next wave's turn
	assert_int(_only().captor_id).is_equal(captor.entity_id)


func test_a_calm_map_has_none() -> void:
	_captives._on_mission_launched("the_gap", [], 1)
	_spawn("goblin_runner", 3)
	assert_array(_captives.get_captives()).is_empty()


func test_the_captive_is_dragged_behind_and_lost_at_the_gate() -> void:
	var captor: MonsterEntity = _spawn("goblin_runner", 3)
	captor.path_anchor = _grid.cell_to_world(Vector2i(6, LANE_ROW))
	captor.path_step_index = 7
	_captives.tick(0.1)
	assert_float(_only().position.distance_to(captor.path_anchor)).is_equal_approx(
			_captives.numbers.rope_cells * MonsterManager.CELL_SIZE, 0.1)
	assert_float(_only().position.x).is_less(captor.path_anchor.x)
	GEventBus.monster_breached.emit(captor.entity_id, captor.resource.monster_id, 0)
	assert_array(_captives.get_captives()).is_empty()
	assert_int(_spy.count("captive_lost")).is_equal(1)
	assert_int(_spy.count("captive_freed")).is_equal(0)


func test_a_freed_villager_mans_the_nearest_tower_that_can_use_them() -> void:
	var near: TowerMissionState = _add_tower(1, Vector2i(5, 4))
	var far: TowerMissionState = _add_tower(2, Vector2i(12, 4))
	_add_tower(3, Vector2i(4, 4), "AURA")
	var captor: MonsterEntity = _spawn("goblin_runner", 3)
	captor.path_anchor = _grid.cell_to_world(Vector2i(4, LANE_ROW))
	captor.path_step_index = 5
	_captives.tick(0.1)
	var freed: Array[StringName] = []
	var note: Callable = func(_at: Vector2, villager: StringName) -> void: freed.append(villager)
	GEventBus.captive_freed.connect(note)
	_kill(captor)
	GEventBus.captive_freed.disconnect(note)
	assert_array(freed).is_equal([_only().villager])
	_captives.tick(0.01)
	assert_float(_towers._haste_of(near)).is_equal_approx(1.0, 0.001)  # still on the way
	_captives.tick(5.0)
	assert_float(_towers._haste_of(near)).is_equal_approx(1.25, 0.001)
	assert_float(_towers._haste_of(far)).is_equal_approx(1.0, 0.001)
	assert_str(_towers.holds_line(1)).contains("25")
	assert_int(_spy.count("captive_manned_tower")).is_equal(1)


func test_the_crew_stands_on_the_side_without_road() -> void:
	_add_tower(1, Vector2i(5, 3))
	_add_tower(2, Vector2i(5, LANE_ROW))  # the lane runs on to its right
	assert_float(_towers.get_crew_spot(1).x).is_greater(_towers.get_tower_position(1).x)
	assert_float(_towers.get_crew_spot(2).x).is_less(_towers.get_tower_position(2).x)


func test_two_villagers_never_man_the_same_tower() -> void:
	_add_tower(1, Vector2i(5, 4))
	_add_tower(2, Vector2i(12, 4))
	for wave: int in [3, 5]:
		_kill(_spawn("goblin_runner", wave))
	_captives.tick(0.01)
	_captives.tick(20.0)
	var manned: Array[int] = _captives._manned_towers()
	manned.sort()
	assert_array(manned).is_equal([1, 2])


func test_who_loses_their_tower_goes_to_the_next_or_waits_for_one() -> void:
	_add_tower(1, Vector2i(5, 4))
	_kill(_spawn("goblin_runner", 3))
	_captives.tick(20.0)
	assert_int(_only().state).is_equal(Captives.State.CREW)
	_towers.placed_towers.erase(1)
	_captives.tick(0.1)
	var waits_at: Vector2 = _only().position
	_captives.tick(1.0)
	assert_vector(_only().position).is_equal(waits_at)
	var built: TowerMissionState = _add_tower(2, Vector2i(9, 4))
	_captives.tick(20.0)
	assert_float(built.crew_haste).is_equal(_captives.numbers.crew_haste)


func test_a_retry_starts_with_nobody() -> void:
	_add_tower(1, Vector2i(5, 4))
	_kill(_spawn("goblin_runner", 3))
	_captives.tick(20.0)
	_captives._on_mission_launched("the_foothills", [], 1)
	assert_array(_captives.get_captives()).is_empty()
	_spawn("goblin_runner", 3)
	assert_array(_captives.get_captives()).has_size(1)


func test_whoever_is_still_roped_goes_with_the_monsters_when_they_are_cleared() -> void:
	_spawn("goblin_runner", 3)
	_mm.clear_all_entities()
	assert_array(_captives.get_captives()).is_empty()


## Frees somebody of `trade`; they man the nearest tower.
func _man(trade: StringName) -> void:
	_captives._taken = Captives.TRADES.find(trade)
	_kill(_spawn("goblin_runner", 3))
	_captives.tick(0.01)
	_captives.tick(20.0)
	assert_int(_only().state).is_equal(Captives.State.CREW)


func test_the_smith_mends_his_tower_and_makes_it_hit_harder() -> void:
	var tower: TowerMissionState = _add_tower(1, Vector2i(5, 4))
	tower.top = TopComponent.new()
	var entry: Dictionary = {"cell": Vector2i.ZERO}
	var before: float = _towers._hit_damage(tower, entry, false)
	tower.max_hp = 100.0
	tower.current_hp = 50.0
	tower.sabotaged_remaining = 3.0
	_man(Captives.TRADE_SMITH)
	assert_float(_towers._hit_damage(tower, entry, false)).is_equal_approx(before * 1.15, 0.01)
	assert_float(_towers._haste_of(tower)).is_equal_approx(1.0, 0.001)
	_captives.tick(1.9)
	assert_float(tower.current_hp).is_equal(50.0)
	_captives.tick(0.2)
	assert_float(tower.current_hp).is_equal_approx(54.0, 0.01)
	assert_float(tower.sabotaged_remaining).is_equal_approx(1.0, 0.01)
	assert_str(_towers.holds_line(1)).contains("15")


func test_the_elder_sees_further_from_a_tower_whose_range_has_an_end() -> void:
	var nearest: TowerMissionState = _add_tower(1, Vector2i(1, 4))
	nearest.focus = FocusComponent.new()
	nearest.focus.whole_map = true
	var tower: TowerMissionState = _add_tower(2, Vector2i(9, 4))
	tower.focus = FocusComponent.new()
	var before: int = _towers.effective_range_of(tower)
	_man(Captives.TRADE_ELDER)
	assert_int(_towers.effective_range_of(tower)).is_equal(before + 1)
	assert_int(nearest.crew_range_cells).is_equal(0)
	assert_str(_towers.holds_line(2)).contains("+1")


func test_a_villager_is_sent_to_another_tower_and_takes_the_bonus_along() -> void:
	var near: TowerMissionState = _add_tower(1, Vector2i(5, 4))
	var far: TowerMissionState = _add_tower(2, Vector2i(12, 4))
	_add_tower(3, Vector2i(14, 2), "AURA")
	_man(Captives.TRADE_HAND)
	assert_array(_captives.get_send_targets(1)).is_equal([2])
	assert_array(_captives.get_send_targets(2)).is_empty()  # nobody there to send
	assert_bool(_captives.send_crew(1, 3)).is_false()
	assert_bool(_captives.send_crew(1, 2)).is_true()
	assert_float(near.crew_haste).is_equal(0.0)
	assert_float(far.crew_haste).is_equal(0.0)  # still on the way
	_captives.tick(20.0)
	assert_float(far.crew_haste).is_equal(_captives.numbers.crew_haste)
	assert_float(near.crew_haste).is_equal(0.0)


func test_sent_to_a_manned_tower_the_two_change_places() -> void:
	var first: TowerMissionState = _add_tower(1, Vector2i(5, 4))
	var second: TowerMissionState = _add_tower(2, Vector2i(12, 4))
	_kill(_spawn("goblin_runner", 3))
	_kill(_spawn("goblin_runner", 5))
	_captives.tick(0.01)
	_captives.tick(20.0)
	assert_bool(first.crew_haste > 0.0 and second.crew_damage > 0.0).is_true()
	assert_bool(_captives.send_crew(1, 2)).is_true()
	_captives.tick(20.0)
	assert_bool(first.crew_damage > 0.0 and second.crew_haste > 0.0).is_true()
	assert_float(first.crew_haste + second.crew_damage).is_equal(0.0)


func test_nobody_changes_towers_during_a_wave_nor_an_elder_for_a_tower_that_sees_it_all() -> void:
	_add_tower(1, Vector2i(5, 4))
	var all_seeing: TowerMissionState = _add_tower(2, Vector2i(12, 4))
	all_seeing.focus = FocusComponent.new()
	all_seeing.focus.whole_map = true
	_man(Captives.TRADE_ELDER)
	assert_array(_captives.get_send_targets(1)).is_empty()
	all_seeing.focus.whole_map = false
	assert_array(_captives.get_send_targets(1)).is_equal([2])
	_towers._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	assert_bool(_captives.send_crew(1, 2)).is_false()

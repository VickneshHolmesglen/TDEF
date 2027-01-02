extends GdUnitTestSuite

## Repairing towers by hand (GDD hero.md Rule 26d): the blows, what stops the
## work, which tower is picked, the lost basic attacks and the visuals.

const HERO_AT: Vector2 = Vector2(400.0, 300.0)

var _hero: Hero
var _towers: TowerSystem
var _repair: HeroRepair
var _tuning: HeroTuning
var _spy: EventBusSpy


func before_test() -> void:
	_hero = Hero.new()
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero.global_position = HERO_AT
	_hero.apply_placeholder_base_stats()
	_hero._phase = Hero.HeroPhase.COMBAT
	_towers = TowerSystem.new()
	_towers._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	_repair = HeroRepair.new()
	_repair.hero = _hero
	_repair.tower_system = _towers
	add_child(_repair)
	_repair.set_physics_process(false)
	_tuning = HeroTuning.load_default()
	_spy = EventBusSpy.new()
	for bus_signal: Signal in [GEventBus.tower_repaired, GEventBus.hero_repair_target_changed,
			GEventBus.hero_auto_attacked]:
		_spy.watch(bus_signal)


func after_test() -> void:
	_spy.disconnect_all()
	_repair.free()
	_towers.free()
	_hero.free()


func _tower(id: int, offset: Vector2, hp: float, max_hp: float = 200.0) -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = id
	state.world_position = HERO_AT + offset
	state.foundation = FoundationComponent.new()
	state.max_hp = max_hp
	state.current_hp = hp
	_towers.placed_towers[id] = state
	return state


## Holds the key for `blows` blows.
func _work(blows: int) -> void:
	for i: int in blows:
		_repair.tick(_tuning.repair_blow_s, true)


func test_hero_repair_each_blow_restores_a_share_of_max_hp() -> void:
	var tower := _tower(1, Vector2(64.0, 0.0), 100.0)
	_repair.tick(_tuning.repair_blow_s * 0.5, true)
	assert_float(tower.current_hp).is_equal(100.0)
	assert_bool(_repair.is_working()).is_true()
	_repair.tick(_tuning.repair_blow_s * 0.5 + 0.001, true)
	assert_float(tower.current_hp).is_equal_approx(100.0 + 200.0 * _tuning.repair_share_per_blow, 0.001)
	assert_int(_spy.count("tower_repaired")).is_equal(1)


func test_hero_repair_stops_at_full_hp() -> void:
	var tower := _tower(1, Vector2(64.0, 0.0), 199.0)
	_work(3)
	assert_float(tower.current_hp).is_equal(200.0)
	assert_int(_spy.count("tower_repaired")).is_equal(1)
	assert_float((_spy.emissions["tower_repaired"] as Array)[0][1]).is_equal(1.0)
	assert_bool(_repair.is_working()).is_false()
	assert_bool(_hero.is_repairing()).is_false()
	assert_int(_repair.get_target()).is_equal(-1)


func test_hero_repair_needs_the_key_a_wave_and_a_damaged_tower_in_reach() -> void:
	var tower := _tower(1, Vector2(64.0, 0.0), 100.0)
	_repair.tick(5.0, false)
	assert_int(_repair.get_target()).is_equal(1)  # the hint shows before the key is held
	_towers._current_phase = TowerSystem.Phase.INTERMISSION
	_work(2)
	_towers._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	tower.world_position = HERO_AT + Vector2(WorldRange.radius_px(_tuning.repair_range_cells) + 2.0, 0.0)
	_work(2)
	assert_float(tower.current_hp).is_equal(100.0)
	assert_int(_repair.get_target()).is_equal(-1)


func test_hero_repair_walking_or_rolling_stops_the_work() -> void:
	var tower := _tower(1, Vector2(64.0, 0.0), 100.0)
	_repair.tick(_tuning.repair_blow_s * 0.9, true)
	_hero._input_direction = Vector2.LEFT
	_repair.tick(_tuning.repair_blow_s, true)
	assert_bool(_hero.is_repairing()).is_false()
	_hero._input_direction = Vector2.ZERO
	_hero._roll_remaining = 0.2
	_repair.tick(_tuning.repair_blow_s, true)
	_hero._roll_remaining = 0.0
	_repair.tick(_tuning.repair_blow_s * 0.9, true)  # the unfinished blow was lost
	assert_float(tower.current_hp).is_equal(100.0)


func test_hero_repair_damage_interrupts_the_work_for_a_moment() -> void:
	var tower := _tower(1, Vector2(64.0, 0.0), 100.0)
	_repair.tick(0.1, true)
	GEventBus.hero_damage_taken.emit(5, 0)
	_repair.tick(_tuning.repair_interrupt_s - 0.01, true)
	assert_bool(_repair.is_working()).is_false()
	assert_float(tower.current_hp).is_equal(100.0)
	_repair.tick(0.02, true)
	assert_bool(_repair.is_working()).is_true()


func test_hero_repair_picks_the_nearest_and_stays_until_it_is_whole() -> void:
	var near := _tower(1, Vector2(60.0, 0.0), 180.0)
	var far := _tower(2, Vector2(-80.0, 0.0), 100.0)
	_repair.tick(0.1, true)
	assert_int(_repair.get_target()).is_equal(1)
	far.world_position = HERO_AT + Vector2(-50.0, 0.0)
	_repair.tick(0.1, true)
	assert_int(_repair.get_target()).is_equal(1)
	near.current_hp = near.max_hp
	_repair.tick(0.1, true)
	assert_int(_repair.get_target()).is_equal(2)


func test_hero_repair_destroyed_tower_ends_the_work() -> void:
	_tower(1, Vector2(64.0, 0.0), 100.0)
	_repair.tick(0.1, true)
	_towers.placed_towers.erase(1)
	_repair.tick(1.0, true)
	assert_bool(_hero.is_repairing()).is_false()
	assert_array((_spy.emissions["hero_repair_target_changed"] as Array).map(func(e: Array) -> int: return e[0])) \
			.is_equal([1, -1])


func test_hero_repair_starts_no_basic_attack_but_lands_one_already_swinging() -> void:
	_hero._monster_cache[7] = {"cell": Vector2i.ZERO, "hp": 100.0, "monster_id": &"goblin_runner",
			"tier": 0, "path_step": 1, "armor": 0.0, "evasion": 0.0, "elemental_resistances": {}}
	_hero.monster_position_source = func(_id: int) -> Vector2: return HERO_AT + Vector2(40.0, 0.0)
	_hero.set_repairing(true)
	_hero._on_attack_timer_timeout()
	assert_int(_spy.count("hero_auto_attacked")).is_equal(0)
	_hero._swing_started = true
	_hero._on_attack_timer_timeout()
	assert_int(_spy.count("hero_auto_attacked")).is_equal(1)
	_hero.set_repairing(false)
	_hero._on_attack_timer_timeout()
	assert_int(_spy.count("hero_auto_attacked")).is_equal(2)


func test_hero_repair_action_is_bound_to_key_and_gamepad() -> void:
	var kinds: Array[String] = []
	for event: InputEvent in InputMap.action_get_events(&"repair"):
		kinds.append(event.get_class())
	assert_array(kinds).contains_exactly_in_any_order(["InputEventKey", "InputEventJoypadButton"])


func test_hero_repair_bar_shows_damage_and_leaves_once_whole() -> void:
	var bar := TowerHealthBar.new()
	add_child(bar)
	bar.set_health(50.0, 200.0)
	bar.show_hint(true)
	assert_float(bar.get_share()).is_equal(0.25)
	assert_bool(bar.is_hint_shown()).is_true()
	bar.set_health(200.0, 200.0)
	assert_bool(bar.is_hint_shown()).is_false()
	bar._process(2.0)
	assert_bool(bar.is_queued_for_deletion()).is_true()


func test_hero_repair_sparks_free_themselves() -> void:
	for finished: bool in [false, true]:
		var fx := TowerRepairSparks.new()
		add_child(fx)
		fx.setup(Vector2(40.0, 0.0), finished)
		await get_tree().process_frame
		fx._process(TowerRepairSparks.LIFETIME)
		assert_bool(fx.is_queued_for_deletion()).is_true()


## Escort missions (escort-mission spec 2026-12-25): the caravan comes first.
func test_hero_repair_hammers_a_damaged_caravan_before_a_tower() -> void:
	_tower(1, Vector2(20.0, 0.0), 50.0)
	var caravan := EscortCaravan.new()
	caravan.lane_source = func() -> Array[Vector2i]: return []
	add_child(caravan)
	caravan.set_physics_process(false)
	caravan._escort = true
	caravan._points = PackedVector2Array([HERO_AT, HERO_AT + Vector2(200.0, 0.0)])
	caravan._length = 200.0
	caravan._strength = caravan.numbers.strength - 2
	_repair.caravan = caravan
	_work(1)
	assert_bool(_repair.is_at_caravan()).is_true()
	assert_int(_repair.get_target()).is_equal(-1)
	_work(3)
	assert_int(caravan.get_strength()).is_equal(caravan.numbers.strength)
	assert_bool(_repair.is_at_caravan()).is_false()
	assert_int(_repair.get_target()).is_equal(1)
	caravan.free()


func test_hero_repair_blows_cut_a_jam_even_on_a_whole_tower() -> void:
	var tower := _tower(1, Vector2(64.0, 0.0), 200.0)
	tower.sabotaged_remaining = 2.0
	_work(1)
	assert_float(tower.sabotaged_remaining).is_equal_approx(2.0 - _tuning.repair_jam_cut_s, 0.001)
	assert_int(_spy.count("tower_repaired")).is_equal(0)
	_work(5)
	assert_float(tower.sabotaged_remaining).is_equal(0.0)
	assert_bool(_repair.is_working()).is_false()

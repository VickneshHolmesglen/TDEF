extends GdUnitTestSuite

## Three-hit basic attack combo (GDD hero.md Rule 6a): blow order, damage,
## rhythm, the slam's shockwave, the reset, and the model's swings.

const TARGET: int = 1
const NEIGHBOUR: int = 2
const FAR: int = 3

var _hero: Hero
var _tuning: HeroTuning
var _spy: EventBusSpy
var _positions: Dictionary[int, Vector2] = {}


func before_test() -> void:
	_hero = Hero.new()
	add_child(_hero)
	_hero.set_process(false)
	_hero.set_physics_process(false)
	_hero.global_position = Vector2(400.0, 300.0)
	_hero.apply_placeholder_base_stats()
	_hero._phase = Hero.HeroPhase.COMBAT
	_tuning = HeroTuning.load_default()
	_positions = {TARGET: Vector2(450.0, 300.0)}
	_hero.monster_position_source = func(id: int) -> Vector2: return _positions.get(id, Vector2.INF)
	_cache(TARGET, 5)
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.hero_auto_attacked)
	_spy.watch(GEventBus.hero_combo_struck)


func after_test() -> void:
	_spy.disconnect_all()
	remove_child(_hero)
	_hero.free()


func _cache(id: int, path_step: int) -> void:
	_hero._monster_cache[id] = {"cell": Vector2i.ZERO, "hp": 100.0, "monster_id": &"goblin_runner",
			"tier": 0, "path_step": path_step, "armor": 0.0, "evasion": 0.0, "elemental_resistances": {}}


func _strike(times: int) -> void:
	for i: int in times:
		_hero._on_attack_timer_timeout()


func _attack(index: int) -> HeroAutoAttackEvent:
	return (_spy.emissions["hero_auto_attacked"] as Array)[index][0] as HeroAutoAttackEvent


func test_hero_combo_blows_cycle_and_the_third_hits_harder() -> void:
	_strike(4)
	var steps: Array = (_spy.emissions["hero_combo_struck"] as Array).map(func(e: Array) -> int: return e[0])
	assert_array(steps).is_equal([0, 1, 2, 0])
	var base: float = _attack(0).base_damage
	assert_float(_attack(1).base_damage).is_equal_approx(base, 0.001)
	assert_float(_attack(2).base_damage).is_equal_approx(base * 1.5, 0.001)
	assert_float(_attack(3).base_damage).is_equal_approx(base, 0.001)


func test_hero_combo_rhythm_keeps_the_average_attack_interval() -> void:
	var total: float = 0.0
	for i: int in 3:
		_strike(1)
		total += _hero._attack_timer.wait_time
	assert_float(total).is_equal_approx(3.0 * _tuning.auto_attack_interval_s, 0.001)
	assert_float(_hero._attack_timer.wait_time).is_equal_approx(1.5, 0.001)


func test_hero_combo_slam_splashes_only_monsters_near_the_target() -> void:
	var cell: float = GGrid.get_cell_size()
	_positions[NEIGHBOUR] = _positions[TARGET] + Vector2(0.0, cell * 0.9)
	_positions[FAR] = _positions[TARGET] + Vector2(0.0, cell * 1.2)
	_cache(NEIGHBOUR, 1)
	_cache(FAR, 1)
	_strike(2)
	assert_int(_spy.count("hero_auto_attacked")).is_equal(2)
	_strike(1)
	assert_int(_spy.count("hero_auto_attacked")).is_equal(4)
	var splash: HeroAutoAttackEvent = _attack(3)
	assert_int(splash.target_id).is_equal(NEIGHBOUR)
	assert_float(splash.base_damage).is_equal_approx(_attack(2).base_damage * _tuning.combo_splash_share, 0.001)
	assert_bool(splash.is_crit).is_false()
	assert_float(splash.hero_lifesteal_fraction).is_equal(0.0)


func test_hero_combo_slam_spares_a_burrowed_neighbour() -> void:
	_positions[NEIGHBOUR] = _positions[TARGET]
	_cache(NEIGHBOUR, 1)
	_hero.monster_targetable_source = func(id: int) -> bool: return id != NEIGHBOUR
	_strike(3)
	assert_int(_spy.count("hero_auto_attacked")).is_equal(3)


func test_hero_combo_starts_over_after_the_hold_time() -> void:
	_strike(2)
	_hero._tick_combo(_tuning.combo_hold_s - 0.1)
	assert_int(_hero._combo_step).is_equal(2)
	_hero._tick_combo(0.2)
	assert_int(_hero._combo_step).is_equal(0)


func test_hero_combo_whiffing_a_blow_does_not_advance_it() -> void:
	_strike(1)
	_positions[TARGET] = Vector2(5000.0, 0.0)
	_strike(1)
	assert_int(_hero._combo_step).is_equal(1)
	assert_int(_spy.count("hero_combo_struck")).is_equal(1)


func test_hero_model_swings_are_distinct_and_return_to_the_walk() -> void:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(Hero.MODEL_ID)
	var skeleton: Skeleton3D = model._skeleton
	var hand: int = skeleton.find_bone(&"hand.R")
	model.advance(Vector3.ZERO, Vector2.ZERO, 0.0, 1.0)
	var rest: Vector3 = skeleton.get_bone_global_pose(hand).origin
	var peaks: Array[Vector3] = []
	for step: int in 3:
		var lead: float = HeroSwing.windup_seconds(step)
		model.play_swing(step, Vector2.RIGHT, lead, 1.0)
		model.advance(Vector3.ZERO, Vector2.ZERO, lead - 0.07, 1.0)
		peaks.append(skeleton.get_bone_global_pose(hand).origin)
		model.advance(Vector3.ZERO, Vector2.ZERO, 1.0, 1.0)
		model.advance(Vector3.ZERO, Vector2.ZERO, 0.0, 1.0)
		assert_bool(model.get_swing().is_active()).is_false()
		assert_vector(skeleton.get_bone_global_pose(hand).origin).is_equal_approx(rest, Vector3.ONE * 0.001)
	assert_float(peaks[0].z).is_greater(0.4)  # wound back on the right
	assert_float(peaks[1].z).is_less(0.0)  # across the body on the left
	var head: float = skeleton.get_bone_global_rest(skeleton.find_bone(&"head")).origin.y
	assert_float(peaks[2].y).is_greater(head)  # overhead


func test_hero_combo_effects_draw_and_free_themselves() -> void:
	for step: int in 3:
		var fx := HeroComboEffect.new()
		add_child(fx)
		fx.setup(step, Vector2(-120.0, 30.0), 64.0)
		await get_tree().process_frame
		assert_bool(fx.is_queued_for_deletion()).is_false()
		fx._process(fx.lifetime())
		assert_bool(fx.is_queued_for_deletion()).is_true()

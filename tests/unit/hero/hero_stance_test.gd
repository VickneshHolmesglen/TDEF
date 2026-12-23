extends GdUnitTestSuite

## Combat stances (GDD hero.md Rule 6b): Longshot's reach, damage, piercing
## third bolt, kill credit, the switch delay, persistence and visuals.

const TARGET: int = 1
const BEHIND: int = 2
const ASIDE: int = 3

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
	_hero._longshot = false
	_hero._phase = Hero.HeroPhase.COMBAT
	_tuning = HeroTuning.load_default()
	_positions = {}
	_hero.monster_position_source = func(id: int) -> Vector2: return _positions.get(id, Vector2.INF)
	_spy = EventBusSpy.new()
	for bus_signal: Signal in [GEventBus.hero_auto_attacked, GEventBus.hero_combo_struck,
			GEventBus.hero_bolt_shot, GEventBus.hero_stance_changed]:
		_spy.watch(bus_signal)


func after_test() -> void:
	_spy.disconnect_all()
	remove_child(_hero)
	_hero.free()


func _place(id: int, offset: Vector2, path_step: int) -> void:
	_positions[id] = _hero.global_position + offset
	_hero._monster_cache[id] = {"cell": Vector2i.ZERO, "hp": 100.0, "monster_id": &"goblin_runner",
			"tier": 0, "path_step": path_step, "armor": 0.0, "evasion": 0.0, "elemental_resistances": {}}


func _attacks() -> Array:
	return (_spy.emissions["hero_auto_attacked"] as Array).map(func(e: Array) -> HeroAutoAttackEvent: return e[0])


func _death(id: int) -> MonsterDiedEvent:
	var payload := MonsterDiedEvent.new()
	payload.entity_id = id
	payload.world_position = _positions[id]
	return payload


func test_hero_stance_longshot_reaches_a_monster_close_combat_cannot() -> void:
	_place(TARGET, Vector2(_hero.get_effective_stat(&"attack_range") * 1.4, 0.0), 5)
	_hero._on_attack_timer_timeout()
	assert_int(_spy.count("hero_auto_attacked")).is_equal(0)
	assert_bool(_hero.toggle_stance()).is_true()
	_hero._on_attack_timer_timeout()
	assert_int(_spy.count("hero_auto_attacked")).is_equal(1)
	assert_int(_spy.count("hero_bolt_shot")).is_equal(1)
	assert_int(_spy.count("hero_combo_struck")).is_equal(0)


func test_hero_stance_longshot_deals_the_reduced_damage() -> void:
	_place(TARGET, Vector2(50.0, 0.0), 5)
	_hero._on_attack_timer_timeout()
	_hero.toggle_stance()
	_hero._on_attack_timer_timeout()
	assert_float(_attacks()[1].base_damage).is_equal_approx(
			_attacks()[0].base_damage * _tuning.longshot_damage_multiplier, 0.001)


func test_hero_stance_third_bolt_pierces_only_along_its_line() -> void:
	_place(TARGET, Vector2(80.0, 0.0), 5)
	_place(BEHIND, Vector2(300.0, 10.0), 1)
	_place(ASIDE, Vector2(80.0, 60.0), 1)
	_hero.toggle_stance()
	for i: int in 3:
		_hero._on_attack_timer_timeout()
	var hits: Array = _attacks()
	assert_array(hits.map(func(p: HeroAutoAttackEvent) -> int: return p.target_id)).is_equal(
			[TARGET, TARGET, TARGET, BEHIND])
	assert_float(hits[3].base_damage).is_equal_approx(hits[2].base_damage * _tuning.longshot_pierce_share, 0.001)
	var last: Array = (_spy.emissions["hero_bolt_shot"] as Array)[2]
	assert_float((last[2] as Vector2).x).is_equal_approx(400.0 + _hero.get_basic_attack_reach(), 0.1)


func test_hero_stance_far_kill_is_direct_only_for_a_monster_a_bolt_hit() -> void:
	var far: float = _hero.get_effective_stat(&"attack_range") * 1.4
	_place(TARGET, Vector2(far, 0.0), 5)
	_place(ASIDE, Vector2(0.0, far), 1)
	_hero.toggle_stance()
	_hero._on_attack_timer_timeout()
	assert_bool(_hero.is_direct_kill(_death(TARGET))).is_true()
	assert_bool(_hero.is_direct_kill(_death(ASIDE))).is_false()
	_hero._on_monsters_cleared()
	assert_bool(_hero.is_direct_kill(_death(TARGET))).is_false()


func test_hero_stance_switching_restarts_the_combo_and_never_attacks_sooner() -> void:
	_place(TARGET, Vector2(50.0, 0.0), 5)
	_hero._on_attack_timer_timeout()
	assert_int(_hero._combo_step).is_equal(1)
	_hero._attack_timer.start(0.05)
	_hero.toggle_stance()
	assert_int(_hero._combo_step).is_equal(0)
	assert_float(_hero._attack_timer.time_left).is_equal_approx(_tuning.stance_switch_s, 0.001)
	_hero._attack_timer.start(1.5)
	_hero.toggle_stance()
	assert_float(_hero._attack_timer.time_left).is_equal_approx(1.5, 0.001)


func test_hero_stance_cannot_change_once_the_mission_is_over() -> void:
	_hero._phase = Hero.HeroPhase.DEAD
	assert_bool(_hero.toggle_stance()).is_false()
	assert_bool(_hero.is_longshot()).is_false()
	assert_int(_spy.count("hero_stance_changed")).is_equal(0)


func test_hero_stance_survives_a_save_and_the_mission_launch_reset() -> void:
	_hero.toggle_stance()
	var data: Dictionary = _hero.get_save_data()
	_hero.toggle_stance()
	assert_bool(_hero.restore_save_data(data)).is_true()
	assert_bool(_hero.is_longshot()).is_true()
	_hero.apply_placeholder_base_stats()
	assert_bool(_hero.is_longshot()).is_true()
	assert_bool((_spy.emissions["hero_stance_changed"] as Array)[-1][2]).is_false()  # announced, not switched
	data.erase("longshot")  # a save from before stances
	assert_bool(_hero.restore_save_data(data)).is_true()
	assert_bool(_hero.is_longshot()).is_false()


func test_hero_stance_crossbow_replaces_the_weapon_in_hand() -> void:
	assert_bool(UnitModel3D.has_attachment(Hero.MODEL_LONGSHOT_WEAPON)).is_true()
	assert_array(Hero.model_gear_ids(Hero.MODEL_LONGSHOT_WEAPON)) \
			.contains([Hero.MODEL_LONGSHOT_WEAPON]).not_contains([Hero.MODEL_DEFAULT_WEAPON])


func test_hero_stance_aiming_levels_the_crossbow() -> void:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(Hero.MODEL_ID)
	var hand: int = model._skeleton.find_bone(&"hand.R")
	for step: int in [HeroSwing.BOLT, HeroSwing.HEAVY_BOLT]:
		var lead: float = HeroSwing.windup_seconds(step)
		model.play_swing(step, Vector2.RIGHT, lead, 1.0)
		model.advance(Vector3.ZERO, Vector2.ZERO, lead - 0.01, 1.0)
		var turned: Basis = model._skeleton.get_bone_global_pose(hand).basis.orthonormalized() \
				* model._skeleton.get_bone_global_rest(hand).basis.orthonormalized().inverse()
		var aim: Vector3 = turned * Vector3.UP  # the weapon points up out of a hanging fist
		assert_float(absf(aim.y)).is_less(0.2)
		assert_float(aim.x).is_greater(0.9)
		model.advance(Vector3.ZERO, Vector2.ZERO, 1.0, 1.0)


func test_hero_stance_effects_free_themselves() -> void:
	for pierce: bool in [false, true]:
		var fx := HeroBoltEffect.new()
		add_child(fx)
		fx.setup(Vector2(200.0, 40.0), pierce)
		await get_tree().process_frame
		fx._process(fx.lifetime())
		assert_bool(fx.is_queued_for_deletion()).is_true()
	var ring := HeroStanceRing.new()
	add_child(ring)
	ring.setup(true, 352.0, func() -> Vector2: return Vector2(10.0, 20.0))
	await get_tree().process_frame
	assert_vector(ring.global_position).is_equal(Vector2(10.0, 20.0))
	ring._process(ring.lifetime())
	assert_bool(ring.is_queued_for_deletion()).is_true()

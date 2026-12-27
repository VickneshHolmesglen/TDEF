## Towers that bosses give up when first beaten, and the two rules only they
## have: the finishing blow and the quake (boss-blueprints spec 2026-12-27).
extends GdUnitTestSuite

const WARLORD: StringName = &"goblin_warlord_boss"
const AXE: StringName = &"headsmans_axe"
const MAUL: StringName = &"ogres_maul"
const RAMP: StringName = &"rockslide_ramp"
const TREE: StringName = &"wraithwood"
const ROOST: StringName = &"emberwing_roost"
const MAW: StringName = &"mire_maw"
const NEST: StringName = &"brood_nest"
const BINDER: StringName = &"duskbinder"
const WALL: StringName = &"wardens_wall"
const CAP: StringName = &"sporecap"
const HORN: StringName = &"prism_horn"
const OBELISK: StringName = &"rift_obelisk"
const ORIGIN: Vector2 = Vector2(1000.0, 1000.0)

var _select: MissionSelect
var _achv: Achievements
var _ts: TowerSystem
var _positions: Dictionary = {}
var _hits: Dictionary = {}
var _won: Array[StringName] = []


## Not in the tree: nodes stay off the real save system and event bus.
func before_test() -> void:
	_select = auto_free(MissionSelect.new())
	_achv = auto_free(Achievements.new())
	_achv.mission_select = _select
	_ts = auto_free(TowerSystem.new())
	_ts.monster_position_source = func(id: int) -> Vector2: return _positions.get(id, Vector2.INF)
	_positions = {}
	_hits = {}
	_won = []
	GEventBus.boss_blueprint_won.connect(_note_won)
	GEventBus.tower_attacked.connect(_note_hit)


func after_test() -> void:
	GEventBus.boss_blueprint_won.disconnect(_note_won)
	GEventBus.tower_attacked.disconnect(_note_hit)


func _note_won(tower_id: StringName) -> void:
	_won.append(tower_id)


func _note_hit(_tower: int, target: int, damage: float, _siege: bool, _armored: bool, _effect: String,
		_value: float, _duration: float, _pen: float, _crit: bool) -> void:
	_hits[target] = damage


func _beat(boss: StringName) -> void:
	var event := MonsterDiedEvent.new()
	event.monster_id = boss
	event.kill_source = "tower"
	event.tier = Achievements.BOSS_TIER
	_achv._on_monster_died(event)


func _blueprint(tower_id: StringName) -> TowerBlueprintData:
	return GGameDataRegistry.get_tower_blueprint(tower_id)


func _state(tower_id: StringName) -> TowerMissionState:
	var blueprint: TowerBlueprintData = _blueprint(tower_id)
	var state := TowerMissionState.new()
	state.tower_id = 9
	state.foundation = blueprint.foundation.duplicate_deep()
	state.weapon = blueprint.weapon.duplicate_deep()
	state.focus = blueprint.focus.duplicate_deep()
	state.power = blueprint.power.duplicate_deep()
	state.shaft = ShaftComponent.new()
	state.top = TopComponent.new()
	state.world_position = ORIGIN
	_ts.placed_towers[9] = state
	return state


## `share`: how far away, as a share of the maul's two-cell reach.
func _monster(id: int, share: float, extra: Dictionary = {}) -> void:
	_ts._monster_cache[id] = {"cell": Vector2i.ZERO, "hp": 100.0, "is_armored": false, "path_step_index": id,
			"is_flying": false, "archetype_tag": &""}.merged(extra, true)
	_positions[id] = ORIGIN + Vector2(WorldRange.radius_px(2) * share, 0.0)


func test_blueprint_is_locked_until_its_boss_falls_and_is_won_once() -> void:
	assert_bool(BossBlueprints.is_owned(_blueprint(AXE), _achv, _select)).is_false()
	assert_bool(BossBlueprints.is_owned(_blueprint(&"archer"), _achv, _select)).is_true()
	_beat(WARLORD)
	_beat(WARLORD)
	assert_array(_won).is_equal([AXE])
	assert_bool(BossBlueprints.is_owned(_blueprint(AXE), _achv, _select)).is_true()
	assert_bool(BossBlueprints.is_owned(_blueprint(MAUL), _achv, _select)).is_false()


func test_blueprint_is_there_on_a_save_that_cleared_the_map_before() -> void:
	var record := MissionCompletionRecord.new()
	record.completed = true
	_select._completion_ledger["the_gap"] = {1: record}
	assert_bool(BossBlueprints.is_owned(_blueprint(AXE), _achv, _select)).is_true()
	_beat(WARLORD)
	assert_array(_won).is_empty()


func test_every_boss_blueprint_names_a_real_boss_has_a_model_and_its_own_branches() -> void:
	var bosses: Array[StringName] = BossTrophies.new(_achv, _select).bosses()
	var held: Array[StringName] = []
	for blueprint: TowerBlueprintData in GGameDataRegistry.get_all_tower_blueprints().values():
		if blueprint.dropped_by == &"":
			continue
		assert_array(bosses).contains([blueprint.dropped_by])
		assert_array(held).not_contains([blueprint.dropped_by])
		held.append(blueprint.dropped_by)
		assert_bool(blueprint.validate() and blueprint.validate_placement_cost_matches_formula_4()).is_true()
		assert_str(blueprint.weapon.rule_summary()).is_not_empty()
		assert_array(TowerInstance.model_keys(blueprint.foundation.archetype, blueprint.foundation.component_id,
				blueprint.weapon.component_id)).is_not_empty()
		for path: StringName in TowerSpecialization.paths_for_style(TowerSpecialization.style_of(_state(blueprint.tower_id))):
			assert_bool(TowerBranchEmblem.GLYPHS.has(path) and TowerSpecialization.PATH_COLORS.has(path)).is_true()
			assert_str(TowerSpecialization.description(path)).not_contains("TOWER_SPEC")
	assert_int(held.size()).is_equal(bosses.size())


func test_quake_hits_everything_on_the_ground_in_range_at_full_strength() -> void:
	var state: TowerMissionState = _state(MAUL)
	_monster(1, 0.1)
	_monster(2, 0.95)
	_monster(3, 0.5, {"is_flying": true})
	_monster(4, 1.05)
	_ts._try_attack(state)
	await get_tree().process_frame
	assert_array(_hits.keys()).contains_exactly_in_any_order([1, 2])
	assert_float(_hits[1]).is_equal_approx(24.0 * 1.6, 0.01)
	assert_float(_hits[2]).is_equal(_hits[1])
	assert_int(state.shots_fired).is_equal(1)
	assert_float(state.damage_dealt).is_equal_approx(24.0 * 1.6 * 2.0, 0.01)


func test_quake_rests_with_nothing_but_flyers_around() -> void:
	var state: TowerMissionState = _state(MAUL)
	_monster(3, 0.5, {"is_flying": true})
	_ts._try_attack(state)
	assert_int(state.shots_fired).is_equal(0)
	assert_int(state.idle_ticks).is_equal(1)


func test_axe_goes_for_the_monster_it_can_finish_but_never_for_a_boss() -> void:
	var state: TowerMissionState = _state(AXE)
	var health: Dictionary = {1: 0.15, 2: 0.9, 3: 0.1}
	_ts.monster_health_source = func(id: int) -> float: return health[id]
	_monster(1, 0.5)
	_monster(2, 0.5)
	_monster(3, 0.5, {"is_boss": true})
	assert_int(_ts._find_target(state)).is_equal(1)
	health[1] = 0.5
	assert_int(_ts._find_target(state)).is_equal(3)  # back to the one nearest the gate
	assert_float(_ts.finish_below(9)).is_equal_approx(0.2, 0.001)
	TowerSpecialization.apply(state, &"keen_edge")
	assert_float(_ts.finish_below(9)).is_equal_approx(0.3, 0.001)
	assert_float(_ts.finish_below(404)).is_equal(0.0)
	assert_float(_blueprint(AXE).weapon.finish_below).is_equal_approx(0.2, 0.001)


func test_finishing_blow_kills_the_weak_and_spares_bosses_and_the_healthy() -> void:
	var manager: MonsterManager = auto_free(MonsterManager.new())
	manager.finish_below_source = func(_id: int) -> float: return 0.2
	for case: Array in [[20.0, 0, 0.0], [21.0, 0, 21.0], [5.0, 2, 5.0]]:
		var entity: MonsterEntity = auto_free(MonsterEntity.new())
		entity.resource = MonsterResource.new()
		entity.resource.tier = case[1]
		entity.scaled_hp = 100.0
		entity.current_hp = case[0]
		manager._try_finish(entity, 9)
		assert_float(entity.current_hp).is_equal(case[2])


## The road runs left to right; the target stands at ORIGIN + (100, 0).
func test_boulder_rolls_back_up_the_road_and_hits_each_ground_monster_once() -> void:
	var state: TowerMissionState = _state(RAMP)
	var asked: Array[float] = []
	_ts.monster_trail_source = func(id: int, distance: float) -> PackedVector2Array:
		asked.append(distance)
		return PackedVector2Array([_positions[id], _positions[id] - Vector2(distance, 0.0)])
	_monster(1, 0.0)
	_monster(2, 0.0)
	_monster(3, 0.0, {"is_flying": true})
	_monster(4, 0.0)
	_positions[1] = ORIGIN + Vector2(100.0, 0.0)
	_positions[2] = ORIGIN + Vector2(-60.0, 10.0)
	_positions[3] = ORIGIN + Vector2(-60.0, 0.0)
	_positions[4] = ORIGIN + Vector2(0.0, TowerSystem.BOULDER_REACH_PX + 5.0)
	_ts._monster_cache[1]["path_step_index"] = 9
	_ts._try_attack(state)
	assert_array(asked).is_equal([5.0 * 64.0])
	assert_int(state.shots_fired).is_equal(1)
	_ts._tick_boulders(TowerBoulder.AIR_SECONDS - 0.05)
	await get_tree().process_frame
	assert_dict(_hits).is_empty()  # still in the air
	for _i: int in 120:
		_ts._tick_boulders(1.0 / 60.0)
	await get_tree().process_frame
	assert_array(_hits.keys()).contains_exactly_in_any_order([1, 2])
	assert_float(_hits[2]).is_equal_approx(26.0 * 1.6, 0.01)
	assert_float(state.damage_dealt).is_equal_approx(26.0 * 1.6 * 2.0, 0.01)
	assert_array(_ts._boulders).is_empty()


func test_boulder_goes_with_its_tower() -> void:
	var state: TowerMissionState = _state(RAMP)
	_monster(1, 0.5)
	_ts._try_attack(state)
	var boulder: TowerBoulder = _ts._boulders[0]
	_ts.placed_towers.clear()
	_ts._tick_boulders(0.6)
	await get_tree().process_frame
	assert_bool(boulder.is_done()).is_true()
	assert_dict(_hits).is_empty()


func test_boulder_follows_the_bends_of_its_route() -> void:
	var boulder := TowerBoulder.new(1, PackedVector2Array([Vector2.ZERO, Vector2(100, 0), Vector2(100, 100)]))
	assert_vector(boulder.position()).is_equal(Vector2.ZERO)
	boulder.advance(TowerBoulder.AIR_SECONDS + 150.0 / TowerBoulder.SPEED)
	assert_vector(boulder.position()).is_equal_approx(Vector2(100, 50), Vector2.ONE * 0.01)
	assert_bool(boulder.is_rolling()).is_true()
	boulder.advance(1.0)
	assert_vector(boulder.position()).is_equal(Vector2(100, 100))
	assert_bool(boulder.is_done()).is_true()


func _fall(at: Vector2, source: String = "hero") -> void:
	var event := MonsterDiedEvent.new()
	event.world_position = at
	event.kill_source = source
	_ts._on_monster_died(event)


func test_wraithwood_takes_in_the_fallen_nearby_up_to_its_cap_until_the_wave_ends() -> void:
	var state: TowerMissionState = _state(TREE)
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	_fall(ORIGIN + Vector2(WorldRange.radius_px(4) * 1.1, 0.0))
	_fall(ORIGIN, "wave_end")
	assert_int(state.spirits).is_equal(0)
	for _i: int in 6:
		_fall(ORIGIN + Vector2(80.0, 0.0))
	assert_int(state.spirits).is_equal(4)
	TowerSpecialization.apply(state, &"deep_hollow")
	_fall(ORIGIN)
	assert_int(state.spirits).is_equal(5)
	_ts._on_wave_completed(1, 0, false)
	assert_int(state.spirits).is_equal(0)
	# The kill that ended the wave is heard of after the wave is over.
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	_fall(ORIGIN)
	assert_int(state.spirits).is_equal(0)


func test_each_spirit_throws_a_wisp_at_another_monster_first() -> void:
	var state: TowerMissionState = _state(TREE)
	var shots: ProjectileManager = auto_free(ProjectileManager.new())
	_ts._projectile_manager = shots
	shots._tower_system = _ts
	add_child(shots)
	var loosed: Array[int] = []
	var note: Callable = func(_tower: int, ids: PackedInt32Array) -> void: loosed.append_array(ids)
	GEventBus.tower_spirits_loosed.connect(note)
	for id: int in [1, 2, 3]:
		_monster(id, 0.4)
	_ts._try_attack(state)
	assert_array(loosed).is_empty()
	state.spirits = 4
	_ts._try_attack(state)
	GEventBus.tower_spirits_loosed.disconnect(note)
	assert_array(loosed).contains_exactly([1, 2, 3, 1])  # 3 is the tower's own target
	assert_int(state.shots_fired).is_equal(2)
	var hit: float = 12.0 * 1.6
	assert_float(state.damage_dealt).is_equal_approx(hit * 2.0 + hit * TowerSystem.SPIRIT_DAMAGE_SHARE * 4.0, 0.01)


func test_monster_trail_runs_back_along_the_road_and_ends_at_the_spawn() -> void:
	var manager: MonsterManager = auto_free(MonsterManager.new())
	manager._grid = GGrid
	var entity: MonsterEntity = auto_free(MonsterEntity.new())
	entity.current_path.assign([Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1)])
	entity.path_step_index = 2
	entity.route_origin = GGrid.cell_to_world(Vector2i(0, 0))
	entity.path_anchor = GGrid.cell_to_world(Vector2i(2, 0)) + Vector2(0.0, 20.0)
	manager._entity_lookup[7] = entity
	var road: PackedVector2Array = manager.get_monster_trail(7, 1000.0)
	assert_vector(road[0]).is_equal(entity.path_anchor)
	assert_vector(road[1]).is_equal(GGrid.cell_to_world(Vector2i(2, 0)))
	assert_vector(road[-1]).is_equal(entity.route_origin)
	assert_vector(manager.get_monster_trail(7, 30.0)[-1]).is_equal_approx(
			GGrid.cell_to_world(Vector2i(2, 0)) - Vector2(10.0, 0.0), Vector2.ONE * 0.01)
	assert_array(manager.get_monster_trail(8, 30.0)).is_empty()


func _hunt(seconds: float) -> void:
	for _i: int in roundi(seconds * 60.0):
		_ts._tick_combat(1.0 / 60.0)


func test_moth_bites_a_crowd_more_often_than_a_lone_monster() -> void:
	var state: TowerMissionState = _state(ROOST)
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	_monster(1, 1.0)
	_hunt(5.0)
	var lone: int = state.shots_fired
	assert_int(lone).is_between(3, 5)  # 0.8 a second at best
	_monster(2, 1.2)
	_monster(3, 0.8, {"is_flying": true})
	_hunt(5.0)
	assert_int(state.shots_fired - lone).is_greater(lone * 2)
	await get_tree().process_frame
	assert_array(_hits.keys()).contains_exactly_in_any_order([1, 2, 3])
	assert_float(_hits[2]).is_equal_approx(11.0 * 1.6, 0.01)


func test_moth_goes_home_when_the_hunt_is_over_and_leaves_with_its_tower() -> void:
	var state: TowerMissionState = _state(ROOST)
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	_monster(1, 1.5)
	_hunt(0.4)
	assert_int(_ts._moths.size()).is_equal(1)
	var moth: TowerMoth = _ts._moths[0]
	assert_bool(moth.is_home()).is_false()
	_positions[1] = ORIGIN + Vector2(WorldRange.radius_px(5) * 1.2, 0.0)  # it got away
	_hunt(1.0)
	assert_bool(moth.is_home()).is_true()
	_positions[1] = ORIGIN + Vector2(100.0, 0.0)
	state.sabotaged_remaining = 5.0
	_hunt(0.5)
	assert_bool(moth.is_home()).is_true()
	_ts.placed_towers.clear()
	_hunt(0.1)
	assert_bool(moth.gone).is_true()
	assert_array(_ts._moths).is_empty()


func test_second_moth_goes_after_another_monster() -> void:
	var state: TowerMissionState = _state(ROOST)
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	TowerSpecialization.apply(state, &"second_moth")
	_monster(1, 2.0)
	_monster(2, 2.1)
	_hunt(0.1)
	assert_int(_ts._moths.size()).is_equal(2)
	assert_array([_ts._moths[0].target_id, _ts._moths[1].target_id]).contains_exactly_in_any_order([1, 2])


func test_maw_swallows_each_monster_once_and_only_lashes_bosses() -> void:
	var state: TowerMissionState = _state(MAW)
	var gulps: Array = []
	_ts.monster_swallow_sink = func(id: int, tower: int, seconds: float, cells: float) -> bool:
		gulps.append([id, tower, cells])
		assert_float(seconds).is_equal_approx(1.9, 0.01)
		return true
	_monster(1, 0.5)
	_monster(2, 0.6, {"is_boss": true})
	_monster(3, 0.7, {"is_flying": true})
	_ts._try_attack(state)
	assert_array(gulps).is_equal([[1, 9, 3.0]])  # not the boss, though it is further on
	await get_tree().process_frame
	assert_dict(_hits).is_empty()
	_ts._on_monster_spat(1, 9, false)
	_ts._on_monster_spat(1, 9, true)
	await get_tree().process_frame
	assert_float(_hits[1]).is_equal_approx(34.0 * 1.6, 0.01)
	_ts._try_attack(state)
	await get_tree().process_frame
	assert_int(gulps.size()).is_equal(1)
	assert_bool(_hits.has(2)).is_true()
	assert_bool(_hits.has(3)).is_false()
	TowerSpecialization.apply(state, &"second_stomach")
	_monster(4, 0.2)
	_monster(5, 0.3)
	_ts._try_attack(state)
	assert_int(gulps.size()).is_equal(3)


func test_swallowed_monster_is_out_of_reach_then_back_up_the_road() -> void:
	var manager: MonsterManager = auto_free(MonsterManager.new())
	manager._grid = GGrid
	var entity: MonsterEntity = auto_free(MonsterEntity.new())
	entity.entity_id = 7
	entity.resource = MonsterResource.new()
	entity.lifecycle_state = MonsterEntity.State.ACTIVE
	entity.scaled_speed = 1.0
	for x: int in 9:
		entity.current_path.append(Vector2i(x, 0))
	entity.path_step_index = 6
	entity.path_anchor = GGrid.cell_to_world(Vector2i(5, 0))
	manager._entity_lookup[7] = entity
	manager.active_monsters.append(entity)
	var spat: Array[bool] = []
	var note: Callable = func(_id: int, _tower: int, landed: bool) -> void: spat.append(landed)
	GEventBus.monster_spat.connect(note)
	assert_bool(manager.swallow(7, 9, 1.0, 3.0)).is_true()
	assert_bool(manager.swallow(7, 9, 1.0, 3.0)).is_false()
	assert_bool(manager.is_monster_targetable(7)).is_false()
	assert_float(manager._effective_speed(entity)).is_equal(0.0)
	manager._pass2c_archetype_behaviours(0.55)
	assert_array(spat).is_empty()
	manager._pass2c_archetype_behaviours(0.1)
	assert_array(spat).is_equal([false])
	manager._pass2c_archetype_behaviours(0.5)
	GEventBus.monster_spat.disconnect(note)
	assert_array(spat).is_equal([false, true])
	assert_bool(manager.is_monster_targetable(7)).is_true()
	assert_float(manager._effective_speed(entity)).is_greater(0.0)
	assert_vector(entity.path_anchor).is_equal_approx(GGrid.cell_to_world(Vector2i(2, 0)), Vector2.ONE)
	entity.resource.tier = 2
	assert_bool(manager.swallow(7, 9, 1.0, 3.0)).is_false()


func test_nest_saves_up_eggs_between_waves_and_empties_on_a_monster() -> void:
	var state: TowerMissionState = _state(NEST)
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	_monster(1, 1.0, {"hp": 10000.0})
	_monster(2, 0.5, {"is_flying": true})
	_hunt(2.6)
	assert_int(state.eggs).is_equal(2)  # 0.8 a second
	_hunt(20.0)
	assert_int(state.eggs).is_equal(6)
	assert_array(_ts._hatchlings).is_empty()
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	_hunt(2.0)
	assert_int(state.shots_fired).is_greater_equal(6)
	await get_tree().process_frame
	assert_array(_hits.keys()).is_equal([1])
	assert_float(_hits[1]).is_equal_approx(18.0 * 1.6, 0.01)


func test_hatchlings_spread_out_once_the_first_monster_is_spoken_for() -> void:
	var state: TowerMissionState = _state(NEST)
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	state.eggs = 4
	_monster(3, 1.5, {"hp": 50.0})  # furthest on: two bites of 28.8 are enough
	_monster(1, 1.4, {"hp": 1000.0})
	_hunt(0.55)
	var prey: Array[int] = []
	for hatchling: TowerHatchling in _ts._hatchlings:
		prey.append(hatchling.target_id)
	assert_array(prey).is_equal([3, 3, 1, 1])


func test_hatchlings_run_home_and_are_eggs_again_after_the_wave() -> void:
	var state: TowerMissionState = _state(NEST)
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	state.eggs = 3
	_monster(1, 1.9, {"hp": 10000.0})
	_hunt(0.4)
	assert_int(_ts._hatchlings.size()).is_equal(3)
	assert_int(state.eggs).is_equal(0)
	var first: TowerHatchling = _ts._hatchlings[0]
	_ts._monster_cache.clear()
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	_hunt(0.6)
	assert_bool(first.gone).is_true()
	assert_array(_ts._hatchlings).is_empty()
	assert_int(state.eggs).is_greater_equal(3)
	assert_dict(_hits).is_empty()
	_ts._hatchlings.append(TowerHatchling.new(9, ORIGIN))
	_ts.placed_towers.clear()
	_hunt(0.1)
	assert_array(_ts._hatchlings).is_empty()


func test_duskbinder_ties_its_target_to_the_nearest_monsters() -> void:
	var state: TowerMissionState = _state(BINDER)
	var bonds: Array = []
	_ts.shadow_bind_sink = func(ids: Array[int], tower: int, share: float, seconds: float) -> bool:
		bonds.append([ids, tower, share, seconds])
		return true
	for id: int in [1, 2, 3, 4, 5]:
		_monster(id, 0.2 * id)
	_monster(6, -0.9, {"path_step_index": 0})
	_ts._try_attack(state)
	assert_array(bonds).is_equal([[[5, 4, 3, 2], 9, 0.2, 4.0]])
	TowerSpecialization.apply(state, &"long_shadows")
	TowerSpecialization.apply(state, &"deep_dusk")
	_ts._try_attack(state)
	assert_array(bonds[1][0]).is_equal([5, 4, 3, 2, 1])  # the sixth is too far from the target
	assert_float(bonds[1][2]).is_equal_approx(0.3, 0.001)
	_ts._on_shadow_echoed(9, 4, 7.0)
	assert_float(state.damage_dealt).is_equal_approx(2.0 * 14.0 * 1.6 + 7.0, 0.01)


## A manager with `count` ground monsters of 100 health, ids from 1.
func _pack(count: int) -> MonsterManager:
	var manager: MonsterManager = auto_free(MonsterManager.new())
	for id: int in range(1, count + 1):
		var entity: MonsterEntity = auto_free(MonsterEntity.new())
		entity.entity_id = id
		entity.resource = MonsterResource.new()
		entity.lifecycle_state = MonsterEntity.State.ACTIVE
		entity.scaled_hp = 100.0
		entity.current_hp = 100.0
		manager._entity_lookup[id] = entity
		manager.active_monsters.append(entity)
	return manager


func _strike(manager: MonsterManager, id: int, amount: int, tower: int = 5) -> void:
	var hit := MonsterDamageTaken.new()
	hit.entity_id = id
	hit.amount = amount
	hit.source_type = 0
	hit.source_tower_id = tower
	manager._pending_damage.append(hit)
	manager._pass1_damage()


func _hp(manager: MonsterManager, id: int) -> float:
	return (manager._entity_lookup[id] as MonsterEntity).current_hp


func test_tied_monsters_lose_a_share_of_every_hit_and_echoes_stop_there() -> void:
	var manager: MonsterManager = _pack(4)
	assert_bool(manager.bind_shadows([1], 9, 0.2, 4.0)).is_false()
	assert_bool(manager.bind_shadows([1, 2, 3], 9, 0.2, 4.0)).is_true()
	_strike(manager, 1, 50)
	assert_array([_hp(manager, 1), _hp(manager, 2), _hp(manager, 3), _hp(manager, 4)]).is_equal([50.0, 90.0, 90.0, 100.0])
	# Only what the hit really cost is passed on, and the kill of the echo is the binder's.
	(manager._entity_lookup[2] as MonsterEntity).current_hp = 5.0
	_strike(manager, 1, 500)
	assert_float(_hp(manager, 3)).is_equal(80.0)
	assert_int(manager._pending_deaths.size()).is_equal(2)
	assert_int(manager._pending_deaths[0].killer_tower_id).is_equal(5)
	assert_int(manager._pending_deaths[1].killer_tower_id).is_equal(9)
	# One left: the bond is over.
	var bond: ShadowBond = (manager._entity_lookup[3] as MonsterEntity).bond
	manager._tick_bonds(0.1)
	assert_bool(bond.broken).is_true()
	assert_object((manager._entity_lookup[3] as MonsterEntity).bond).is_null()


func test_bond_runs_out_is_renewed_and_gives_way_to_a_newer_one() -> void:
	var manager: MonsterManager = _pack(4)
	manager.bind_shadows([1, 2], 9, 0.2, 1.0)
	var bond: ShadowBond = manager._bonds[0]
	manager._tick_bonds(0.9)
	manager.bind_shadows([2, 1], 9, 0.2, 1.0)
	manager._tick_bonds(0.9)
	assert_bool(bond.broken).is_false()
	assert_int(manager._bonds.size()).is_equal(1)
	manager.bind_shadows([2, 3, 4], 8, 0.2, 1.0)
	_strike(manager, 1, 10)
	assert_float(_hp(manager, 2)).is_equal(100.0)
	manager._tick_bonds(0.5)
	assert_bool(bond.broken).is_true()
	manager._tick_bonds(0.6)
	assert_array(manager._bonds).is_empty()
	_strike(manager, 2, 10)
	assert_float(_hp(manager, 3)).is_equal(100.0)


func test_nest_shows_as_many_eggs_as_it_holds() -> void:
	var model: TowerModel3D = auto_free(TowerModel3D.new())
	add_child(model)
	model.build(&"stonemound", &"broodnest", 2, 1.0, 1)
	model.show_parts("Egg", 3)
	var shown: int = 0
	for egg: int in 10:
		shown += int((model.find_child("Egg%d" % egg, true, false) as Node3D).visible)
	assert_int(shown).is_equal(3)


func test_wall_tower_strikes_what_is_pressed_and_rests_once_it_is_down() -> void:
	var state: TowerMissionState = _state(WALL)
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	var asked: Array[int] = []
	var wall := RoadWall.new(9, ORIGIN, Vector2.RIGHT, 3.0)
	_ts.road_wall_sink = func(id: int, _tower: int, seconds: float) -> RoadWall:
		asked.append(id)
		assert_float(seconds).is_equal(3.0)
		return wall if id == 2 else null
	_monster(1, 0.2)
	_monster(2, 0.3)
	_monster(3, 0.4)  # furthest on, but it can't be held
	_monster(4, 0.4, {"is_flying": true})
	_ts._tick_combat(0.1)
	assert_array(asked).is_equal([3, 2])
	wall.pressed = [1, 2]
	_hunt(0.8)
	await get_tree().process_frame
	assert_array(_hits.keys()).is_equal([1, 2])
	assert_float(_hits[1]).is_equal_approx(32.0 * 1.6, 0.01)
	assert_int(wall.blows).is_equal(1)
	wall.lower()
	_hunt(3.5)
	assert_int(asked.size()).is_equal(2)
	_hunt(1.0)
	assert_int(asked.size()).is_equal(4)


func test_boss_that_smashes_the_wall_runs_onto_its_spikes() -> void:
	var state: TowerMissionState = _state(WALL)
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	_monster(1, 0.2)
	state.wall = RoadWall.new(9, ORIGIN, Vector2.RIGHT, 3.0)
	state.wall.lower(1)
	_ts._tick_combat(0.1)
	await get_tree().process_frame
	assert_float(_hits[1]).is_equal_approx(32.0 * 1.6 * TowerSystem.WALL_SMASH_SHARE, 0.01)
	assert_object(state.wall).is_null()


## A real manager with one monster of id 7 at the start of a straight ten-cell road.
func _road(tier: int = 0) -> MonsterManager:
	var manager: MonsterManager = auto_free(MonsterManager.new())
	manager._grid = GGrid
	var entity: MonsterEntity = _walker(manager, 7)
	entity.resource.tier = tier
	return manager


func _walker(manager: MonsterManager, id: int) -> MonsterEntity:
	var entity: MonsterEntity = auto_free(MonsterEntity.new())
	entity.entity_id = id
	entity.resource = MonsterResource.new()
	entity.lifecycle_state = MonsterEntity.State.ACTIVE
	for x: int in range(1, 11):
		entity.current_path.append(Vector2i(x, 0))
	entity.route_origin = GGrid.cell_to_world(Vector2i.ZERO)
	entity.path_anchor = entity.route_origin
	entity.scaled_speed = 2.0
	entity.scaled_hp = 100.0
	entity.current_hp = 100.0
	manager._entity_lookup[id] = entity
	manager.active_monsters.append(entity)
	return entity


func _walk(manager: MonsterManager, seconds: float) -> void:
	for i: int in roundi(seconds * 60.0):
		manager._pass3_movement(1.0 / 60.0)


func test_wall_holds_a_monster_until_its_time_is_up_and_only_once() -> void:
	var manager: MonsterManager = _road()
	var entity: MonsterEntity = manager._entity_lookup[7]
	var wall: RoadWall = manager.raise_wall(7, 9, 3.0)
	assert_vector(wall.at).is_equal_approx(entity.path_anchor + Vector2(MonsterManager.WALL_AHEAD_PX, 0.0), Vector2.ONE)
	_walk(manager, 2.0)
	assert_array(wall.pressed).is_equal([7])
	var held_at: float = wall.at.x - entity.path_anchor.x
	assert_float(held_at).is_between(RoadWall.STANDOFF_PX, GGrid.cell_to_world(Vector2i(1, 0)).x - GGrid.cell_to_world(Vector2i.ZERO).x)
	_walk(manager, 1.1)
	assert_bool(wall.down).is_true()
	assert_float(entity.path_anchor.x).is_greater(wall.at.x - held_at)
	# What it has already been held counts: a second wall can hold it for the rest only.
	var held: float = entity.walled_seconds
	assert_float(held).is_greater(2.0)
	var second: RoadWall = manager.raise_wall(7, 9, 3.0)
	_walk(manager, 2.0)
	assert_bool(second.down).is_false()
	assert_float(entity.path_anchor.x).is_greater(second.at.x)
	assert_object(manager.raise_wall(7, 9, 3.0)).is_null()


func test_wall_lets_flyers_over_and_a_boss_smashes_it() -> void:
	var manager: MonsterManager = _road()
	var wall: RoadWall = manager.raise_wall(7, 9, 3.0)
	var moth: MonsterEntity = _walker(manager, 8)
	moth.resource.movement_type = "flying"
	assert_bool(moth.resource.is_flying()).is_true()
	assert_object(manager.raise_wall(8, 9, 3.0)).is_null()
	_walk(manager, 1.0)
	assert_float(moth.path_anchor.x).is_greater(wall.at.x)
	assert_bool(wall.down).is_false()
	var boss: MonsterEntity = _walker(manager, 9)
	boss.resource.tier = 2
	assert_object(manager.raise_wall(9, 9, 3.0)).is_not_null()
	_walk(manager, 1.0)
	assert_bool(wall.smashed).is_true()
	assert_int(wall.smashed_by).is_equal(9)
	assert_float(boss.path_anchor.x).is_greater(wall.at.x)


func test_wall_only_blocks_the_road_it_stands_on() -> void:
	var wall := RoadWall.new(9, Vector2(400.0, 200.0), Vector2.RIGHT, 3.0)
	assert_float(wall.gap_before(Vector2(340.0, 200.0), Vector2.RIGHT)).is_equal(60.0)
	assert_float(wall.gap_before(Vector2(460.0, 200.0), Vector2.LEFT)).is_equal(60.0)
	assert_float(wall.gap_before(Vector2(460.0, 200.0), Vector2.RIGHT)).is_equal(-1.0)
	assert_float(wall.gap_before(Vector2(340.0, 280.0), Vector2.RIGHT)).is_equal(-1.0)
	assert_float(wall.gap_before(Vector2(396.0, 200.0), Vector2.RIGHT)).is_equal(-1.0)


## Monster `id` falls where it stands, killed by nobody in particular.
func _fell(id: int) -> void:
	var event := MonsterDiedEvent.new()
	event.entity_id = id
	event.kill_source = &"hero"
	event.world_position = _positions[id]
	_ts._on_monster_died(event)


func test_infected_monster_leaves_a_toadstool_that_bursts_and_infects() -> void:
	var state: TowerMissionState = _state(CAP)
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	_monster(1, 0.5)
	_monster(2, 1.9)
	_fell(2)
	assert_array(_ts._toadstools).is_empty()  # it never had spores on it
	_ts.on_projectile_arrived(9, 1, Vector2i.ZERO, {"damage": 5.0, "is_siege": false, "effect_type": "",
			"effect_value": 0.0, "effect_duration": 0.0, "armor_penetration": 0.0, "is_crit": false, "aoe_radius_cells": 0})
	_fell(1)
	var spot: Vector2 = _positions[1]
	assert_int(_ts._toadstools.size()).is_equal(1)
	var toadstool: Toadstool = _ts._toadstools[0]
	_hunt(1.0)
	assert_bool(toadstool.gone).is_false()
	await get_tree().process_frame
	_hits.clear()
	for id: int in [3, 4, 5, 6]:
		_monster(id, 0.5)
	(_ts._monster_cache[6] as Dictionary)["is_flying"] = true
	_positions[3] = spot + Vector2(Toadstool.TRIGGER_PX + 40.0, 0.0)
	_positions[4] = spot + Vector2(0.0, TowerSystem.TOADSTOOL_BURST_PX - 2.0)
	_positions[5] = spot + Vector2(0.0, TowerSystem.TOADSTOOL_BURST_PX + 2.0)
	_hunt(0.1)
	assert_bool(toadstool.gone).is_false()  # only the flyer is on it
	_positions[3] = spot + Vector2(Toadstool.TRIGGER_PX - 2.0, 0.0)
	_hunt(0.1)
	assert_bool(toadstool.burst).is_true()
	await get_tree().process_frame
	assert_array(_hits.keys()).contains_exactly_in_any_order([3, 4, 6])
	assert_float(_hits[3]).is_equal_approx(18.0 * 1.6 * 1.25, 0.01)
	_fell(4)
	_fell(5)
	assert_int(_ts._toadstools.size()).is_equal(1)
	assert_vector(_ts._toadstools[0].at).is_equal(_positions[4])
	TowerSpecialization.apply(state, &"swollen_caps")
	assert_float(state.weapon.spore_burst).is_equal_approx(2.0, 0.001)


func test_toadstools_are_capped_and_wither_with_their_tower() -> void:
	_state(CAP)
	for id: int in range(1, TowerSystem.TOADSTOOL_CAP + 2):
		_monster(id, 0.1 * id)
		_ts._spored[id] = 9
	var first: Toadstool = null
	for id: int in range(1, TowerSystem.TOADSTOOL_CAP + 2):
		_fell(id)
		first = _ts._toadstools[0] if first == null else first
	assert_int(_ts._toadstools.size()).is_equal(TowerSystem.TOADSTOOL_CAP)
	assert_bool(first.gone).is_true()
	assert_bool(first.burst).is_false()
	_ts.placed_towers.clear()
	_hunt(0.1)
	assert_array(_ts._toadstools).is_empty()


## Fires once and returns what `id` lost to it.
func _burn(state: TowerMissionState, id: int) -> float:
	_hits.erase(id)
	_ts._try_attack(state)
	await get_tree().process_frame
	return _hits.get(id, 0.0)


func test_prism_ray_heats_up_on_one_monster_and_starts_cold_on_the_next() -> void:
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	var state: TowerMissionState = _state(HORN)
	var plain: float = 8.0 * 1.6
	_monster(1, 0.5)
	assert_float(await _burn(state, 1)).is_equal_approx(plain, 0.01)
	assert_float(await _burn(state, 1)).is_equal_approx(plain * 1.25, 0.01)
	_monster(2, 0.5)  # further along the road, but the ray stays where it is
	assert_float(await _burn(state, 1)).is_equal_approx(plain * 1.5, 0.01)
	for i: int in 10:
		_ts._try_attack(state)
	assert_float(await _burn(state, 1)).is_equal_approx(plain * 3.0, 0.01)
	_ts._monster_cache.erase(1)
	_ts._tick_rays()
	assert_float(await _burn(state, 2)).is_equal_approx(plain, 0.01)


func test_afterglow_keeps_heat_once_and_a_new_aim_or_a_new_wave_lets_go() -> void:
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	var state: TowerMissionState = _state(HORN)
	TowerSpecialization.apply(state, &"afterglow")
	_monster(1, 0.5)
	for i: int in 9:
		_ts._try_attack(state)
	var ray: PrismRay = _ts._rays[9]
	assert_float(ray.glow()).is_equal(1.0)
	_ts._monster_cache.erase(1)
	for i: int in 5:
		_ts._tick_rays()
	assert_float(ray.heat).is_equal_approx(1.2, 0.001)
	assert_int(ray.target_id).is_equal(-1)
	_monster(3, 0.3)
	_monster(4, 0.6)
	_ts._try_attack(state)
	assert_int(ray.target_id).is_equal(4)
	_ts.set_targeting_mode(9, "CLOSEST_TO_TOWER")
	assert_int(_ts._find_target(state)).is_equal(3)
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	_ts._tick_rays()
	assert_float(ray.heat).is_equal(0.0)
	_ts.placed_towers.erase(9)
	_ts._tick_rays()
	assert_bool(ray.gone).is_true()
	assert_dict(_ts._rays).is_empty()


## Runs the rifts until every blade is down.
func _fall_through() -> void:
	_ts._tick_rifts(RiftStrike.FALL_SECONDS * 0.6)
	_ts._tick_rifts(RiftStrike.FALL_SECONDS * 0.6)
	await get_tree().process_frame


func test_rift_reaches_the_whole_map_and_hits_harder_from_afar() -> void:
	var state: TowerMissionState = _state(OBELISK)
	var plain: float = 14.0 * 1.6
	_monster(1, 0.0)
	_positions[1] = ORIGIN + Vector2(5.0 * WorldRange.CELL_PX, 0.0)
	_ts._try_attack(state)
	assert_dict(_hits).is_empty()  # the blade is still falling
	await _fall_through()
	assert_float(_hits[1]).is_equal_approx(plain * 1.5, 0.01)
	_positions[1] = ORIGIN + Vector2(0.0, 30.0 * WorldRange.CELL_PX)
	_ts._try_attack(state)
	await _fall_through()
	assert_float(_hits[1]).is_equal_approx(plain * 2.0, 0.01)
	assert_int(state.shots_fired).is_equal(2)
	assert_float(state.damage_dealt).is_equal_approx(plain * 3.5, 0.01)


func test_blade_takes_the_next_monster_when_its_own_falls_and_goes_with_its_tower() -> void:
	var state: TowerMissionState = _state(OBELISK)
	for id: int in [1, 2, 3]:
		_monster(id, 0.0)
	_positions[3] = ORIGIN + Vector2(700.0, 0.0)
	_positions[2] = _positions[3] + Vector2(40.0, 0.0)
	_ts._try_attack(state)
	_ts._monster_cache.erase(3)
	await _fall_through()
	assert_array(_hits.keys()).is_equal([2])
	TowerSpecialization.apply(state, &"twin_rifts")
	_hits.clear()
	_ts._try_attack(state)
	assert_int(_ts._rift_strikes.size()).is_equal(2)
	await _fall_through()
	assert_array(_hits.keys()).contains_exactly_in_any_order([1, 2])
	_hits.clear()
	_ts._try_attack(state)
	_ts.placed_towers.erase(9)
	await _fall_through()
	assert_dict(_hits).is_empty()
	assert_array(_ts._rift_strikes).is_empty()


func test_ray_grows_wide_and_lights_the_horn_and_the_blade_falls_in_time() -> void:
	var ray := PrismRay.new(9)
	ray.cap = 2.0
	var beam: PrismRayVisual = auto_free(PrismRayVisual.new())
	beam.setup(ray, Vector2.ZERO, func(_id: int) -> Vector2: return Vector2(100.0, 0.0))
	assert_int(beam.lit_parts()).is_equal(0)
	assert_float(beam.width()).is_equal(PrismRayVisual.THIN_PX)
	ray.heat = 2.0
	assert_int(beam.lit_parts()).is_equal(PrismRayVisual.GLOW_PARTS)
	assert_float(beam.width()).is_equal(PrismRayVisual.BROAD_PX)
	var model: TowerModel3D = auto_free(TowerModel3D.new())
	add_child(model)
	model.build(&"stonemound", &"prismhorn", 2, 1.0, 1)
	var last: Node3D = model.find_child("Glow%d" % (PrismRayVisual.GLOW_PARTS - 1), true, false) as Node3D
	assert_bool(last.visible).is_false()
	model.show_parts("Glow", PrismRayVisual.GLOW_PARTS)
	assert_bool(last.visible).is_true()
	var strike := RiftStrike.new(9, 1, Vector2.ZERO, false)
	var blade: RiftStrikeVisual = auto_free(RiftStrikeVisual.new())
	blade.setup(strike, Callable())
	assert_float(blade.fallen()).is_equal(0.0)
	strike.age = RiftStrike.FALL_SECONDS
	assert_float(blade.fallen()).is_equal_approx(1.0, 0.001)

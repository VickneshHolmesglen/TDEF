## Towers that bosses give up when first beaten, and the two rules only they
## have: the finishing blow and the quake (boss-blueprints spec 2026-12-27).
extends GdUnitTestSuite

const WARLORD: StringName = &"goblin_warlord_boss"
const AXE: StringName = &"headsmans_axe"
const MAUL: StringName = &"ogres_maul"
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
	assert_int(held.size()).is_greater_equal(2)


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

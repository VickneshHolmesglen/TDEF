## Anti-air (backlog 2026-12-15): a "flying" key in
## FoundationComponent.bonus_damage_vs_tags pays a bonus against every flyer
## (stacking with the archetype tag's bonus), and such towers pick flyers
## first in every targeting mode. Lobbed (BALLISTIC) weapons still can't hit
## flyers. The Skyhook Ballista ships as the first anti-air tower.
extends GdUnitTestSuite

## Tower centre (not ZERO: ZERO falls back to the grid, absent here).
const ORIGIN: Vector2 = Vector2(1000.0, 1000.0)
const SKYHOOK_PATH: String = "res://assets/data/towers/blueprints/blueprint_skyhook_ballista.tres"

var _ts: TowerSystem
var _positions: Dictionary = {}


func before_test() -> void:
	_ts = TowerSystem.new()  # never enters the tree: no autoload wiring needed
	_positions = {}
	_ts.monster_position_source = func(id: int) -> Vector2:
		return _positions.get(id, Vector2.INF)


func after_test() -> void:
	_ts.free()


func _state(flying_mult: float, projectile: String = "HOMING") -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = 9
	state.foundation = FoundationComponent.new()
	if flying_mult != 1.0:
		state.foundation.bonus_damage_vs_tags = {&"flying": flying_mult}
	state.weapon = WeaponComponent.new()
	state.weapon.projectile_type = projectile
	state.focus = FocusComponent.new()
	state.focus.attack_range_cells = 6
	state.world_position = ORIGIN
	return state


func _monster(id: int, live: Vector2, flying: bool) -> void:
	_ts._monster_cache[id] = {"cell": Vector2i.ZERO, "hp": 10.0, "is_armored": false,
			"path_step_index": 0, "is_flying": flying, "archetype_tag": &""}
	_positions[id] = live


func test_anti_air_flying_key_multiplies_damage_only_against_flyers() -> void:
	var foundation := FoundationComponent.new()
	foundation.bonus_damage_vs_tags = {&"flying": 3.0}
	assert_float(_ts._resolve_vs_tag_multiplier(foundation, {"is_flying": true})).is_equal_approx(3.0, 0.0001)
	assert_float(_ts._resolve_vs_tag_multiplier(foundation, {"is_flying": false})).is_equal_approx(1.0, 0.0001)


func test_anti_air_flying_bonus_stacks_with_archetype_tag_bonus() -> void:
	var foundation := FoundationComponent.new()
	foundation.bonus_damage_vs_tags = {&"flying": 2.0, &"swarm": 1.5}
	var entry: Dictionary = {"is_flying": true, "archetype_tag": &"swarm"}
	assert_float(_ts._resolve_vs_tag_multiplier(foundation, entry)).is_equal_approx(3.0, 0.0001)


func test_anti_air_tower_picks_flyers_first_when_any_is_in_range() -> void:
	var state: TowerMissionState = _state(3.0)
	_monster(1, ORIGIN + Vector2(100.0, 0.0), false)
	_monster(2, ORIGIN + Vector2(300.0, 0.0), true)
	assert_array(_ts._candidates_in_range(state)).contains_exactly([2])


func test_anti_air_tower_falls_back_to_ground_with_no_flyer_in_range() -> void:
	var state: TowerMissionState = _state(3.0)
	_monster(1, ORIGIN + Vector2(100.0, 0.0), false)
	_monster(2, ORIGIN + Vector2(2000.0, 0.0), true)  # out of reach
	assert_array(_ts._candidates_in_range(state)).contains_exactly([1])


func test_anti_air_ordinary_tower_keeps_every_candidate() -> void:
	var state: TowerMissionState = _state(1.0)
	_monster(1, ORIGIN + Vector2(100.0, 0.0), false)
	_monster(2, ORIGIN + Vector2(300.0, 0.0), true)
	assert_array(_ts._candidates_in_range(state)).contains_exactly_in_any_order([1, 2])
	assert_bool(TowerSystem.prefers_flyers(state.foundation)).is_false()
	assert_bool(TowerSystem.prefers_flyers(null)).is_false()


func test_anti_air_lobbed_weapon_still_cannot_hit_flyers() -> void:
	var state: TowerMissionState = _state(3.0, "BALLISTIC")
	_monster(1, ORIGIN + Vector2(100.0, 0.0), false)
	_monster(2, ORIGIN + Vector2(300.0, 0.0), true)
	assert_array(_ts._candidates_in_range(state)).contains_exactly([1])


func test_anti_air_skyhook_ballista_ships_as_homing_flyer_hunter() -> void:
	var data: TowerBlueprintData = load(SKYHOOK_PATH) as TowerBlueprintData
	assert_object(data).is_not_null()
	assert_str(String(data.tower_id)).is_equal("skyhook_ballista")
	assert_str(data.weapon.projectile_type).is_equal("HOMING")
	assert_bool(data.foundation.validate()).is_true()
	assert_bool(data.weapon.validate()).is_true()
	assert_bool(TowerSystem.prefers_flyers(data.foundation)).is_true()
	assert_float(_ts._resolve_vs_tag_multiplier(data.foundation, {"is_flying": true})).is_equal_approx(3.0, 0.0001)
	assert_str(String(TowerInstance.resolve_shape_for_component(String(data.foundation.component_id), data.foundation.archetype))).is_equal("round")
	assert_str(String(AttackStyle.resolve(data.foundation.archetype, data.foundation.tier, data.weapon.component_id))).is_equal(String(AttackStyle.ARROW))

## Siege towers (backlog 2026-12-14): Focus.min_range_cells is a blind zone.
## Monsters inside it are never targeted; the stats card shows "3-7 cells";
## the placement overlay draws the zone; the Stonehurler Trebuchet ships with it.
extends GdUnitTestSuite

## Tower centre (not ZERO: ZERO falls back to the grid, absent here).
const ORIGIN: Vector2 = Vector2(1000.0, 1000.0)
const TREBUCHET_PATH: String = "res://assets/data/towers/blueprints/blueprint_stonehurler_trebuchet.tres"

var _ts: TowerSystem
var _positions: Dictionary = {}


func before_test() -> void:
	_ts = TowerSystem.new()  # never enters the tree: no autoload wiring needed
	_positions = {}
	_ts.monster_position_source = func(id: int) -> Vector2:
		return _positions.get(id, Vector2.INF)


func after_test() -> void:
	_ts.free()


func _state(min_range: int, attack_range: int = 7) -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = 9
	state.weapon = WeaponComponent.new()
	state.weapon.projectile_type = "HOMING"
	state.focus = FocusComponent.new()
	state.focus.attack_range_cells = attack_range
	state.focus.min_range_cells = min_range
	state.world_position = ORIGIN
	return state


func _monster(id: int, live: Vector2) -> void:
	_ts._monster_cache[id] = {"cell": Vector2i.ZERO, "hp": 10.0, "is_armored": false, "path_step_index": 0}
	_positions[id] = live


func test_siege_min_range_monster_in_blind_zone_is_not_a_candidate() -> void:
	# Arrange: blind zone 3 cells (radius ~253 px), reach 7 cells (~542 px).
	var state: TowerMissionState = _state(3)
	_monster(1, ORIGIN + Vector2(100.0, 0.0))   # inside the blind zone
	_monster(2, ORIGIN + Vector2(400.0, 0.0))   # in the ring
	_monster(3, ORIGIN + Vector2(700.0, 0.0))   # beyond reach
	# Act
	var candidates: Array[int] = _ts._candidates_in_range(state)
	# Assert
	assert_array(candidates).contains_exactly([2])


func test_siege_min_range_zero_keeps_close_monsters_targetable() -> void:
	var state: TowerMissionState = _state(0)
	_monster(1, ORIGIN + Vector2(10.0, 0.0))
	assert_array(_ts._candidates_in_range(state)).contains_exactly([1])


func test_siege_min_range_tower_finds_no_target_when_all_are_too_close() -> void:
	var state: TowerMissionState = _state(3)
	_monster(1, ORIGIN + Vector2(50.0, 50.0))
	_monster(2, ORIGIN + Vector2(-120.0, 80.0))
	assert_int(_ts._find_target(state)).is_equal(-1)


func test_siege_min_range_validate_rejects_blind_zone_not_below_range() -> void:
	var focus := FocusComponent.new()
	focus.attack_range_cells = 4
	focus.min_range_cells = 3
	assert_bool(focus.validate()).is_true()
	focus.min_range_cells = 4
	assert_bool(focus.validate()).is_false()


func test_siege_min_range_range_text_shows_band() -> void:
	var focus := FocusComponent.new()
	focus.attack_range_cells = 7
	focus.min_range_cells = 3
	assert_str(PlanningCluster.range_text(focus)).is_equal("3-7 cells")
	focus.min_range_cells = 0
	assert_str(PlanningCluster.range_text(focus)).is_equal("7 cells")


func test_siege_min_range_trebuchet_blueprint_ships_valid() -> void:
	var data: TowerBlueprintData = load(TREBUCHET_PATH) as TowerBlueprintData
	assert_object(data).is_not_null()
	assert_str(String(data.tower_id)).is_equal("stonehurler_trebuchet")
	assert_int(data.focus.min_range_cells).is_equal(3)
	assert_int(data.focus.attack_range_cells).is_equal(7)
	assert_int(data.weapon.aoe_radius_cells).is_equal(2)
	assert_str(data.weapon.projectile_type).is_equal("BALLISTIC")
	assert_bool(data.focus.validate()).is_true()
	# Lobbed: siege look and the hexplank siege silhouette.
	assert_str(String(AttackStyle.resolve(data.foundation.archetype, data.foundation.tier,
			data.weapon.component_id))).is_equal(String(AttackStyle.SIEGE))
	assert_str(String(TowerInstance.resolve_shape_for_component(data.foundation.component_id,
			data.foundation.archetype))).is_equal("hexplank")


func test_siege_min_range_min_reach_cells_reads_blueprint() -> void:
	var data: TowerBlueprintData = load(TREBUCHET_PATH) as TowerBlueprintData
	_ts._tower_table[&"stonehurler_trebuchet"] = data
	assert_int(_ts.min_reach_cells(&"stonehurler_trebuchet")).is_equal(3)
	assert_int(_ts.min_reach_cells(&"nope")).is_equal(0)


func test_siege_min_range_overlay_keeps_blind_radius_and_clears_it() -> void:
	var overlay: PlacementRangeOverlay = auto_free(PlacementRangeOverlay.new())
	overlay.show_rings(Vector2(96.0, 96.0), 540.0, false, true, [], 250.0)
	assert_float(overlay._ghost_min_radius).is_equal(250.0)
	assert_bool(overlay.visible).is_true()
	overlay.show_rings(Vector2(96.0, 96.0), 250.0, false, true, [])
	assert_float(overlay._ghost_min_radius).is_equal(0.0)

extends GdUnitTestSuite

## Player-set tower targeting (auto-improve 2026-12-07): the First / Last /
## Strongest / Weakest / Closest cycle, the two new finders, and that a mode
## change stays on the mission copy of the Focus, never the blueprint.

const Combat = preload("res://tests/unit/tower/tower_combat_test.gd")

const BLUEPRINT_ID: StringName = &"targeting_test_tower"

var _ts: TowerSystem
var _data: TowerBlueprintData
var _tower_id: int = -1


func before_test() -> void:
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)
	_ts = TowerSystem.new()
	_ts._grid = Combat._StubGrid.new()
	_ts._pathfinding = Combat._StubPath.new()
	_data = _make_data("CLOSEST_TO_GOAL")
	_tower_id = _place(_data)


func after_test() -> void:
	_ts.free()
	_ts = null
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)


func _make_data(mode: String) -> TowerBlueprintData:
	var d := TowerBlueprintData.new()
	d.tower_id = BLUEPRINT_ID
	d.placement_cost = 10
	d.foundation = FoundationComponent.new()
	d.foundation.footprint = Vector2i(1, 1)
	d.weapon = WeaponComponent.new()
	d.weapon.projectile_type = "BEAM"
	d.focus = FocusComponent.new()
	d.focus.attack_range_cells = 10
	d.focus.cone_half_angle = 180.0
	d.focus.targeting_mode = mode
	d.power = PowerComponent.new()
	return d


func _place(data: TowerBlueprintData) -> int:
	_ts._tower_table[data.tower_id] = data
	GEventBus.resources_changed.emit(9999, &"test_setup")
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	_ts.place_tower(data.tower_id, Vector2i(0, 0))
	return _ts.placed_towers.keys()[0] as int


func _state() -> TowerMissionState:
	return _ts.placed_towers[_tower_id] as TowerMissionState


## Three monsters: 10 far along the path, near the tower, tough;
## 20 least far along, far from the tower; 30 in between, weakest.
func _seed_monsters() -> void:
	_ts._monster_cache[10] = {"cell": Vector2i(1, 1), "hp": 900.0, "is_armored": false, "path_step_index": 30}
	_ts._monster_cache[20] = {"cell": Vector2i(6, 6), "hp": 400.0, "is_armored": false, "path_step_index": 5}
	_ts._monster_cache[30] = {"cell": Vector2i(4, 4), "hp": 50.0, "is_armored": false, "path_step_index": 12}


func test_targeting_each_player_mode_picks_its_monster() -> void:
	_seed_monsters()
	var expected: Dictionary = {
		"CLOSEST_TO_GOAL": 10, "FURTHEST_FROM_GOAL": 20, "HIGHEST_HP": 10,
		"LOWEST_HP": 30, "CLOSEST_TO_TOWER": 10}
	for mode: String in expected:
		assert_bool(_ts.set_targeting_mode(_tower_id, mode)).is_true()
		assert_int(_ts._find_target(_state())).override_failure_message(mode).is_equal(expected[mode] as int)


func test_targeting_closest_differs_from_first_when_leader_is_far() -> void:
	_ts._monster_cache[10] = {"cell": Vector2i(8, 0), "hp": 100.0, "is_armored": false, "path_step_index": 40}
	_ts._monster_cache[20] = {"cell": Vector2i(1, 0), "hp": 100.0, "is_armored": false, "path_step_index": 3}
	_ts.set_targeting_mode(_tower_id, "CLOSEST_TO_TOWER")
	assert_int(_ts._find_target(_state())).is_equal(20)
	_ts.set_targeting_mode(_tower_id, "CLOSEST_TO_GOAL")
	assert_int(_ts._find_target(_state())).is_equal(10)


func test_targeting_cycle_walks_player_modes_and_wraps() -> void:
	var seen: Array[String] = []
	for i: int in TowerSystem.PLAYER_TARGETING_MODES.size():
		seen.append(_ts.cycle_targeting_mode(_tower_id))
	assert_array(seen).is_equal(["FURTHEST_FROM_GOAL", "HIGHEST_HP", "LOWEST_HP", "CLOSEST_TO_TOWER", "CLOSEST_TO_GOAL"])


func test_targeting_cycle_keeps_native_scatter_mode() -> void:
	_ts.free()
	_ts = TowerSystem.new()
	_ts._grid = Combat._StubGrid.new()
	_ts._pathfinding = Combat._StubPath.new()
	_tower_id = _place(_make_data("SCATTER"))
	assert_array(_ts.targeting_modes_for(_tower_id)).contains(["SCATTER"])
	# SCATTER is the last step, so the first cycle restarts at First.
	assert_str(_ts.cycle_targeting_mode(_tower_id)).is_equal("CLOSEST_TO_GOAL")
	assert_str(_ts.get_targeting_mode(_tower_id)).is_equal("CLOSEST_TO_GOAL")


func test_targeting_change_leaves_blueprint_untouched_and_emits() -> void:
	var event_spy := EventBusSpy.new()
	event_spy.watch(GEventBus.tower_targeting_mode_changed)
	_ts.set_targeting_mode(_tower_id, "HIGHEST_HP")
	assert_str(_data.focus.targeting_mode).is_equal("CLOSEST_TO_GOAL")
	var emissions: Array = event_spy.emissions.get("tower_targeting_mode_changed", []) as Array
	event_spy.disconnect_all()
	assert_int(emissions.size()).is_equal(1)
	assert_str(emissions[0][1] as String).is_equal("HIGHEST_HP")


func test_targeting_rejects_unknown_mode_and_unknown_tower() -> void:
	assert_bool(_ts.set_targeting_mode(_tower_id, "BOGUS")).is_false()
	assert_bool(_ts.set_targeting_mode(999, "HIGHEST_HP")).is_false()
	assert_str(_ts.cycle_targeting_mode(999)).is_equal("")
	assert_str(_ts.get_targeting_mode(_tower_id)).is_equal("CLOSEST_TO_GOAL")


func test_targeting_cycle_request_event_reaches_tower_system() -> void:
	# _ready() never ran on this bare node, so connect the handler like _ready() does.
	GEventBus.tower_targeting_cycle_requested.connect(_ts._on_tower_targeting_cycle_requested)
	GEventBus.tower_targeting_cycle_requested.emit(_tower_id)
	GEventBus.tower_targeting_cycle_requested.disconnect(_ts._on_tower_targeting_cycle_requested)
	assert_str(_ts.get_targeting_mode(_tower_id)).is_equal("FURTHEST_FROM_GOAL")

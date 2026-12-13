extends GdUnitTestSuite

## Build-phase undo (2026-12-14): towers placed since the last wave started
## sell back at their full price; undo_last_placement() takes back the newest
## one; after a wave the old 40 % refund applies again.

class _StubGrid extends "res://tests/helpers/free_placement_stub_grid.gd":
	func is_footprint_placeable(_top_left: Vector2i, _size: Vector2i) -> bool:
		return true

	func place_tower(_tower_id: int, _top_left: Vector2i, _size: Vector2i) -> int:
		return OK

	func remove_tower(_tower_id: int) -> void:
		pass


class _StubPath extends RefCounted:
	func would_block_all_paths(_cells: Array) -> bool:
		return false


const BLUEPRINT_ID := &"test_archer"

var _ts: TowerSystem
var _undo_events: Array = []


func _make_data(cost: int) -> TowerBlueprintData:
	var d := TowerBlueprintData.new()
	d.tower_id = BLUEPRINT_ID
	d.placement_cost = cost
	d.foundation = FoundationComponent.new()
	d.foundation.archetype = "physical"
	d.foundation.tier = 1
	d.foundation.footprint = Vector2i.ONE
	d.foundation.tier_dps_multiplier = 1.0
	d.foundation.tier_boss_dps_multiplier = 1.0
	d.foundation.hp_base = 100.0
	d.foundation.tier_multiplier = 1.0
	d.weapon = WeaponComponent.new()
	d.weapon.weapon_damage = 35.0
	d.weapon.attack_speed = 2.0
	d.focus = FocusComponent.new()
	d.focus.cone_half_angle = 180.0
	d.focus.attack_range_cells = 4
	d.power = PowerComponent.new()
	return d


func _on_undo_changed(tower_id: int, refund: int) -> void:
	_undo_events.append([tower_id, refund])


func before_test() -> void:
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)
	_ts = TowerSystem.new()
	_ts._grid = _StubGrid.new()
	_ts._pathfinding = _StubPath.new()
	_ts._tower_table[BLUEPRINT_ID] = _make_data(30)
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	GEventBus.resources_changed.emit(100, &"test_setup")
	_undo_events = []
	GEventBus.tower_undo_changed.connect(_on_undo_changed)


func after_test() -> void:
	GEventBus.tower_undo_changed.disconnect(_on_undo_changed)
	_ts.free()


func _place(cell: Vector2i) -> int:
	assert_bool(_ts.place_tower(BLUEPRINT_ID, cell)).is_true()
	return _ts._tower_id_counter


func test_tower_undo_sell_refund_full_in_build_phase_then_40_percent_after_wave() -> void:
	var id: int = _place(Vector2i(5, 5))
	assert_int(_ts.sell_refund(id)).is_equal(30)
	_ts._on_wave_started(1, 5, 1.0)
	assert_int(_ts.sell_refund(id)).is_equal(12)
	assert_int(_ts.sell_refund(9999)).is_equal(-1)


func test_tower_undo_selling_fresh_tower_returns_every_coin() -> void:
	var gold_start: int = GMissionEconomy.get_gold_balance()
	var id: int = _place(Vector2i(5, 5))
	assert_bool(_ts.sell_tower(id)).is_true()
	assert_int(GMissionEconomy.get_gold_balance()).is_equal(gold_start)


func test_tower_undo_takes_back_newest_first_for_full_price() -> void:
	var gold_start: int = GMissionEconomy.get_gold_balance()
	var first: int = _place(Vector2i(2, 2))
	var second: int = _place(Vector2i(6, 6))
	assert_int(_ts.last_undoable_tower()).is_equal(second)

	assert_bool(_ts.undo_last_placement()).is_true()
	assert_bool(_ts.placed_towers.has(second)).is_false()
	assert_bool(_ts.placed_towers.has(first)).is_true()
	assert_int(_ts.last_undoable_tower()).is_equal(first)

	assert_bool(_ts.undo_last_placement()).is_true()
	assert_int(_ts.placed_towers.size()).is_equal(0)
	assert_int(GMissionEconomy.get_gold_balance()).is_equal(gold_start)
	assert_bool(_ts.undo_last_placement()).is_false()


func test_tower_undo_includes_branch_bought_this_build_phase() -> void:
	var id: int = _place(Vector2i(5, 5))
	var state: TowerMissionState = _ts.placed_towers[id] as TowerMissionState
	state.placement_cost += 20  # what specialize_tower adds
	assert_int(_ts.sell_refund(id)).is_equal(50)


func test_tower_undo_closed_by_wave_start_and_during_wave() -> void:
	_place(Vector2i(5, 5))
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	assert_int(_ts.last_undoable_tower()).is_equal(-1)
	assert_bool(_ts.undo_last_placement()).is_false()
	_ts._on_wave_started(1, 5, 1.0)
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	assert_int(_ts.last_undoable_tower()).is_equal(-1)
	assert_bool(_ts.undo_last_placement()).is_false()
	assert_int(_ts.placed_towers.size()).is_equal(1)


func test_tower_undo_skips_towers_already_sold() -> void:
	var first: int = _place(Vector2i(2, 2))
	var second: int = _place(Vector2i(6, 6))
	_ts.sell_tower(second)
	assert_int(_ts.last_undoable_tower()).is_equal(first)


func test_tower_undo_changed_reports_tower_and_refund() -> void:
	var id: int = _place(Vector2i(5, 5))
	assert_array(_undo_events.back()).is_equal([id, 30])
	_ts._on_wave_started(1, 5, 1.0)
	assert_array(_undo_events.back()).is_equal([-1, 0])


func _mount_cluster() -> PlanningCluster:
	var cluster: PlanningCluster = auto_free(
			load("res://src/presentation/mission_hud/planning_cluster.tscn").instantiate()) as PlanningCluster
	add_child(cluster)
	return cluster


func test_tower_undo_hud_sell_button_shows_refund() -> void:
	var cluster: PlanningCluster = _mount_cluster()
	GEventBus.tower_inspected.emit(7, "CLOSEST_TO_GOAL")
	GEventBus.tower_sell_value_shown.emit(7, 24)
	assert_bool(cluster.get_sell_button().visible).is_true()
	assert_str(cluster.get_sell_button().text).contains("24")
	# A value for another tower is ignored; a new selection drops the old value.
	GEventBus.tower_sell_value_shown.emit(8, 99)
	assert_str(cluster.get_sell_button().text).not_contains("99")
	GEventBus.tower_inspected.emit(8, "CLOSEST_TO_GOAL")
	assert_str(cluster.get_sell_button().text).not_contains("24")


func test_tower_undo_hud_button_follows_undo_state_and_requests_undo() -> void:
	var cluster: PlanningCluster = _mount_cluster()
	var undo: Button = cluster.get_undo_button()
	assert_bool(undo.visible).is_false()
	GEventBus.tower_undo_changed.emit(3, 45)
	assert_bool(undo.visible).is_true()
	assert_str(undo.text).contains("45")
	var event_spy := EventBusSpy.new()
	event_spy.watch(GEventBus.tower_undo_requested)
	undo.pressed.emit()
	assert_int((event_spy.emissions.get("tower_undo_requested", []) as Array).size()).is_equal(1)
	event_spy.disconnect_all()
	cluster.set_pre_wave_interactivity(true)
	assert_bool(undo.visible).is_false()
	cluster.set_pre_wave_interactivity(false)
	GEventBus.tower_undo_changed.emit(-1, 0)
	assert_bool(undo.visible).is_false()


func test_tower_undo_hud_removed_tower_clears_selection() -> void:
	var cluster: PlanningCluster = _mount_cluster()
	GEventBus.tower_inspected.emit(7, "CLOSEST_TO_GOAL")
	GEventBus.tower_removed.emit(7, Vector2i(5, 5), "physical", "")
	assert_bool(cluster.get_sell_button().visible).is_false()

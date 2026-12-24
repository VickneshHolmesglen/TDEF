extends GdUnitTestSuite

## Placement range preview (2026-12-14): the ghost's reach, every placed
## tower's reach, and which rings the ghost links to.


class _StubGrid extends "res://tests/helpers/free_placement_stub_grid.gd":
	func is_footprint_placeable(_top_left: Vector2i, _size: Vector2i) -> bool:
		return true

	func place_tower(_tower_id: int, _top_left: Vector2i, _size: Vector2i) -> int:
		return OK


class _StubPath extends RefCounted:
	func would_block_all_paths(_cells: Array) -> bool:
		return false


const ARCHER_ID := &"test_archer"
const DRUM_ID := &"test_drum"

var _ts: TowerSystem


func _make_data(id: StringName, aura: bool) -> TowerBlueprintData:
	var d := TowerBlueprintData.new()
	d.tower_id = id
	d.placement_cost = 10
	d.foundation = FoundationComponent.new()
	d.foundation.archetype = "physical"
	d.foundation.tier = 1
	d.foundation.footprint = Vector2i.ONE
	d.foundation.tier_dps_multiplier = 1.0
	d.foundation.tier_boss_dps_multiplier = 1.0
	d.foundation.hp_base = 100.0
	d.foundation.tier_multiplier = 1.0
	d.weapon = WeaponComponent.new()
	d.weapon.weapon_damage = 0.0 if aura else 35.0
	d.weapon.attack_speed = 1.0
	if aura:
		d.weapon.projectile_type = "AURA"
		d.weapon.aura_radius_cells = 2
	d.focus = FocusComponent.new()
	d.focus.cone_half_angle = 180.0
	d.focus.attack_range_cells = 4
	d.power = PowerComponent.new()
	return d


func before_test() -> void:
	GGrid.initialize(GridConfig.new())  # flat: an earlier suite may have left a hilly map
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)
	_ts = TowerSystem.new()
	_ts._grid = _StubGrid.new()
	_ts._pathfinding = _StubPath.new()
	_ts._tower_table[ARCHER_ID] = _make_data(ARCHER_ID, false)
	_ts._tower_table[DRUM_ID] = _make_data(DRUM_ID, true)
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	GEventBus.resources_changed.emit(100, &"test_setup")


func after_test() -> void:
	_ts.free()


func test_range_preview_reach_of_attacker_is_its_attack_range() -> void:
	assert_int(_ts.preview_reach_cells(ARCHER_ID, Vector2(96, 96))).is_equal(4)


func test_range_preview_reach_of_support_tower_is_its_aura_radius() -> void:
	assert_int(_ts.preview_reach_cells(DRUM_ID, Vector2(96, 96))).is_equal(2)


func test_range_preview_reach_of_unknown_blueprint_is_minus_one() -> void:
	assert_int(_ts.preview_reach_cells(&"nope", Vector2(96, 96))).is_equal(-1)


func test_range_preview_placed_tower_reach_matches_preview_and_lantern_buff() -> void:
	# Arrange
	assert_bool(_ts.place_tower(ARCHER_ID, Vector2i(1, 1))).is_true()
	assert_bool(_ts.place_tower(DRUM_ID, Vector2i(4, 1))).is_true()
	var archer: TowerMissionState = _ts.placed_towers[1] as TowerMissionState
	var drum: TowerMissionState = _ts.placed_towers[2] as TowerMissionState
	# Act / Assert
	assert_int(_ts.reach_cells_of(archer)).is_equal(4)
	assert_int(_ts.reach_cells_of(drum)).is_equal(2)
	archer.range_buff_cells = 1
	assert_int(_ts.reach_cells_of(archer)).is_equal(5)


func test_range_preview_attack_rings_link_only_when_circles_overlap() -> void:
	var others: Array[Dictionary] = [
		{"center": Vector2(150, 0), "radius": 60.0, "aura": false},
		{"center": Vector2(200, 0), "radius": 60.0, "aura": false},
	]
	assert_array(PlacementRangeOverlay.linked_indices(Vector2.ZERO, 100.0, false, others)).contains_exactly([0])


func test_range_preview_support_ghost_links_towers_inside_its_aura() -> void:
	var others: Array[Dictionary] = [
		{"center": Vector2(90, 0), "radius": 300.0, "aura": false},
		{"center": Vector2(130, 0), "radius": 300.0, "aura": false},
		{"center": Vector2(50, 0), "radius": 300.0, "aura": true},
	]
	assert_array(PlacementRangeOverlay.linked_indices(Vector2.ZERO, 100.0, true, others)).contains_exactly([0])


func test_range_preview_placed_aura_covering_ghost_links() -> void:
	var others: Array[Dictionary] = [
		{"center": Vector2(80, 0), "radius": 100.0, "aura": true},
		{"center": Vector2(500, 0), "radius": 100.0, "aura": true},
	]
	assert_array(PlacementRangeOverlay.linked_indices(Vector2.ZERO, 50.0, false, others)).contains_exactly([0])


func test_range_preview_overlay_show_and_clear_toggle_visibility() -> void:
	var overlay: PlacementRangeOverlay = auto_free(PlacementRangeOverlay.new())
	var others: Array[Dictionary] = [{"center": Vector2(10, 0), "radius": 50.0, "aura": false}]
	overlay.show_rings(Vector2.ZERO, 100.0, false, true, others)
	assert_bool(overlay.visible).is_true()
	overlay.clear_rings()
	assert_bool(overlay.visible).is_false()
	overlay.show_rings(Vector2.ZERO, 0.0, false, true, others)
	assert_bool(overlay.visible).is_false()

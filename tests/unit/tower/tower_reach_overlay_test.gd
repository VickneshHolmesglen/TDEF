## Reach circles of a built tower (2026-12-31): TowerSystem.reach_rings gives the same
## radii the range checks use, TowerReachOverlay shows them.
extends GdUnitTestSuite

const AT := Vector2(500.0, 500.0)
const HIT := Vector2(700.0, 500.0)

var _ts: TowerSystem


func before_test() -> void:
	_ts = TowerSystem.new()  # never enters the tree: no autoload wiring needed


func after_test() -> void:
	_ts.free()


func _tower(projectile: String, attack_range: int = 4) -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = 3
	state.weapon = WeaponComponent.new()
	state.weapon.projectile_type = projectile
	state.focus = FocusComponent.new()
	state.focus.attack_range_cells = attack_range
	state.world_position = AT
	_ts.placed_towers[3] = state
	return state


func _kinds() -> Array:
	return _ts.reach_rings(3, AT, HIT).map(func(ring: Dictionary) -> StringName: return ring["kind"])


func test_plain_tower_shows_its_attack_range_only() -> void:
	_tower("HOMING", 4)
	assert_array(_kinds()).contains_exactly([&"attack"])
	assert_float(_ts.reach_rings(3, AT, HIT)[0]["radius"]).is_equal_approx(WorldRange.radius_px(4), 0.01)


func test_range_buff_widens_the_circle() -> void:
	_tower("HOMING", 4).range_buff_cells = 2
	assert_float(_ts.reach_rings(3, AT, HIT)[0]["radius"]).is_equal_approx(WorldRange.radius_px(6), 0.01)


func test_support_tower_shows_its_aura() -> void:
	_tower("AURA").weapon.aura_radius_cells = 3
	assert_array(_kinds()).contains_exactly([&"aura"])
	assert_float(_ts.reach_rings(3, AT, HIT)[0]["radius"]).is_equal_approx(WorldRange.radius_px(3), 0.01)


func test_splash_circle_lies_where_the_shot_lands() -> void:
	_tower("BALLISTIC").weapon.aoe_radius_cells = 2
	var splash: Dictionary = _ts.reach_rings(3, AT, HIT)[-1]
	assert_str(String(splash["kind"])).is_equal("effect")
	assert_vector(splash["center"]).is_equal(HIT)
	assert_float(splash["radius"]).is_equal_approx(WorldRange.radius_px(2), 0.01)


func test_chain_bind_and_spores_count_as_effects() -> void:
	var state: TowerMissionState = _tower("HOMING")
	state.weapon.chain_count = 3
	assert_float(_ts.effect_radius_px(state)).is_equal_approx(WorldRange.radius_px(TowerSystem.CHAIN_RANGE_CELLS), 0.01)
	state.weapon.chain_count = 0
	state.weapon.bind_count = 4
	assert_float(_ts.effect_radius_px(state)).is_equal_approx(TowerSystem.BIND_REACH_PX, 0.01)
	state.weapon.bind_count = 0
	state.weapon.spore_burst = 1.0
	assert_float(_ts.effect_radius_px(state)).is_equal_approx(TowerSystem.TOADSTOOL_BURST_PX, 0.01)


func test_siege_and_detection_circles() -> void:
	var state: TowerMissionState = _tower("HOMING", 7)
	state.focus.min_range_cells = 3
	state.focus.detection_radius_cells = 2
	assert_array(_kinds()).contains_exactly([&"attack", &"detection", &"blind"])


func test_whole_map_and_unknown_towers_have_no_attack_circle() -> void:
	_tower("HOMING").focus.whole_map = true
	assert_array(_kinds()).is_empty()
	assert_array(_ts.reach_rings(99, AT, HIT)).is_empty()


func test_overlay_colours_every_kind_and_stays_see_through() -> void:
	for kind: StringName in TowerReachOverlay.COLORS:
		assert_float(TowerReachOverlay.FILL_ALPHA[kind]).is_less(0.3)
	var overlay: TowerReachOverlay = auto_free(TowerReachOverlay.new())
	overlay.show_rings(_ts.reach_rings(99, AT, HIT))
	assert_array(overlay.get_rings()).is_empty()

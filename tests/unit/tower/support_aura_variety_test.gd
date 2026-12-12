## Support aura variety (2026-12-12): besides the damage aura, Support towers
## can pulse "haste" (attack speed, War Drum) or "range_buff" (+cells of
## attack range, Seer's Lantern). Each keeps the strongest value, is capped,
## and fades AURA_BUFF_DURATION after the last pulse.
extends GdUnitTestSuite

var _ts: TowerSystem
var _positions: Dictionary = {}


func before_test() -> void:
	_ts = TowerSystem.new()  # never enters the tree: no autoload wiring needed
	_positions = {}
	_ts.monster_position_source = func(id: int) -> Vector2:
		return _positions.get(id, Vector2.INF)


func after_test() -> void:
	_ts.free()


func _state(id: int, projectile_type: String, at: Vector2, range_cells: int = 2) -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = id
	state.weapon = WeaponComponent.new()
	state.weapon.projectile_type = projectile_type
	state.weapon.attack_speed = 1.0
	state.focus = FocusComponent.new()
	state.focus.attack_range_cells = range_cells
	state.focus.cone_half_angle = 180.0
	state.world_position = at
	return state


func _support(effect: String, value: float) -> TowerMissionState:
	var support: TowerMissionState = _state(1, "AURA", Vector2(200.0, 200.0))
	support.weapon.aura_effect_type = effect
	support.weapon.aura_effect_value = value
	support.weapon.aura_radius_cells = 1  # 108 px
	return support


func test_support_aura_haste_buffs_allies_in_radius_only() -> void:
	# Arrange
	var support: TowerMissionState = _support("haste", 0.2)
	var near: TowerMissionState = _state(2, "HOMING", Vector2(300.0, 200.0))
	var far: TowerMissionState = _state(3, "HOMING", Vector2(400.0, 200.0))
	_ts.placed_towers = {1: support, 2: near, 3: far}
	# Act
	_ts._apply_aura_pulse(support)
	# Assert
	assert_float(near.haste_buff_fraction).is_equal_approx(0.2, 0.0001)
	assert_float(near.haste_buff_remaining).is_equal(TowerSystem.AURA_BUFF_DURATION)
	assert_float(far.haste_buff_fraction).is_equal(0.0)
	assert_float(near.damage_buff_fraction).is_equal(0.0)


func test_support_aura_haste_and_range_are_capped() -> void:
	# Arrange
	var drum: TowerMissionState = _support("haste", 3.0)
	var ally: TowerMissionState = _state(2, "HOMING", Vector2(250.0, 200.0))
	_ts.placed_towers = {1: drum, 2: ally}
	# Act
	_ts._apply_aura_pulse(drum)
	drum.weapon.aura_effect_type = "range_buff"
	drum.weapon.aura_effect_value = 9.0
	_ts._apply_aura_pulse(drum)
	# Assert
	assert_float(ally.haste_buff_fraction).is_equal(TowerSystem.MAX_HASTE_FRACTION)
	assert_int(ally.range_buff_cells).is_equal(TowerSystem.MAX_RANGE_BUFF_CELLS)


func test_support_aura_keeps_the_strongest_of_one_kind() -> void:
	# Arrange
	var strong: TowerMissionState = _support("haste", 0.3)
	var weak: TowerMissionState = _support("haste", 0.1)
	weak.tower_id = 4
	var ally: TowerMissionState = _state(2, "HOMING", Vector2(250.0, 200.0))
	_ts.placed_towers = {1: strong, 4: weak, 2: ally}
	# Act
	_ts._apply_aura_pulse(strong)
	_ts._apply_aura_pulse(weak)
	# Assert
	assert_float(ally.haste_buff_fraction).is_equal_approx(0.3, 0.0001)


func test_support_aura_range_buff_lets_a_tower_reach_further() -> void:
	# Arrange: range 1 = 108 px; the monster stands 150 px away (inside range 2).
	var lantern: TowerMissionState = _support("range_buff", 1.0)
	var archer: TowerMissionState = _state(2, "HOMING", Vector2(250.0, 200.0), 1)
	_ts.placed_towers = {1: lantern, 2: archer}
	_ts._monster_cache[7] = {"cell": Vector2i(5, 5), "hp": 10.0, "is_armored": false, "path_step_index": 0}
	_positions[7] = Vector2(400.0, 200.0)
	assert_array(_ts._candidates_in_range(archer)).is_empty()
	# Act
	_ts._apply_aura_pulse(lantern)
	# Assert
	assert_int(_ts.effective_range_of(archer)).is_equal(2)
	assert_array(_ts._candidates_in_range(archer)).contains_exactly([7])


func test_support_aura_haste_shortens_the_attack_interval() -> void:
	# Arrange: no monsters, so each expiry is an idle tick that re-arms the timer.
	var ally: TowerMissionState = _state(2, "HOMING", Vector2(250.0, 200.0))
	ally.haste_buff_fraction = 0.25
	ally.haste_buff_remaining = 10.0
	_ts.placed_towers = {2: ally}
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	# Act
	_ts._tick_combat(0.01)
	# Assert: 1 / (1.0 x 1.25) = 0.8 s, minus the 0.01 s tick.
	assert_float(ally.attack_timer_remaining).is_equal_approx(0.79, 0.0001)


func test_support_aura_buffs_fade_after_the_duration() -> void:
	# Arrange
	var ally: TowerMissionState = _state(2, "HOMING", Vector2(250.0, 200.0))
	ally.haste_buff_fraction = 0.2
	ally.haste_buff_remaining = 0.5
	ally.range_buff_cells = 1
	ally.range_buff_remaining = 0.5
	ally.attack_timer_remaining = 99.0
	_ts.placed_towers = {2: ally}
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	# Act
	_ts._tick_combat(0.6)
	# Assert
	assert_float(ally.haste_buff_fraction).is_equal(0.0)
	assert_int(ally.range_buff_cells).is_equal(0)


func test_support_aura_shipped_drum_and_lantern_blueprints() -> void:
	# Arrange
	var blueprints: Dictionary = GGameDataRegistry.get_all_tower_blueprints()
	var drum: TowerBlueprintData = blueprints.get(&"war_drum") as TowerBlueprintData
	var lantern: TowerBlueprintData = blueprints.get(&"seers_lantern") as TowerBlueprintData
	# Assert
	assert_object(drum).is_not_null()
	assert_object(lantern).is_not_null()
	assert_str(drum.weapon.aura_effect_type).is_equal("haste")
	assert_str(lantern.weapon.aura_effect_type).is_equal("range_buff")
	assert_bool(drum.weapon.validate()).is_true()
	assert_bool(lantern.weapon.validate()).is_true()
	assert_str(drum.weapon.aura_summary()).is_equal("Aura: Haste +20% (3 cells)")
	assert_str(lantern.weapon.aura_summary()).is_equal("Aura: Range +1 (3 cells)")
	# Both render as 3D towers (the Rally stump family).
	assert_array(TowerInstance.model_keys(drum.foundation.archetype, drum.foundation.component_id,
			drum.weapon.component_id)).is_not_empty()
	assert_array(TowerInstance.model_keys(lantern.foundation.archetype, lantern.foundation.component_id,
			lantern.weapon.component_id)).is_not_empty()


func test_support_aura_summary_for_damage_and_non_aura() -> void:
	# Arrange
	var weapon := WeaponComponent.new()
	weapon.projectile_type = "AURA"
	weapon.aura_effect_type = "damage_buff"
	weapon.aura_effect_value = 0.15
	weapon.aura_radius_cells = 3
	# Assert
	assert_str(weapon.aura_summary()).is_equal("Aura: Damage +15% (3 cells)")
	weapon.projectile_type = "HOMING"
	assert_str(weapon.aura_summary()).is_equal("")

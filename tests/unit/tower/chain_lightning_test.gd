## Chain lightning (backlog 2026-12-13): a hit from a weapon with
## chain_count > 0 jumps to the nearest not-yet-struck monster within
## TowerSystem.CHAIN_RANGE_CELLS, for CHAIN_DAMAGE_FALLOFF of the previous
## jump's damage, and the arc visual draws through every struck monster.
extends GdUnitTestSuite

var _ts: TowerSystem
## entity_id -> live world position, read by the injected position source.
var _positions: Dictionary = {}
var _arced: Array = []


func before_test() -> void:
	_ts = TowerSystem.new()  # never enters the tree: no autoload wiring needed
	_positions = {}
	_arced = []
	_ts.monster_position_source = func(id: int) -> Vector2:
		return _positions.get(id, Vector2.INF)
	GEventBus.tower_chain_arced.connect(_on_arced)


func after_test() -> void:
	GEventBus.tower_chain_arced.disconnect(_on_arced)
	_ts.free()


func _on_arced(tower_id: int, ids: PackedInt32Array) -> void:
	_arced.append([tower_id, ids])


func _state(chain_count: int, projectile_type: String = "HOMING") -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = 4
	state.weapon = WeaponComponent.new()
	state.weapon.projectile_type = projectile_type
	state.weapon.chain_count = chain_count
	state.focus = FocusComponent.new()
	state.focus.attack_range_cells = 4
	state.world_position = Vector2.ZERO
	return state


func _monster(id: int, live: Vector2, extra: Dictionary = {}) -> void:
	var entry: Dictionary = {"cell": Vector2i.ZERO, "hp": 10.0, "is_armored": false, "path_step_index": 0}
	entry.merge(extra, true)
	_ts._monster_cache[id] = entry
	_positions[id] = live


func test_chain_jumps_to_the_nearest_unstruck_monster_each_time() -> void:
	# Arrange: a line of monsters 60 px apart, each jump goes to the next one.
	var state: TowerMissionState = _state(3)
	_monster(1, Vector2(500.0, 500.0))
	_monster(2, Vector2(560.0, 500.0))
	_monster(3, Vector2(620.0, 500.0))
	_monster(5, Vector2(680.0, 500.0))
	# Act
	var struck: PackedInt32Array = _ts._apply_chain(state, 1, 100.0, false, false)
	# Assert
	assert_array(Array(struck)).contains_exactly([1, 2, 3, 5])


func test_chain_leaps_further_from_a_flooded_monster() -> void:
	var state: TowerMissionState = _state(1)
	for i: int in 5:
		_monster(i + 1, Vector2(500.0 + 60.0 * i, 500.0))
	var flooded: Array[Vector2i] = [GGrid.world_to_cell(Vector2(500.0, 500.0))]
	GGrid.set_flooded_cells(flooded)
	var struck: PackedInt32Array = _ts._apply_chain(state, 1, 100.0, false, false)
	flooded.clear()
	GGrid.set_flooded_cells(flooded)
	assert_int(struck.size()).is_equal(2 + TerrainTuning.load_default().flood_chain_jumps)


func test_chain_damage_falls_off_per_jump() -> void:
	var state: TowerMissionState = _state(3)
	_monster(1, Vector2(500.0, 500.0))
	_monster(2, Vector2(560.0, 500.0))
	_monster(3, Vector2(620.0, 500.0))
	_monster(5, Vector2(680.0, 500.0))
	_ts._apply_chain(state, 1, 100.0, false, false)
	# 65 + 42.25 + 27.46 (the primary's own 100 is recorded by _record_shot, not here).
	var f: float = TowerSystem.CHAIN_DAMAGE_FALLOFF
	assert_float(state.damage_dealt).is_equal_approx(100.0 * (f + f * f + f * f * f), 0.01)


func test_chain_stops_when_no_monster_is_within_jump_range() -> void:
	var state: TowerMissionState = _state(3)
	var reach: float = WorldRange.radius_px(TowerSystem.CHAIN_RANGE_CELLS)
	_monster(1, Vector2(500.0, 500.0))
	_monster(2, Vector2(500.0 + reach * 0.5, 500.0))
	_monster(3, Vector2(500.0 + reach * 2.0, 500.0))  # out of reach of both
	var struck: PackedInt32Array = _ts._apply_chain(state, 1, 100.0, false, false)
	assert_array(Array(struck)).contains_exactly([1, 2])


func test_chain_skips_monsters_the_weapon_cannot_target() -> void:
	# A lobbed (BALLISTIC) chain never arcs to a flyer; a HOMING one does.
	_monster(1, Vector2(500.0, 500.0))
	_monster(2, Vector2(540.0, 500.0), {"is_flying": true})
	var lobbed: PackedInt32Array = _ts._apply_chain(_state(2, "BALLISTIC"), 1, 100.0, false, false)
	var homing: PackedInt32Array = _ts._apply_chain(_state(2, "HOMING"), 1, 100.0, false, false)
	assert_array(Array(lobbed)).contains_exactly([1])
	assert_array(Array(homing)).contains_exactly([1, 2])


func test_chain_emits_the_arc_only_when_it_jumped() -> void:
	_monster(1, Vector2(500.0, 500.0))
	_ts._apply_chain(_state(3), 1, 100.0, false, false)  # nobody to jump to
	assert_int(_arced.size()).is_equal(0)
	_monster(2, Vector2(540.0, 500.0))
	_ts._apply_chain(_state(3), 1, 100.0, false, false)
	assert_int(_arced.size()).is_equal(1)
	assert_int(_arced[0][0]).is_equal(4)
	assert_array(Array(_arced[0][1])).contains_exactly([1, 2])


func test_no_chain_without_chain_count() -> void:
	var state: TowerMissionState = _state(0)
	_monster(1, Vector2(500.0, 500.0))
	_monster(2, Vector2(540.0, 500.0))
	var struck: PackedInt32Array = _ts._apply_chain(state, 1, 100.0, false, false)
	assert_array(Array(struck)).contains_exactly([1])
	assert_float(state.damage_dealt).is_equal(0.0)


func test_storm_turret_ships_as_a_three_jump_homing_chain() -> void:
	var bp: TowerBlueprintData = load("res://assets/data/towers/blueprints/blueprint_storm_turret.tres")
	assert_int(bp.weapon.chain_count).is_equal(3)
	assert_str(bp.weapon.projectile_type).is_equal("HOMING")
	assert_int(bp.weapon.aoe_radius_cells).is_equal(0)
	assert_bool(bp.weapon.validate()).is_true()


func test_weapon_validate_rejects_chain_count_out_of_range() -> void:
	var weapon := WeaponComponent.new()
	weapon.chain_count = 6
	assert_bool(weapon.validate()).is_false()


func test_arc_vfx_draws_one_pinned_bolt_per_jump() -> void:
	var fx := ChainLightningVfx.new()
	add_child(fx)
	var a := Vector2(0.0, 0.0)
	var b := Vector2(100.0, 0.0)
	var c := Vector2(100.0, 80.0)
	fx.setup(PackedVector2Array([a, b, c]), Color.YELLOW)
	assert_int(fx.get_arc_count()).is_equal(2)
	var first: PackedVector2Array = fx.get_bolt(0)
	assert_vector(first[0]).is_equal_approx(a, Vector2(0.01, 0.01))
	assert_vector(first[first.size() - 1]).is_equal_approx(b, Vector2(0.01, 0.01))
	assert_bool(first.size() > 2).is_true()  # jagged, not a straight line
	fx.free()

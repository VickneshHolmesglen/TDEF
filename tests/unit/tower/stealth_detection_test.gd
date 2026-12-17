extends GdUnitTestSuite

## Detection towers (2026-12-18, Queue "Stealth monster: invisible until near
## the hero or a detection tower"). A tower with
## FocusComponent.detection_radius_cells > 0 (the Seer's Lantern, 3 cells)
## reveals stealthed monsters inside that WorldRange circle to every tower; a
## jammed one reveals nothing. MonsterManager reads the same rule for the fade.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(roundi(pos.x / 64.0), roundi(pos.y / 64.0))

	func get_goal_cells() -> Array[Vector2i]:
		return [Vector2i(5, 0)]

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]


var _ts: TowerSystem
var _positions: Dictionary = {}


func before_test() -> void:
	_ts = TowerSystem.new()  # never enters the tree
	_positions = {}
	_ts.monster_position_source = func(id: int) -> Vector2:
		return _positions.get(id, Vector2.INF)


func after_test() -> void:
	_ts.free()


func _tower(id: int, at: Vector2, detection: int) -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = id
	state.weapon = WeaponComponent.new()
	state.weapon.projectile_type = "HOMING"
	state.focus = FocusComponent.new()
	state.focus.attack_range_cells = 8
	state.focus.detection_radius_cells = detection
	state.world_position = at
	_ts.placed_towers[id] = state
	return state


func _shade(id: int, live: Vector2) -> Dictionary:
	_positions[id] = live
	var entry: Dictionary = {"cell": Vector2i(5, 5), "stealthed": true, "reveal_radius": 3}
	_ts._monster_cache[id] = entry
	return entry


func test_stealth_detection_lantern_reveals_shade_inside_its_circle() -> void:
	# Arrange: radius 3 = 253 px; no Hero anywhere.
	var shooter := _tower(1, Vector2(0.0, 0.0), 0)
	_tower(2, Vector2(400.0, 0.0), 3)
	var near: Dictionary = _shade(10, Vector2(400.0 + 200.0, 0.0))
	var far: Dictionary = _shade(11, Vector2(400.0 + 300.0, 0.0))
	# Act / Assert
	assert_bool(_ts.can_target(shooter, near, 10)).is_true()
	assert_bool(_ts.can_target(shooter, far, 11)).is_false()


func test_stealth_detection_plain_tower_reveals_nothing() -> void:
	# Arrange
	var shooter := _tower(1, Vector2(0.0, 0.0), 0)
	var shade: Dictionary = _shade(10, Vector2(20.0, 0.0))
	# Act / Assert
	assert_bool(_ts.is_detected(Vector2(20.0, 0.0))).is_false()
	assert_bool(_ts.can_target(shooter, shade, 10)).is_false()


func test_stealth_detection_jammed_lantern_reveals_nothing() -> void:
	# Arrange (Vector2.ZERO means "no world position" to TowerSystem)
	var lantern := _tower(2, Vector2(100.0, 100.0), 3)
	lantern.sabotaged_remaining = 2.0
	# Act / Assert
	assert_bool(_ts.is_detected(Vector2(150.0, 100.0))).is_false()
	lantern.sabotaged_remaining = 0.0
	assert_bool(_ts.is_detected(Vector2(150.0, 100.0))).is_true()


func test_stealth_detection_monster_fade_follows_the_detection_source() -> void:
	# Arrange: a stealthed monster with no Hero; the source says "detected".
	var mm := MonsterManager.new()
	add_child(mm)
	mm._grid = _StubGrid.new()
	mm._pathfinding = _StubPathfinding.new()
	mm._is_wave_active = true
	mm._current_wave_index = 1
	mm.set_physics_process(false)
	var res := MonsterResource.new()
	res.monster_id = &"shade"
	res.display_name = "Shade"
	res.base_hp = 50.0
	res.base_speed = 1.0
	res.stealthed = true
	res.stealth_reveal_radius_cells = 3
	mm._resource_table = {res.monster_id: res}
	var entity: MonsterEntity = mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)
	var detected: Array[bool] = [false]
	mm.stealth_detection_source = func(_pos: Vector2) -> bool: return detected[0]
	# Act / Assert
	mm._pass2c_archetype_behaviours(0.016)
	assert_bool(entity.stealth_hidden).is_true()
	detected[0] = true
	mm._pass2c_archetype_behaviours(0.016)
	assert_bool(entity.stealth_hidden).is_false()
	# Cleanup
	for e: MonsterEntity in mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(mm)
	mm.free()


func test_stealth_detection_shipped_lantern_detects_its_aura_and_validates() -> void:
	# Arrange
	var data: TowerBlueprintData = load("res://assets/data/towers/blueprints/blueprint_seers_lantern.tres")
	var bad := FocusComponent.new()
	bad.detection_radius_cells = 9
	# Act / Assert
	assert_int(data.focus.detection_radius_cells).is_equal(data.weapon.aura_radius_cells)
	assert_bool(data.focus.validate()).is_true()
	assert_bool(bad.validate()).is_false()

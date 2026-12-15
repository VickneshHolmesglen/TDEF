extends GdUnitTestSuite

## Thief role (2026-12-16, Queue "Thief monster": Goblin Cutpurse). On
## reaching the gate a thief grabs up to steal_gold of the mission gold
## instead of breaching and runs its route back to the spawn at
## flee_speed_multiplier. Killed on the way it hands the gold back; reaching
## the spawn it escapes (a breach) with it. Stub pattern mirrors saboteur_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0)

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(roundi(pos.x / 64.0), roundi(pos.y / 64.0))

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]


var _mm: MonsterManager
var _saved_gold: int = 0
var _events: Array = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_saved_gold = GMissionEconomy._gold_balance
	_events = []
	GEventBus.gold_stolen.connect(_on_stolen)
	GEventBus.stolen_gold_recovered.connect(_on_recovered)
	GEventBus.thief_escaped.connect(_on_escaped)


func after_test() -> void:
	GEventBus.gold_stolen.disconnect(_on_stolen)
	GEventBus.stolen_gold_recovered.disconnect(_on_recovered)
	GEventBus.thief_escaped.disconnect(_on_escaped)
	GMissionEconomy._gold_balance = _saved_gold
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	remove_child(_mm)
	_mm.free()


func _on_stolen(_id: int, amount: int, _pos: Vector2) -> void:
	_events.append([&"stolen", amount])


func _on_recovered(_id: int, amount: int, _pos: Vector2) -> void:
	_events.append([&"recovered", amount])


func _on_escaped(_id: int, amount: int, _pos: Vector2) -> void:
	_events.append([&"escaped", amount])


func _thief() -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"thief"
	res.display_name = "Thief"
	res.base_hp = 80.0
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	res.steal_gold = 15
	res.flee_speed_multiplier = 1.35
	return res


func _spawn(res: MonsterResource) -> MonsterEntity:
	_mm._resource_table[res.monster_id] = res
	return _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1)


## Walks the thief all the way to the gate (one big step).
func _reach_gate(m: MonsterEntity) -> void:
	_mm._advance_entity(m, 100.0)


func test_thief_at_gate_steals_and_runs_back_to_spawn() -> void:
	# Arrange
	GMissionEconomy._gold_balance = 40
	var m := _spawn(_thief())
	# Act
	_reach_gate(m)
	# Assert: 15 taken, still alive, route reversed back to the spawn cell
	assert_int(GMissionEconomy.get_gold_balance()).is_equal(25)
	assert_int(m.carried_gold).is_equal(15)
	assert_bool(m.fleeing).is_true()
	assert_int(m.lifecycle_state).is_equal(MonsterEntity.State.ACTIVE)
	assert_array(m.current_path).is_equal([Vector2i(4, 0), Vector2i(3, 0), Vector2i(2, 0), Vector2i(1, 0), Vector2i(0, 0)])
	assert_int(m.path_step_index).is_equal(0)
	assert_array(_events).is_equal([[&"stolen", 15]])
	assert_int(m.monster_instance.get_carried_gold()).is_equal(15)


func test_thief_takes_only_what_is_in_the_purse() -> void:
	GMissionEconomy._gold_balance = 6
	var m := _spawn(_thief())
	_reach_gate(m)
	assert_int(m.carried_gold).is_equal(6)
	assert_int(GMissionEconomy.get_gold_balance()).is_equal(0)


func test_thief_with_nothing_to_steal_breaches_like_any_monster() -> void:
	GMissionEconomy._gold_balance = 0
	var m := _spawn(_thief())
	_reach_gate(m)
	assert_bool(m.fleeing).is_false()
	assert_int(m.lifecycle_state).is_equal(MonsterEntity.State.BREACHED)
	assert_array(_events).is_empty()


func test_killing_a_fleeing_thief_returns_the_gold() -> void:
	GMissionEconomy._gold_balance = 40
	var m := _spawn(_thief())
	_reach_gate(m)
	# Act
	_mm._emit_death(m, &"tower")
	# Assert
	assert_int(GMissionEconomy.get_gold_balance()).is_equal(40)
	assert_int(m.carried_gold).is_equal(0)
	assert_array(_events).is_equal([[&"stolen", 15], [&"recovered", 15]])


func test_thief_reaching_its_spawn_escapes_with_the_gold() -> void:
	GMissionEconomy._gold_balance = 40
	var m := _spawn(_thief())
	_reach_gate(m)
	# Act: run all the way back
	_mm._advance_entity(m, 100.0)
	# Assert: gone through the breach path, gold stays lost
	assert_int(m.lifecycle_state).is_equal(MonsterEntity.State.BREACHED)
	assert_int(GMissionEconomy.get_gold_balance()).is_equal(25)
	assert_array(_events).is_equal([[&"stolen", 15], [&"escaped", 15]])


func test_fleeing_thief_runs_faster() -> void:
	GMissionEconomy._gold_balance = 40
	var m := _spawn(_thief())
	var walking: float = _mm._effective_speed(m)
	_reach_gate(m)
	assert_float(_mm._effective_speed(m)).is_equal_approx(walking * 1.35, 0.0001)


func test_validation_rejects_bad_thief_values() -> void:
	var res := _thief()
	assert_array(res.validate()).is_empty()
	res.steal_gold = -1
	res.flee_speed_multiplier = 0.5
	assert_int(res.validate().size()).is_equal(2)


func test_loot_sack_lifts_the_status_row() -> void:
	var inst: MonsterInstance = auto_free(MonsterInstance.new())
	assert_int(inst.get_carried_gold()).is_equal(0)
	inst.set_carried_gold(12)
	assert_int(inst.get_carried_gold()).is_equal(12)
	var plain: Vector2 = MonsterInstance.status_row_origin(1, Vector2(20, 20), false, false)
	var lifted: Vector2 = MonsterInstance.status_row_origin(1, Vector2(20, 20), false, true)
	assert_float(lifted.y).is_less(plain.y)


func test_shipped_cutpurse_is_a_valid_thief_in_the_duskwood() -> void:
	var res: MonsterResource = load("res://assets/data/monsters/goblin_cutpurse.tres")
	assert_array(res.validate()).is_empty()
	assert_bool(res.is_thief()).is_true()
	assert_int(res.steal_gold).is_equal(15)
	assert_bool(ResourceLoader.exists("res://assets/art/units3d/goblin_cutpurse.glb")).is_true()
	var waves_text: String = FileAccess.get_file_as_string("res://assets/data/waves/the_duskwood_waves.tres")
	assert_int(waves_text.count("goblin_cutpurse")).is_equal(2)

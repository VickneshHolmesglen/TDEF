extends GdUnitTestSuite

## Mire Matriarch (2026-12-21, Queue "A boss for every map that lacks one",
## slice 1: The Mirefen). The Mirefen's own boss, built from existing roles:
## phase 2 at half HP spills four Bog Slimelets, and its death bursts into two
## Great Bog Slimes (which split on as usual). Stubs mirror boss_phases_test.gd.

class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / 64.0)

	func get_towers_in_range(_center: Vector2i, _radius: int) -> Array[int]:
		return []

	func remove_tower(_tower_id: int) -> void:
		pass


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]


const BOSS_PATH: String = "res://assets/data/monsters/mire_matriarch_boss.tres"

var _mm: MonsterManager
var _boss_deaths: Array[StringName] = []


func before_test() -> void:
	_mm = MonsterManager.new()
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	for id: String in ["mire_matriarch_boss", "bog_slime_great", "bog_slime", "bog_slimelet"]:
		var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
		_mm._resource_table[res.monster_id] = res
	_mm.set_physics_process(false)
	_boss_deaths.clear()
	GEventBus.boss_died.connect(_on_boss_died)


func after_test() -> void:
	GEventBus.boss_died.disconnect(_on_boss_died)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()
	_mm._pending_deaths.clear()
	remove_child(_mm)
	_mm.free()


func _on_boss_died(_entity_id: int, monster_id: StringName, _wave: int, _cause: StringName) -> void:
	_boss_deaths.append(monster_id)


func _spawn_boss() -> MonsterEntity:
	var boss: MonsterEntity = _mm.spawn_monster(&"mire_matriarch_boss", Vector2i(0, 0), 1, 1, 1.0, false)
	boss.lifecycle_state = MonsterEntity.State.ACTIVE
	return boss


func _hit(entity: MonsterEntity, amount: float) -> void:
	_mm._apply_status_damage(entity, amount, &"tower")


func _count(id: StringName) -> int:
	var n: int = 0
	for m: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(m) and m.lifecycle_state != MonsterEntity.State.DEAD \
				and m.resource.monster_id == id:
			n += 1
	return n


func test_matriarch_shipped_data_is_a_valid_boss() -> void:
	var res := load(BOSS_PATH) as MonsterResource
	assert_object(res).is_not_null()
	assert_array(res.validate()).is_empty()
	assert_int(res.tier).is_equal(2)
	assert_bool(res.is_splitter()).is_true()
	assert_str(String(res.split_into_monster_id)).is_equal("bog_slime_great")
	assert_str(String(res.phase2_summon_id)).is_equal("bog_slimelet")
	assert_str(tr(res.phase2_title_key)).is_not_equal(res.phase2_title_key)


func test_matriarch_phase_two_spills_four_slimelets() -> void:
	var boss: MonsterEntity = _spawn_boss()
	_hit(boss, boss.scaled_hp * 0.55)
	_mm._spawn_pending_splits()
	assert_int(boss.boss_phase).is_equal(2)
	assert_int(_count(&"bog_slimelet")).is_equal(4)


func test_matriarch_death_bursts_into_two_great_slimes() -> void:
	var boss: MonsterEntity = _spawn_boss()
	_hit(boss, boss.scaled_hp * 2.0)
	_mm._spawn_pending_splits()
	assert_int(_count(&"bog_slime_great")).is_equal(2)
	assert_array(_boss_deaths).contains([&"mire_matriarch_boss"])


func test_matriarch_has_a_model_and_is_the_mirefen_boss() -> void:
	assert_bool(UnitModel3D.has_model(&"mire_matriarch_boss")).is_true()
	assert_int(UnitModel3D.DEATH_STYLE_BY_MODEL[&"mire_matriarch_boss"]).is_equal(UnitModel3D.DeathStyle.SPLAT)
	var waves := FileAccess.get_file_as_string("res://assets/data/waves/the_mirefen_waves.tres")
	assert_int(waves.count("&\"mire_matriarch_boss\"")).is_equal(1)
	assert_int(waves.count("&\"rift_sentinel_boss\"")).is_equal(0)

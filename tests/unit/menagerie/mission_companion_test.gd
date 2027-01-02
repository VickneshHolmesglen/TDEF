extends GdUnitTestSuite

## Mission companion (GDD menagerie.md Rule 15): who comes along, how it keeps
## up with the hero, and what each species does to monsters, hero and towers.

const CELL := 64.0
const HABITAT := CreatureInstance.CreatureState.HABITAT


class _StubGrid extends RefCounted:
	func get_cell_type(_cell: Vector2i) -> int:
		return Grid.CellType.SPAWN

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * CELL

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / CELL)


class _StubPathfinding extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]


var _mm: MonsterManager
var _companion: MissionCompanion
var _hero_pos: Vector2 = Vector2.ZERO
var _uses: Array[StringName] = []
var _damage: Array[int] = []
var _healed: Array[int] = []
var _rallies: Array[Array] = []


func before_test() -> void:
	_mm = auto_free(MonsterManager.new())
	add_child(_mm)
	_mm._grid = _StubGrid.new()
	_mm._pathfinding = _StubPathfinding.new()
	_mm._is_wave_active = true
	_mm._current_wave_index = 1
	_mm._resource_table = {}
	_mm.set_physics_process(false)
	_hero_pos = Vector2.ZERO
	_uses.clear()
	_damage.clear()
	_healed.clear()
	_rallies.clear()
	_companion = auto_free(MissionCompanion.new())
	_companion.monster_manager = _mm
	_companion.cell_size = CELL
	_companion.hero_position_source = func() -> Vector2: return _hero_pos
	_companion.hero_max_hp_source = func() -> float: return 200.0
	_companion.hero_heal_sink = func(amount: int) -> void: _healed.append(amount)
	_companion.tower_rally_sink = func(_at: Vector2, radius: float, haste: float, damage: float, seconds: float) -> void:
		_rallies.append([radius, haste, damage, seconds])
	add_child(_companion)
	_companion.set_physics_process(false)
	_companion._phase = "WAVE_ACTIVE"
	GEventBus.companion_ability_used.connect(_on_used)
	GEventBus.monster_damage_taken.connect(_on_damage)


func after_test() -> void:
	GEventBus.companion_ability_used.disconnect(_on_used)
	GEventBus.monster_damage_taken.disconnect(_on_damage)
	for e: MonsterEntity in _mm.active_monsters:
		if is_instance_valid(e):
			e.free()


func _on_used(species_id: StringName, _at: Vector2, _radius: float) -> void:
	_uses.append(species_id)


func _on_damage(ev: MonsterDamageTaken) -> void:
	_damage.append(ev.amount)


func _creature(id: int, species: StringName, happiness: float = 100.0, state: CreatureInstance.CreatureState = HABITAT) -> CreatureInstance:
	var creature := CreatureInstance.new()
	creature.creature_id = id
	creature.species = species
	creature.happiness = happiness
	creature.state = state
	return creature


func _spawn(id: String, at: Vector2) -> MonsterEntity:
	var res := load("res://assets/data/monsters/%s.tres" % id) as MonsterResource
	_mm._resource_table[res.monster_id] = res
	var entity: MonsterEntity = _mm.spawn_monster(res.monster_id, Vector2i(0, 0), 1, 1, 1.0, false)
	entity.global_position = at
	return entity


func _run(seconds: float) -> void:
	for i: int in roundi(seconds / 0.05):
		_companion.tick(0.05)


# --- who comes along ---------------------------------------------------------

func test_menagerie_companion_defaults_to_first_habitat_creature() -> void:
	var menagerie: Menagerie = auto_free(Menagerie.new())
	assert_object(menagerie.get_companion()).is_null()
	menagerie._creatures = [_creature(1, &"glimmer_hare", 70.0, CreatureInstance.CreatureState.RESERVE), _creature(2, &"duskfang_fox"), _creature(3, &"aurora_stag")]
	assert_int(menagerie.get_companion().creature_id).is_equal(2)


func test_menagerie_companion_pick_none_and_fallback() -> void:
	var menagerie: Menagerie = auto_free(Menagerie.new())
	menagerie._creatures = [_creature(1, &"glimmer_hare", 70.0, CreatureInstance.CreatureState.RESERVE), _creature(2, &"duskfang_fox"), _creature(3, &"aurora_stag")]

	assert_bool(menagerie.set_companion(1)).is_false()  # reserve creatures stay home
	assert_bool(menagerie.set_companion(3)).is_true()
	assert_int(menagerie.get_companion().creature_id).is_equal(3)
	menagerie.get_creature(3).state = CreatureInstance.CreatureState.SACRIFICED
	assert_int(menagerie.get_companion().creature_id).is_equal(2)
	assert_bool(menagerie.set_companion(Menagerie.COMPANION_NONE)).is_true()
	assert_object(menagerie.get_companion()).is_null()


func test_menagerie_companion_pick_survives_save_and_old_saves_load() -> void:
	var menagerie: Menagerie = auto_free(Menagerie.new())
	menagerie._creatures = [_creature(2, &"duskfang_fox"), _creature(3, &"aurora_stag")]
	menagerie.set_companion(3)
	var data: Dictionary = menagerie.get_save_data()
	var restored: Menagerie = auto_free(Menagerie.new())

	assert_bool(restored.restore_save_data(data)).is_true()
	assert_int(restored.get_companion().creature_id).is_equal(3)
	data.erase("companion_id")
	assert_bool(restored.restore_save_data(data)).is_true()
	assert_int(restored.get_companion().creature_id).is_equal(2)


func test_companion_every_species_has_an_ability_and_a_model() -> void:
	for species: StringName in GGameDataRegistry.get_all_species():
		var ability: CompanionAbilityResource = CompanionAbilityResource.for_species(species)
		assert_object(ability).override_failure_message("no ability for %s" % species).is_not_null()
		assert_str(String(ability.species_id)).is_equal(String(species))
		assert_bool(UnitModel3D.has_model(species)).is_true()


# --- following and timing ----------------------------------------------------

func test_companion_follows_hero_and_stops_at_heel() -> void:
	_companion.bring(_creature(1, &"duskfang_fox"))
	_companion.tick(0.05)
	_hero_pos = Vector2(CELL * 5.0, 0.0)
	_run(3.0)
	assert_float(_companion.get_position().distance_to(_hero_pos)).is_equal_approx(MissionCompanion.HEEL_CELLS * CELL, 2.0)


func test_companion_waits_outside_waves_and_without_monsters_in_reach() -> void:
	_companion.bring(_creature(1, &"mossback_toad"))
	_run(1.0)
	var brute: MonsterEntity = _spawn("armored_brute", Vector2(CELL * 8.0, 0.0))
	_run(1.0)
	_companion._phase = "INTERMISSION"
	brute.global_position = Vector2(CELL, 0.0)
	_run(1.0)
	assert_array(_uses).is_empty()


func test_companion_uses_ability_once_per_cooldown() -> void:
	_companion.bring(_creature(1, &"mossback_toad"))
	_spawn("armored_brute", Vector2(CELL, 0.0))
	_run(8.5)
	assert_int(_uses.size()).is_equal(1)
	_run(1.0)
	assert_int(_uses.size()).is_equal(2)


# --- abilities ---------------------------------------------------------------

func test_companion_fox_darts_bites_and_returns() -> void:
	_companion.bring(_creature(1, &"duskfang_fox", 50.0))
	var brute: MonsterEntity = _spawn("armored_brute", Vector2(CELL * 3.0, 0.0))
	_run(0.7)
	assert_array(_damage).contains_exactly([45])  # 60 x (0.5 + 0.5 x 50 %)
	assert_int(_mm.get_bleed_stacks(brute.entity_id)).is_equal(1)
	_run(3.0)
	assert_float(_companion.get_position().distance_to(_hero_pos)).is_less(CELL)


func test_companion_dart_survives_its_target_vanishing() -> void:
	_companion.bring(_creature(1, &"duskfang_fox"))
	var brute: MonsterEntity = _spawn("armored_brute", Vector2(CELL * 3.5, 0.0))
	_companion.tick(0.05)
	_mm.active_monsters.erase(brute)
	brute.free()
	_run(1.0)
	assert_array(_uses).is_empty()
	assert_float(_companion.get_readiness()).is_equal(1.0)


func test_companion_hare_stuns_monsters_but_never_bosses() -> void:
	_companion.bring(_creature(1, &"glimmer_hare"))
	var boss: MonsterEntity = _spawn("goblin_warlord_boss", Vector2(CELL, 0.0))
	_run(0.5)
	assert_array(_uses).is_empty()  # nothing it could stun
	var brute: MonsterEntity = _spawn("armored_brute", Vector2(0.0, CELL))
	_run(0.1)
	assert_float(brute.stun_remaining).is_equal_approx(0.8, 0.01)
	assert_float(boss.stun_remaining).is_equal(0.0)


func test_companion_toad_slow_refreshes_instead_of_stacking() -> void:
	_companion.bring(_creature(1, &"mossback_toad"))
	var brute: MonsterEntity = _spawn("armored_brute", Vector2(CELL, 0.0))
	_run(9.5)
	assert_int(brute.active_slow_effects.size()).is_equal(1)
	assert_float(brute.active_slow_effects[0].speed_multiplier).is_equal_approx(0.65, 0.001)


func test_companion_moth_burns_only_the_cluster_it_dusts() -> void:
	_companion.bring(_creature(1, &"emberwing_moth"))
	var near: MonsterEntity = _spawn("armored_brute", Vector2(CELL * 2.0, 0.0))
	var beside: MonsterEntity = _spawn("armored_brute", Vector2(CELL * 3.0, 0.0))
	var far: MonsterEntity = _spawn("armored_brute", Vector2(CELL * 6.0, 0.0))
	_run(0.1)
	assert_int(near.active_status_effects.size()).is_equal(1)
	assert_int(beside.active_status_effects.size()).is_equal(1)
	assert_int(far.active_status_effects.size()).is_equal(0)


func test_companion_stag_heals_hero_and_hastens_towers() -> void:
	_companion.bring(_creature(1, &"aurora_stag"))
	_spawn("armored_brute", Vector2(CELL * 2.0, 0.0))
	_run(0.1)
	assert_array(_healed).contains_exactly([16])
	assert_array(_rallies).contains_exactly([[3.5 * CELL, 0.2, 0.0, 5.0]])


func test_companion_steps_round_a_tower_but_never_gets_stuck() -> void:
	var companion: MissionCompanion = auto_free(MissionCompanion.new())
	var tower := Rect2(100.0, 100.0, 64.0, 64.0)
	companion.tower_at_source = func(at: Vector2) -> bool: return tower.has_point(at)
	companion._position = Vector2(98.0, 140.0)
	var past: Vector2 = companion._step_past_towers(Vector2(104.0, 142.0))
	assert_bool(tower.has_point(past)).is_false()
	assert_float(past.y).is_greater(140.0)
	companion._position = Vector2(120.0, 120.0)
	assert_vector(companion._step_past_towers(Vector2(124.0, 120.0))).is_equal(Vector2(124.0, 120.0))

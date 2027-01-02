extends GdUnitTestSuite

## Run real deferred attacks and the combat passes, without depending on
## random variance. Expected heals use the actual rolled attack amount.
class LaneGrid extends RefCounted:
	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(point: Vector2) -> Vector2i:
		return Vector2i(point / 64.0)


class Lane extends RefCounted:
	func find_path(_from: Vector2i, _tier: int) -> Array[Vector2i]:
		return [Vector2i(1, 0), Vector2i(2, 0)]


var _manager: MonsterManager
var _damage: DamageStatus
var _heals: Array[int] = []
var _absorbed: Array[int] = []


func before_test() -> void:
	_heals.clear()
	_absorbed.clear()
	_manager = MonsterManager.new()
	add_child(_manager)
	_manager.set_physics_process(false)
	_manager._grid = LaneGrid.new()
	_manager._pathfinding = Lane.new()
	_manager._is_wave_active = true
	_damage = DamageStatus.new()
	add_child(_damage)
	GEventBus.hero_healed.connect(_record_heal)
	GEventBus.monster_hp_absorbed.connect(_record_absorbed)


func after_test() -> void:
	GEventBus.hero_healed.disconnect(_record_heal)
	GEventBus.monster_hp_absorbed.disconnect(_record_absorbed)
	_damage.free()
	for entity: MonsterEntity in _manager.active_monsters:
		if is_instance_valid(entity):
			entity.free()
	_manager.free()


func _record_heal(amount: int) -> void:
	_heals.append(amount)


func _record_absorbed(_id: int, amount: int) -> void:
	_absorbed.append(amount)


func _spawn(hp: float = 1000.0) -> MonsterEntity:
	var res: MonsterResource = MonsterResource.new()
	res.monster_id = &"dummy"
	res.base_hp = hp
	res.base_speed = 1.0
	res.drop_table_id = &"goblin_drops"
	return _manager._spawn_entity(res, Vector2i.ZERO, 1, 1, 1.0)


func _attack(target: MonsterEntity, fraction: float = 0.25) -> void:
	var event: HeroAutoAttackEvent = HeroAutoAttackEvent.new()
	event.target_id = target.entity_id
	event.base_damage = 100.0
	event.hero_lifesteal_fraction = fraction
	GEventBus.hero_auto_attacked.emit(event)


func _flush() -> void:
	_manager._pass1_damage()
	_manager._pass4_death_and_absorbed_flush()


func test_same_frame_tower_skill_and_dot_do_not_increase_heal() -> void:
	var victim: MonsterEntity = _spawn()
	_attack(victim)
	await get_tree().process_frame
	var rolled: int = _manager._pending_damage[0].amount
	for source: int in [0, 1]:
		var hit: MonsterDamageTaken = MonsterDamageTaken.new()
		hit.entity_id = victim.entity_id
		hit.amount = 80
		hit.source_type = source
		GEventBus.monster_damage_taken.emit(hit)
	_manager._apply_status_damage(victim, 40.0, &"tower")
	_flush()
	assert_array(_absorbed).is_equal([rolled + 200])
	assert_array(_heals).is_equal([floori(rolled * 0.25)])


func test_two_autos_on_same_enemy_keep_their_own_fractions() -> void:
	var victim: MonsterEntity = _spawn()
	_attack(victim, 0.1)
	_attack(victim, 0.4)
	await get_tree().process_frame
	var first: int = _manager._pending_damage[0].amount
	var second: int = _manager._pending_damage[1].amount
	_flush()
	assert_array(_heals).is_equal([floori(first * 0.1), floori(second * 0.4)])


func test_vulnerability_then_partial_shield_uses_actual_hp() -> void:
	var victim: MonsterEntity = _spawn()
	victim.shield_hp = 80.0
	victim.vulnerability_bonus = 0.5
	victim.vulnerability_remaining = 2.0
	_attack(victim)
	await get_tree().process_frame
	var lost: float = float(_manager._pending_damage[0].amount) * 1.5 - 80.0
	_flush()
	assert_float(victim.current_hp).is_equal_approx(1000.0 - lost, 0.001)
	assert_array(_absorbed).is_equal([floori(lost)])
	assert_array(_heals).is_equal([floori(lost * 0.25)])


func test_fully_shielded_auto_cannot_leech_a_later_tick() -> void:
	var victim: MonsterEntity = _spawn()
	victim.shield_hp = 200.0
	_attack(victim)
	await get_tree().process_frame
	_flush()
	assert_float(victim.current_hp).is_equal(1000.0)
	_manager._apply_status_damage(victim, 80.0, &"tower")
	_flush()
	assert_array(_heals).is_empty()
	assert_array(_absorbed).is_equal([80])


func test_overkill_heals_only_for_hp_remaining_without_reviving_dead_target_events() -> void:
	var victim: MonsterEntity = _spawn(20.0)
	_attack(victim)
	await get_tree().process_frame
	_flush()
	assert_array(_heals).is_equal([5])
	assert_array(_absorbed).is_empty()


func test_discarded_hit_cannot_leech_later_damage() -> void:
	var victim: MonsterEntity = _spawn()
	_attack(victim)
	await get_tree().process_frame
	victim.burrowed = true
	_flush()
	victim.burrowed = false
	_manager._apply_status_damage(victim, 100.0, &"tower")
	_flush()
	assert_array(_heals).is_empty()


func test_hero_death_cancels_pending_heal() -> void:
	var victim: MonsterEntity = _spawn()
	_attack(victim)
	await get_tree().process_frame
	_damage._on_hero_died()
	_flush()
	assert_array(_heals).is_empty()


func test_trap_kill_cannot_credit_a_previous_tower() -> void:
	var victim: MonsterEntity = _spawn(50.0)
	for source: int in [0, 2]:
		var hit: MonsterDamageTaken = MonsterDamageTaken.new()
		hit.entity_id = victim.entity_id
		hit.amount = 30
		hit.source_type = source
		hit.source_tower_id = 8 if source == 0 else -1
		GEventBus.monster_damage_taken.emit(hit)
	_manager._pass1_damage()
	assert_int(_manager._pending_deaths.size()).is_equal(1)
	assert_int(_manager._pending_deaths[0].killer_tower_id).is_equal(-1)
	assert_str(_manager._pending_deaths[0].kill_source).is_equal("trap")


func test_guard_vulnerability_and_ward_apply_once_in_order() -> void:
	var victim: MonsterEntity = _spawn()
	victim.guard_reduction = 0.5
	victim.vulnerability_remaining = 1.0
	victim.vulnerability_bonus = 0.5
	victim.shield_hp = 15.0
	# Armoured 200 -> 100, guard -> 50, vulnerability -> 75, ward -> 60.
	_damage._on_tower_attacked(7, victim.entity_id, 200.0, false, true, "", 0.0, 0.0, 0.0, false)
	await get_tree().process_frame
	_flush()
	assert_float(victim.current_hp).is_equal(940.0)
	assert_float(victim.shield_hp).is_zero()
	assert_array(_absorbed).is_equal([60])
	assert_array(_heals).is_empty()


func test_batch_grants_each_tower_exactly_its_own_kills() -> void:
	var towers: TowerSystem = TowerSystem.new()
	var a: TowerMissionState = TowerMissionState.new()
	var b: TowerMissionState = TowerMissionState.new()
	towers.placed_towers[3] = a
	towers.placed_towers[4] = b
	GEventBus.monsters_died_batch.connect(towers._on_monsters_died_batch)
	var count: int = MonsterManager.DEATH_BATCH_THRESHOLD + 1
	for i: int in count:
		var victim: MonsterEntity = _spawn(10.0)
		var hit: MonsterDamageTaken = MonsterDamageTaken.new()
		hit.entity_id = victim.entity_id
		hit.source_tower_id = 3 if i % 2 == 0 else 4
		hit.amount = 10
		GEventBus.monster_damage_taken.emit(hit)
		# The later hit must not earn a second kill or steal the first.
		var extra: MonsterDamageTaken = MonsterDamageTaken.new()
		extra.entity_id = victim.entity_id
		extra.source_tower_id = 4
		extra.amount = 50
		GEventBus.monster_damage_taken.emit(extra)
	_flush()
	_flush()
	assert_int(a.kills).is_equal(ceili(float(count) / 2.0))
	assert_int(b.kills).is_equal(floori(float(count) / 2.0))
	towers.free()


func test_auto_attack_snapshot_survives_reused_input_payload() -> void:
	var first: MonsterEntity = _spawn()
	var other: MonsterEntity = _spawn()
	var attack: HeroAutoAttackEvent = HeroAutoAttackEvent.new()
	attack.target_id = first.entity_id
	attack.base_damage = 100.0
	attack.hero_lifesteal_fraction = 0.2
	_damage._on_hero_auto_attacked(attack)
	attack.target_id = other.entity_id
	attack.hero_lifesteal_fraction = 0.0
	await get_tree().process_frame
	_flush()
	assert_float(first.current_hp).is_less(1000.0)
	assert_float(other.current_hp).is_equal(1000.0)
	assert_int(_heals.size()).is_equal(1)


func test_numbers_count_armour_shred_and_show_damage_over_time() -> void:
	var shown: Array[DamageNumberEvent] = []
	var record := func(hit: DamageNumberEvent) -> void: shown.append(hit)
	GEventBus.monster_damage_number_requested.connect(record)
	var victim: MonsterEntity = _spawn()
	victim.vulnerability_bonus = 0.5
	victim.vulnerability_remaining = 5.0
	var hit := MonsterDamageTaken.new()
	hit.entity_id = victim.entity_id
	hit.amount = 80
	hit.hero_bonus_tier = 2
	GEventBus.monster_damage_taken.emit(hit)
	_flush()
	assert_int(shown[0].amount).is_equal(120)
	assert_int(shown[0].hero_bonus_tier).is_equal(2)
	assert_bool(shown[0].over_time).is_false()

	_manager.apply_dot(victim.entity_id, "poison", 0.1, 2.0)  # 50 a second
	var before: float = victim.current_hp
	_manager._tick_dot_instances(victim, MonsterManager.STATUS_TICK_INTERVAL)
	GEventBus.monster_damage_number_requested.disconnect(record)
	assert_int(shown.size()).is_equal(2)
	assert_bool(shown[1].over_time).is_true()
	assert_str(shown[1].damage_type).is_equal("poison")
	assert_float(before - victim.current_hp).is_equal_approx(shown[1].amount, 0.6)

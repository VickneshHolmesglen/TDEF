## Tower veterancy (design/quick-specs/tower-veterancy-2026-11-04.md): towers
## rank up at 5/15/30 credited kills, +8% damage per rank, per mission.
extends GdUnitTestSuite

var _ts: TowerSystem
var _spy: EventBusSpy


func before_test() -> void:
	_ts = TowerSystem.new()  # never enters the tree: handlers are called directly
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.tower_ranked_up)


func after_test() -> void:
	_spy.disconnect_all()
	_spy = null
	_ts.free()


func _place(tower_id: int) -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = tower_id
	_ts.placed_towers[tower_id] = state
	return state


func _death(killer_tower_id: int) -> MonsterDiedEvent:
	var ev := MonsterDiedEvent.new()
	ev.entity_id = 100 + _spy.count("tower_ranked_up")
	ev.killer_tower_id = killer_tower_id
	return ev


func test_tower_veterancy_rank_for_kills_uses_thresholds() -> void:
	assert_int(TowerSystem.veterancy_rank_for_kills(0)).is_equal(0)
	assert_int(TowerSystem.veterancy_rank_for_kills(4)).is_equal(0)
	assert_int(TowerSystem.veterancy_rank_for_kills(5)).is_equal(1)
	assert_int(TowerSystem.veterancy_rank_for_kills(15)).is_equal(2)
	assert_int(TowerSystem.veterancy_rank_for_kills(30)).is_equal(3)
	assert_int(TowerSystem.veterancy_rank_for_kills(500)).is_equal(3)


func test_tower_veterancy_multiplier_is_eight_percent_per_rank() -> void:
	assert_float(TowerSystem.veterancy_multiplier(0)).is_equal_approx(1.0, 0.0001)
	assert_float(TowerSystem.veterancy_multiplier(3)).is_equal_approx(1.24, 0.0001)


func test_tower_veterancy_fifth_kill_ranks_up_once() -> void:
	# Arrange
	var state: TowerMissionState = _place(4)
	# Act
	for i: int in 5:
		_ts._on_monster_died(_death(4))
	# Assert
	assert_int(state.kills).is_equal(5)
	assert_int(state.rank).is_equal(1)
	assert_int(_spy.count("tower_ranked_up")).is_equal(1)
	assert_array((_spy.emissions["tower_ranked_up"] as Array)[0]).is_equal([4, 1])


func test_tower_veterancy_batched_deaths_are_credited() -> void:
	# Arrange
	var state: TowerMissionState = _place(2)
	var batch: Array[MonsterDiedEvent] = []
	for i: int in 15:
		batch.append(_death(2))
	# Act
	_ts._on_monsters_died_batch(batch)
	# Assert: thresholds 5 and 15 both crossed
	assert_int(state.rank).is_equal(2)
	assert_int(_spy.count("tower_ranked_up")).is_equal(2)


func test_tower_veterancy_non_tower_or_sold_tower_kills_credit_nobody() -> void:
	var state: TowerMissionState = _place(1)
	_ts._on_monster_died(_death(-1))  # hero kill
	_ts._on_monster_died(_death(99))  # tower no longer placed
	assert_int(state.kills).is_equal(0)
	assert_int(_spy.count("tower_ranked_up")).is_equal(0)


func test_tower_veterancy_batched_death_leaves_the_target_cache() -> void:
	_ts._monster_cache[7] = {"cell": Vector2i.ZERO, "hp": 1.0}
	var ev := MonsterDiedEvent.new()
	ev.entity_id = 7
	var batch: Array[MonsterDiedEvent] = [ev]
	_ts._on_monsters_died_batch(batch)
	assert_bool(_ts._monster_cache.has(7)).is_false()


func test_tower_veterancy_attack_speed_is_five_percent_per_rank() -> void:
	assert_float(TowerSystem.veterancy_attack_speed_multiplier(0)).is_equal_approx(1.0, 0.0001)
	assert_float(TowerSystem.veterancy_attack_speed_multiplier(3)).is_equal_approx(1.15, 0.0001)


func test_tower_veterancy_next_threshold_steps_then_stops_at_rank_three() -> void:
	assert_int(TowerSystem.veterancy_next_threshold(0)).is_equal(5)
	assert_int(TowerSystem.veterancy_next_threshold(5)).is_equal(15)
	assert_int(TowerSystem.veterancy_next_threshold(29)).is_equal(30)
	assert_int(TowerSystem.veterancy_next_threshold(30)).is_equal(-1)


func test_tower_veterancy_getters_read_the_placed_tower() -> void:
	# Arrange
	_place(7)
	# Act
	for i: int in 6:
		_ts._on_monster_died(_death(7))
	# Assert
	assert_int(_ts.get_kills(7)).is_equal(6)
	assert_int(_ts.get_rank(7)).is_equal(1)
	assert_int(_ts.get_kills(99)).is_equal(0)
	assert_int(_ts.get_rank(99)).is_equal(0)


func test_tower_veterancy_card_text_shows_stars_kills_bonus_and_next_rank() -> void:
	# Act
	var unranked: String = PlanningCluster.veterancy_text(0, 3)
	var ranked: String = PlanningCluster.veterancy_text(2, 17)
	var maxed: String = PlanningCluster.veterancy_text(3, 41)
	# Assert
	assert_str(unranked).contains("3 kills").contains("at 5")
	assert_str(ranked).contains("★★ ").contains("17 kills").contains("+16% dmg +10% spd").contains("Next rank at 30")
	assert_str(maxed).contains("★★★").contains("+24% dmg +15% spd").not_contains("Next")

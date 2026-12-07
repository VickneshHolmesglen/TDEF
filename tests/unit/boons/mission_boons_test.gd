## Between-wave boons (design/quick-specs/wave-boons-2026-12-07.md): MissionBoons
## offers 1 of 3 after each wave but the last, queues unpicked offers, applies
## stacks and pays the gold boons. Handlers are called directly (the node never
## enters the tree), so no other autoload subscriber reacts.
extends GdUnitTestSuite

var _boons: MissionBoons
var _spy: EventBusSpy


func before_test() -> void:
	_boons = MissionBoons.new()
	_boons.set_seed(7)
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.boon_offer_changed)
	_spy.watch(GEventBus.boon_picked)
	_spy.watch(GEventBus.resources_changed)
	_boons._on_wave_started(1, 5, 1.0)


func after_test() -> void:
	_spy.disconnect_all()
	_spy = null
	_boons.free()
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)


func _death(source: String) -> MonsterDiedEvent:
	var ev := MonsterDiedEvent.new()
	ev.kill_source = source
	return ev


func _gold_from(source: StringName) -> int:
	var total: int = 0
	for args: Array in _spy.emissions.get("resources_changed", []) as Array:
		if args[1] == source:
			total += args[0] as int
	return total


func test_mission_boons_wave_cleared_offers_three_distinct_boons() -> void:
	# Act
	_boons._on_wave_completed(1, 0, false)
	# Assert
	var offer: Array[StringName] = _boons.get_offer()
	assert_int(offer.size()).is_equal(3)
	for boon_id: StringName in offer:
		assert_bool(BoonCatalog.BOONS.has(boon_id)).is_true()
		assert_int(offer.count(boon_id)).is_equal(1)
	assert_int(_boons.get_pending()).is_equal(1)
	assert_int(_spy.count("boon_offer_changed")).is_equal(1)


func test_mission_boons_last_wave_offers_nothing() -> void:
	# Act
	_boons._on_wave_completed(5, 0, false)
	# Assert
	assert_array(_boons.get_offer()).is_empty()
	assert_int(_boons.get_pending()).is_equal(0)


func test_mission_boons_unpicked_offers_queue_and_open_in_turn() -> void:
	# Arrange
	_boons._on_wave_completed(1, 0, false)
	_boons._on_wave_completed(2, 0, false)
	assert_int(_boons.get_pending()).is_equal(2)
	var first: StringName = _boons.get_offer()[0]
	# Act
	assert_bool(_boons.pick(0)).is_true()
	# Assert
	assert_int(_boons.get_stacks(first)).is_equal(1)
	assert_int(_boons.get_pending()).is_equal(1)
	assert_int(_boons.get_offer().size()).is_equal(3)
	assert_array((_spy.emissions["boon_picked"] as Array)[0]).is_equal([first, 1])
	# Act: last pick closes the panel
	assert_bool(_boons.pick(2)).is_true()
	assert_array(_boons.get_offer()).is_empty()
	assert_bool(_boons.pick(0)).is_false()


func test_mission_boons_stacks_sum_into_tower_bonuses() -> void:
	# Arrange
	_boons.grant(&"sharpened_steel", BoonCatalog.COMMON, 2)
	_boons.grant(&"quick_hands", BoonCatalog.COMMON, 3)
	_boons.grant(&"eagle_eye", BoonCatalog.COMMON, 1)
	_boons.grant(&"keen_sight", BoonCatalog.COMMON, 2)
	# Assert
	assert_float(_boons.damage_mult()).is_equal_approx(1.24, 0.0001)
	assert_float(_boons.attack_speed_mult()).is_equal_approx(1.3, 0.0001)
	assert_int(_boons.range_bonus_cells()).is_equal(1)
	assert_float(_boons.crit_bonus()).is_equal_approx(0.1, 0.0001)


func test_mission_boons_capped_boons_leave_the_pool() -> void:
	# Arrange: every boon but war_chest at its cap
	for boon_id: StringName in BoonCatalog.ids():
		if boon_id != &"war_chest":
			_boons.grant(boon_id, BoonCatalog.COMMON, BoonCatalog.max_stacks(boon_id))
	# Act
	_boons.queue_offer()
	# Assert
	assert_array(_boons.get_offer()).is_equal([&"war_chest"])
	_boons.pick(0)
	_boons.queue_offer()
	_boons.pick(0)
	_boons.queue_offer()  # war_chest capped too: nothing left, queue dropped
	assert_array(_boons.get_offer()).is_empty()
	assert_int(_boons.get_pending()).is_equal(0)


func test_mission_boons_war_chest_pays_forty_gold_on_pick() -> void:
	# Arrange
	_boons._offer.assign([&"war_chest"])
	_boons._offer_rarity.assign([BoonCatalog.COMMON])
	_boons._pending = 1
	# Act
	_boons.pick(0)
	# Assert
	assert_int(_gold_from(MissionBoons.WAR_CHEST_SOURCE)).is_equal(40)


func test_mission_boons_bounty_pays_per_kill_but_not_wave_end_clears() -> void:
	# Arrange
	_boons.grant(&"bounty", BoonCatalog.COMMON, 2)
	# Act
	_boons._on_monster_died(_death("tower"))
	_boons._on_monsters_died_batch([_death("hero"), _death("wave_end")] as Array[MonsterDiedEvent])
	# Assert: 2 real kills x 2 gold
	assert_int(_gold_from(MissionBoons.BOUNTY_SOURCE)).is_equal(4)


func test_mission_boons_no_bounty_pays_nothing() -> void:
	# Act
	_boons._on_monster_died(_death("tower"))
	# Assert
	assert_int(_spy.count("resources_changed")).is_equal(0)


func test_mission_boons_mission_end_drops_open_offers() -> void:
	# Arrange
	_boons._on_wave_completed(1, 0, false)
	# Act
	_boons._on_mission_phase_changed("WAVE_ACTIVE", "DEFEAT", 0.0)
	# Assert
	assert_array(_boons.get_offer()).is_empty()
	assert_int(_boons.get_pending()).is_equal(0)


func test_mission_boons_launch_resets_picks() -> void:
	# Arrange
	_boons.grant(&"sharpened_steel", BoonCatalog.COMMON, 2)
	_boons._on_wave_completed(1, 0, false)
	# Act
	_boons._on_mission_launched("the_foothills", PackedStringArray(), 1)
	# Assert
	assert_float(_boons.damage_mult()).is_equal_approx(1.0, 0.0001)
	assert_int(_boons.get_pending()).is_equal(0)

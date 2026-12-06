## Between-wave boons slice 3 (design/quick-specs/wave-boons-2026-12-07.md):
## rarity per offered card (scales that pick), one free reroll per mission and
## the held-boon queries the HUD strip reads. Handlers are called directly; the
## boons node never enters the tree.
extends GdUnitTestSuite

var _boons: MissionBoons
var _spy: EventBusSpy


func before_test() -> void:
	_boons = MissionBoons.new()
	_boons.set_seed(11)
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.resources_changed)
	_boons._on_wave_started(1, 5, 1.0)


func after_test() -> void:
	_spy.disconnect_all()
	_spy = null
	_boons.free()
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)


func _take(boon_id: StringName, rarity: int) -> void:
	_boons._offer.assign([boon_id])
	_boons._offer_rarity.assign([rarity])
	_boons._pending = 1
	_boons.pick(0)


func test_boon_rarity_rolls_follow_the_weights() -> void:
	# Arrange
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var counts: Array[int] = [0, 0, 0]
	# Act
	for i: int in 10000:
		counts[BoonCatalog.roll_rarity(&"sharpened_steel", rng)] += 1
	# Assert: 70 / 24 / 6 %, within 2 points
	assert_int(counts[BoonCatalog.COMMON]).is_between(6800, 7200)
	assert_int(counts[BoonCatalog.RARE]).is_between(2200, 2600)
	assert_int(counts[BoonCatalog.EPIC]).is_between(400, 800)


func test_boon_rarity_whole_number_boons_are_always_common() -> void:
	# Arrange
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# Act / Assert
	for i: int in 200:
		assert_int(BoonCatalog.roll_rarity(&"eagle_eye", rng)).is_equal(BoonCatalog.COMMON)
		assert_int(BoonCatalog.roll_rarity(&"bounty", rng)).is_equal(BoonCatalog.COMMON)


func test_boon_rarity_scales_the_pick_value() -> void:
	# Act
	_take(&"sharpened_steel", BoonCatalog.RARE)
	_take(&"sharpened_steel", BoonCatalog.EPIC)
	# Assert: 1 + 0.18 + 0.24, still two stacks toward the cap
	assert_float(_boons.damage_mult()).is_equal_approx(1.42, 0.0001)
	assert_int(_boons.get_stacks(&"sharpened_steel")).is_equal(2)
	assert_float(_boons.boon_total(&"sharpened_steel")).is_equal_approx(0.42, 0.0001)


func test_boon_rarity_epic_war_chest_pays_eighty_gold() -> void:
	# Act
	_take(&"war_chest", BoonCatalog.EPIC)
	# Assert
	var total: int = 0
	for args: Array in _spy.emissions.get("resources_changed", []) as Array:
		if args[1] == MissionBoons.WAR_CHEST_SOURCE:
			total += args[0] as int
	assert_int(total).is_equal(80)


func test_boon_rarity_offer_has_one_rarity_per_card() -> void:
	# Act
	_boons.queue_offer()
	# Assert
	assert_int(_boons.get_offer_rarities().size()).is_equal(_boons.get_offer().size())


func test_boon_reroll_once_per_mission_then_refused() -> void:
	# Arrange
	_boons.queue_offer()
	# Act
	var first: bool = _boons.reroll()
	var second: bool = _boons.reroll()
	# Assert
	assert_bool(first).is_true()
	assert_bool(second).is_false()
	assert_int(_boons.get_offer().size()).is_equal(3)
	assert_int(_boons.get_pending()).is_equal(1)
	assert_int(_boons.get_rerolls_left()).is_equal(0)


func test_boon_reroll_needs_an_open_offer() -> void:
	# Act / Assert
	assert_bool(_boons.reroll()).is_false()
	assert_int(_boons.get_rerolls_left()).is_equal(MissionBoons.FREE_REROLLS)


func test_boon_reroll_comes_back_on_launch() -> void:
	# Arrange
	_boons.queue_offer()
	_boons.reroll()
	_take(&"quick_hands", BoonCatalog.RARE)
	# Act
	_boons._on_mission_launched("the_gap", PackedStringArray(), 0)
	# Assert
	assert_int(_boons.get_rerolls_left()).is_equal(MissionBoons.FREE_REROLLS)
	assert_array(_boons.get_held()).is_empty()
	assert_float(_boons.attack_speed_mult()).is_equal(1.0)


func test_boon_held_lists_boons_in_pick_order() -> void:
	# Act
	_take(&"bounty", BoonCatalog.COMMON)
	_take(&"keen_sight", BoonCatalog.RARE)
	_take(&"bounty", BoonCatalog.COMMON)
	# Assert
	assert_array(_boons.get_held()).is_equal([&"bounty", &"keen_sight"])


func test_boon_describe_fills_in_the_scaled_value() -> void:
	# Act / Assert
	assert_str(BoonCatalog.describe(&"sharpened_steel", BoonCatalog.scaled_value(&"sharpened_steel", BoonCatalog.RARE))) \
		.is_equal("All towers deal +18% damage")
	assert_str(BoonCatalog.describe(&"keen_sight", 0.075)).is_equal("All towers gain +7.5% crit chance")
	assert_str(BoonCatalog.describe(&"war_chest", 80.0)).is_equal("Gain 80 gold now")

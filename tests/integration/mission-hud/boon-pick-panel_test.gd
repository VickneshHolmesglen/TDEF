## Between-wave boons (design/quick-specs/wave-boons-2026-12-07.md): the HUD's
## BoonPickPanel shows the open offer as three cards; clicking one picks it.
extends GdUnitTestSuite

var _boons: MissionBoons
var _panel: BoonPickPanel


func before_test() -> void:
	_boons = auto_free(MissionBoons.new()) as MissionBoons
	add_child(_boons)
	_boons.set_seed(3)
	_boons._on_wave_started(1, 5, 1.0)
	_panel = auto_free(BoonPickPanel.new()) as BoonPickPanel
	add_child(_panel)


func after_test() -> void:
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)


func test_boon_pick_panel_shows_three_cards_for_an_offer() -> void:
	# Act
	_boons.queue_offer()
	# Assert
	assert_bool(_panel.visible).is_true()
	assert_int(_panel.get_card_count()).is_equal(3)


func test_boon_pick_panel_card_press_picks_and_hides() -> void:
	# Arrange
	_boons.queue_offer()
	var second: StringName = _boons.get_offer()[1]
	# Act
	_panel.press_card(1)
	await get_tree().process_frame
	# Assert
	assert_int(_boons.get_stacks(second)).is_equal(1)
	assert_bool(_panel.visible).is_false()


func test_boon_pick_panel_reroll_button_spends_the_free_reroll() -> void:
	# Arrange
	_boons.queue_offer()
	# Act
	_panel.press_reroll()
	# Assert
	assert_int(_boons.get_rerolls_left()).is_equal(0)
	assert_int(_panel.get_card_count()).is_equal(3)
	assert_bool(_panel.can_reroll()).is_false()


func test_boon_pick_panel_rare_card_shows_a_rarity_tag() -> void:
	# Arrange
	_boons._offer.assign([&"sharpened_steel", &"quick_hands"])
	_boons._offer_rarity.assign([BoonCatalog.RARE, BoonCatalog.COMMON])
	_boons._pending = 1
	# Act
	_boons._emit_offer()
	# Assert
	assert_object(_panel.find_child("Card0", true, false).find_child("Rarity", true, false)).is_not_null()
	assert_object(_panel.find_child("Card1", true, false).find_child("Rarity", true, false)).is_null()


func test_active_boons_strip_explains_daily_twists_until_the_first_boon() -> void:
	# Arrange
	var strip := auto_free(ActiveBoonsStrip.new()) as ActiveBoonsStrip
	add_child(strip)
	# Act
	_boons._on_mission_launched("the_gap", PackedStringArray(["stampede", "long_watch"]), 1)
	# Assert
	assert_bool(strip.visible).is_true()
	assert_str(strip.get_chip_texts()[0]).contains(tr("TWIST_STAMPEDE_DESC"))
	_boons.queue_offer()
	_boons.pick(0)
	assert_str(strip.get_chip_texts()[1]).is_equal(tr("TWIST_LONG_WATCH_NAME"))
	assert_int(strip.get_chip_texts().size()).is_equal(3)


func test_active_boons_strip_lists_held_boons_while_no_offer_is_open() -> void:
	# Arrange
	var strip := auto_free(ActiveBoonsStrip.new()) as ActiveBoonsStrip
	add_child(strip)
	_boons.grant(&"sharpened_steel", BoonCatalog.COMMON, 2)
	_boons.grant(&"bounty")
	# Act: an offer opens (strip hides), then is picked (strip shows)
	_boons.queue_offer()
	var hidden_during_offer: bool = not strip.visible
	var picked: StringName = _boons.get_offer()[0]
	_boons.pick(0)
	# Assert
	assert_bool(hidden_during_offer).is_true()
	assert_bool(strip.visible).is_true()
	var texts: PackedStringArray = strip.get_chip_texts()
	assert_str(texts[0]).is_equal("Sharpened Steel x2" if picked != &"sharpened_steel" else "Sharpened Steel x3")
	assert_bool(texts.size() >= 2).is_true()

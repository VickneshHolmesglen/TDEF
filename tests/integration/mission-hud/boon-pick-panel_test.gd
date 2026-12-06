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

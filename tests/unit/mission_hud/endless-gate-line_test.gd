extends GdUnitTestSuite
## Endless mode HUD (design/quick-specs/endless-mode-2026-12-24.md): the gate line.


func test_endless_gate_line_shows_only_in_endless_and_follows_the_gate() -> void:
	var line: EndlessGateLine = auto_free(EndlessGateLine.new())
	add_child(line)
	line._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_bool(line.visible).is_false()
	line._on_mission_launched("the_gap", PackedStringArray([EndlessWaves.MODIFIER_ID]), 1)
	assert_bool(line.visible).is_true()
	assert_float(line._bar.value).is_equal(25.0)
	line._on_endless_gate_changed(7, 25)
	assert_float(line._bar.value).is_equal(7.0)
	assert_that(line._fill.modulate_color).is_equal(EndlessGateLine.WEAK_COLOR)

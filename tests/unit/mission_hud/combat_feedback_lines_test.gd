extends GdUnitTestSuite

## Hero panel feedback: combo pips on the stance line and the Arcane Surge line.


func test_combo_pips_count_landed_blows_and_start_over_after_the_third() -> void:
	var line: StanceLine = auto_free(StanceLine.new())
	add_child(line)
	line._on_combo_struck(0, Vector2.ZERO, 0.0)
	assert_int(line.get_landed()).is_equal(1)
	line._on_bolt_shot(1, Vector2.ZERO, Vector2.ZERO)
	assert_int(line.get_landed()).is_equal(2)
	line._on_combo_struck(2, Vector2.ZERO, 0.0)
	assert_int(line.get_landed()).is_equal(0)


func test_combo_pips_empty_when_the_hold_runs_out_or_the_stance_changes() -> void:
	var line: StanceLine = auto_free(StanceLine.new())
	add_child(line)
	line._on_combo_struck(0, Vector2.ZERO, 0.0)
	line._process(HeroTuning.load_default().combo_hold_s + 0.1)
	assert_int(line.get_landed()).is_equal(0)
	line._on_combo_struck(1, Vector2.ZERO, 0.0)
	line._on_hero_stance_changed(true, 100.0, true)
	assert_int(line.get_landed()).is_equal(0)


func test_surge_line_shows_only_while_the_surge_lasts() -> void:
	var line: SurgeLine = auto_free(SurgeLine.new())
	add_child(line)
	assert_bool(line.visible).is_false()
	line._on_surge_changed(0.2, 10.0)
	assert_bool(line.visible).is_true()
	assert_str(line.text).contains("20")
	line._tick(10.1)
	assert_bool(line.visible).is_false()

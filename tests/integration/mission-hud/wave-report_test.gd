extends GdUnitTestSuite

## Wave report (design/quick-specs/wave-report-2026-11-05.md): post-wave
## per-tower breakdown fed by tower_wave_summary. Handlers are called directly
## so no other autoload subscriber reacts.

var _report: WaveReport


func before_test() -> void:
	_report = WaveReport.new()
	add_child(_report)


func after_test() -> void:
	if is_instance_valid(_report):
		remove_child(_report)
		_report.free()


func _summary(tower_id: int, damage: float, shots: int, idle: int, pulses: int = 0) -> TowerWaveSummary:
	var s := TowerWaveSummary.new()
	s.tower_id = tower_id
	s.damage_dealt = damage
	s.shots_fired = shots
	s.idle_ticks = idle
	s.aura_applications_this_wave = pulses
	return s


func _place(tower_id: int, weapon: String, archetype: String) -> void:
	var p := TowerPlacedEvent.new()
	p.tower_id = tower_id
	p.weapon_component_id = weapon
	p.archetype = archetype
	_report._on_tower_placed(p)


func _death(killer: int) -> MonsterDiedEvent:
	var d := MonsterDiedEvent.new()
	d.killer_tower_id = killer
	return d


func test_wave_report_rows_sort_by_damage_with_share_and_idle() -> void:
	# Arrange
	var summaries: Array[TowerWaveSummary] = [_summary(1, 100.0, 10, 10), _summary(2, 300.0, 30, 0)]
	var towers: Dictionary = {1: {&"name": "Arrow", &"archetype": "ranged", &"rank": 0}}
	# Act
	var rows: Array[Dictionary] = WaveReport.build_rows(summaries, towers, {2: 4})
	# Assert
	assert_int(int(rows[0][&"tower_id"])).is_equal(2)
	assert_float(float(rows[0][&"share"])).is_equal_approx(0.75, 0.0001)
	assert_int(int(rows[0][&"kills"])).is_equal(4)
	assert_str(String(rows[0][&"name"])).is_equal("#2")
	assert_float(float(rows[1][&"idle_ratio"])).is_equal_approx(0.5, 0.0001)
	assert_str(String(rows[1][&"name"])).is_equal("Arrow")


func test_wave_report_support_tower_reports_pulses() -> void:
	var summaries: Array[TowerWaveSummary] = [_summary(5, 0.0, 0, 0, 7)]
	var rows: Array[Dictionary] = WaveReport.build_rows(summaries, {}, {})
	assert_bool(bool(rows[0][&"support"])).is_true()
	assert_int(int(rows[0][&"pulses"])).is_equal(7)
	assert_float(float(rows[0][&"share"])).is_equal(0.0)


func test_wave_report_weapon_display_name() -> void:
	assert_str(WaveReport.weapon_display_name("weap_frost_bolt")).is_equal("Frost Bolt")
	assert_str(WaveReport.weapon_display_name("")).is_equal("?")


func test_wave_report_counts_single_and_batched_kills_and_resets_per_wave() -> void:
	# Arrange
	_place(3, "weap_arrow", "ranged")
	_report._on_wave_started(1, 5, 1.0)
	# Act
	_report._on_monster_died(_death(3))
	var batch: Array[MonsterDiedEvent] = [_death(3), _death(-1), _death(3)]
	_report._on_monsters_died_batch(batch)
	# Assert
	assert_int(int(_report._kills.get(3, 0))).is_equal(3)
	_report._on_wave_started(2, 5, 1.0)
	assert_bool(_report._kills.is_empty()).is_true()


func test_wave_report_shows_after_wave_and_hides_on_next_wave_and_outcome() -> void:
	# Arrange
	_place(1, "weap_arrow", "ranged")
	_report._on_wave_started(2, 5, 1.0)
	_report._on_tower_wave_summary(_summary(1, 50.0, 5, 1))
	# Act
	_report._on_wave_completed(2, 0, false)
	await await_idle_frame()
	# Assert
	assert_bool(_report.visible).is_true()
	assert_str(_report._title.text).contains("2")
	_report._on_wave_started(3, 5, 1.0)
	assert_bool(_report.visible).is_false()
	_report.show_report()
	_report._on_mission_phase_changed("INTERMISSION", "MISSION_COMPLETE", 0.0)
	assert_bool(_report.visible).is_false()


func test_wave_report_gives_way_to_the_line_on_a_selected_towers_card() -> void:
	GEventBus.tower_holds_shown.emit("Crew: +1 range")
	assert_bool(_report.get_panel().visible).is_false()
	GEventBus.tower_holds_shown.emit("")
	assert_bool(_report.get_panel().visible).is_true()


func test_wave_report_caps_rows_and_hides_when_empty() -> void:
	# Arrange
	for i: int in 10:
		_report._on_tower_wave_summary(_summary(i, float(i + 1), 1, 0))
	# Act
	_report.show_report()
	await await_idle_frame()
	# Assert: 8 rows + "+2 more".
	assert_int(_report._rows.get_child_count()).is_equal(WaveReport.MAX_ROWS + 1)
	_report._summaries.clear()
	_report.show_report()
	assert_bool(_report.visible).is_false()


func test_wave_report_rank_up_is_recorded() -> void:
	_place(4, "weap_cannon", "physical")
	_report._on_tower_ranked_up(4, 2)
	assert_int(int(_report._towers[4][&"rank"])).is_equal(2)


func test_wave_report_prefers_blueprint_display_name() -> void:
	var p := TowerPlacedEvent.new()
	p.tower_id = 9
	p.weapon_component_id = "weap_arcane_t3"
	p.display_name = "Arcane Lance"
	_report._on_tower_placed(p)
	assert_str(String(_report._towers[9][&"name"])).is_equal("Arcane Lance")


func _place_at(tower_id: int, pos: Vector2) -> void:
	var p := TowerPlacedEvent.new()
	p.tower_id = tower_id
	p.weapon_component_id = "weap_arrow"
	p.archetype = "ranged"
	p.display_name = "Arrow"
	p.world_position = pos
	_report._on_tower_placed(p)


func test_wave_report_numbers_rows_and_marks_each_tower_in_world() -> void:
	# Arrange: two same-named towers, tower 2 out-damages tower 1
	_place_at(1, Vector2(100.0, 200.0))
	_place_at(2, Vector2(400.0, 200.0))
	_report._on_tower_wave_summary(_summary(1, 10.0, 1, 0))
	_report._on_tower_wave_summary(_summary(2, 90.0, 9, 0))
	# Act
	_report.show_report()
	# Assert: marker "1" sits over tower 2 (top row), "2" over tower 1
	assert_int(_report._marker_items.size()).is_equal(2)
	var first: Label = _report._marker_items[0][0]
	assert_str(first.text).is_equal("1")
	assert_vector(_report._marker_items[0][1]).is_equal(Vector2(400.0, 200.0))
	var canvas: Transform2D = _report.get_viewport().get_canvas_transform()
	var expected: Vector2 = canvas * (Vector2(400.0, 200.0) + WaveReport.MARKER_WORLD_OFFSET) - first.size * 0.5
	assert_vector(first.position).is_equal_approx(expected, Vector2(0.01, 0.01))
	assert_bool(_report.is_processing()).is_true()
	# Hidden with the report
	_report._on_wave_started(3, 5, 1.0)
	assert_bool(_report.is_processing()).is_false()


func test_wave_report_sold_tower_keeps_row_but_loses_marker() -> void:
	# Arrange
	_place_at(5, Vector2(64.0, 64.0))
	_report._on_tower_wave_summary(_summary(5, 20.0, 2, 0))
	# Act
	_report._on_tower_removed(5, Vector2i.ZERO, "ranged", "")
	_report.show_report()
	# Assert
	assert_int(_report._rows.get_child_count()).is_equal(1)
	assert_bool(_report._marker_items.is_empty()).is_true()


func test_wave_report_panel_position_right_aligned_above_bottom_and_clamped_to_top() -> void:
	# Arrange
	var panel_size := Vector2(400.0, 140.0)
	# Act
	var free_fit: Vector2 = WaveReport.panel_position(panel_size, 1280.0, 262.0, 517.0)
	var clamped: Vector2 = WaveReport.panel_position(Vector2(400.0, 300.0), 1280.0, 262.0, 517.0)
	# Assert
	assert_vector(free_fit).is_equal(Vector2(1280.0 - WaveReport.RIGHT_MARGIN - 400.0, 377.0))
	assert_float(clamped.y).is_equal(262.0)


func test_wave_report_sits_right_between_status_column_and_next_wave_card() -> void:
	# Arrange: a status column at the top right and a Next Wave card lower down,
	# laid out like the 720p mission HUD.
	_report.size = Vector2(1280.0, 720.0)
	var column := Control.new()
	column.position = Vector2(1128.0, 8.0)
	column.size = Vector2(144.0, 246.0)
	add_child(column)
	var card := Control.new()
	card.position = Vector2(1128.0, 525.0)
	card.size = Vector2(144.0, 91.0)
	card.add_to_group(PlanningCluster.NEXT_WAVE_CARD_GROUP)
	add_child(card)
	_report.right_column = column
	_place(1, "weap_arrow", "ranged")
	_report._on_tower_wave_summary(_summary(1, 50.0, 5, 1))
	# Act
	_report.show_report()
	await await_idle_frame()
	_report.layout_panel()
	# Assert: right edge at the screen inset, bottom just above the card, below the column, never on the left half.
	var rect: Rect2 = (_report.get_node("Panel") as Control).get_global_rect()
	assert_float(rect.end.x).is_equal_approx(1280.0 - WaveReport.RIGHT_MARGIN, 0.5)
	assert_float(rect.end.y).is_equal_approx(525.0 - WaveReport.STACK_GAP, 0.5)
	assert_bool(rect.position.y >= 254.0 + WaveReport.STACK_GAP - 0.5).is_true()
	assert_bool(rect.position.x > 640.0).is_true()
	column.free()
	card.free()


func test_wave_report_too_tall_for_the_column_moves_beside_it_and_stays_on_screen() -> void:
	# Arrange: a long loot list leaves no room above the Next Wave card.
	_report.size = Vector2(1280.0, 720.0)
	var column := Control.new()
	column.position = Vector2(1128.0, 8.0)
	column.size = Vector2(144.0, 520.0)
	add_child(column)
	_report.right_column = column
	for id: int in range(1, 11):
		_place(id, "weap_arrow", "ranged")
		_report._on_tower_wave_summary(_summary(id, 50.0 * id, 5, 1))
	# Act
	_report.show_report()
	_report.layout_panel()
	# Assert: clear of the column and of the screen edges.
	var rect: Rect2 = (_report.get_node("Panel") as Control).get_global_rect()
	assert_bool(rect.intersects(column.get_global_rect())).is_false()
	assert_bool(Rect2(0.0, 0.0, 1280.0, 720.0).encloses(rect)).is_true()
	assert_bool(rect.position.x > 640.0).is_true()
	column.free()


func test_wave_report_mission_totals_accumulate_across_waves_and_reset_on_scout() -> void:
	# Arrange
	_place(1, "weap_arrow", "ranged")
	_report._on_wave_started(1, 5, 1.0)
	_report._on_tower_wave_summary(_summary(1, 40.0, 4, 0))
	_report._on_monster_died(_death(1))
	# Act: a second wave adds to the mission totals but not the wave's.
	_report._on_wave_started(2, 5, 1.0)
	_report._on_tower_wave_summary(_summary(1, 60.0, 6, 0))
	var batch: Array[MonsterDiedEvent] = [_death(1), _death(1)]
	_report._on_monsters_died_batch(batch)
	var rows: Array[Dictionary] = WaveReport.build_rows(_report._summaries, _report._towers,
		_report._kills, _report._mission_damage, _report._mission_kills)
	# Assert
	assert_int(int(rows[0][&"kills"])).is_equal(2)
	assert_int(int(rows[0][&"total_kills"])).is_equal(3)
	assert_float(float(rows[0][&"damage"])).is_equal_approx(60.0, 0.001)
	assert_float(float(rows[0][&"total_damage"])).is_equal_approx(100.0, 0.001)
	_report._on_mission_phase_changed("DEFEAT", "SCOUT", 0.0)
	assert_bool(_report._mission_damage.is_empty()).is_true()
	assert_bool(_report._mission_kills.is_empty()).is_true()


func test_wave_report_mission_best_picks_most_damage_and_keeps_sold_towers() -> void:
	# Arrange
	var towers: Dictionary = {1: {&"name": "Arrow"}}
	# Act
	var best: Dictionary = WaveReport.mission_best({1: 50.0, 2: 80.0}, {1: 9, 2: 6}, towers)
	var tie: Dictionary = WaveReport.mission_best({3: 10.0, 1: 10.0}, {}, towers)
	# Assert: tower 2 was sold (no record) but still wins on damage.
	assert_int(int(best[&"tower_id"])).is_equal(2)
	assert_str(String(best[&"name"])).is_equal("#2")
	assert_int(int(best[&"kills"])).is_equal(6)
	assert_int(int(tie[&"tower_id"])).is_equal(1)
	assert_str(String(tie[&"name"])).is_equal("Arrow")
	assert_bool(WaveReport.mission_best({}, {}, towers).is_empty()).is_true()
	assert_bool(WaveReport.mission_best({4: 0.0}, {}, towers).is_empty()).is_true()


func test_wave_report_kills_text_adds_mission_total_only_when_it_differs() -> void:
	assert_str(WaveReport.kills_text(4, 4)).is_equal("4 kills")
	assert_str(WaveReport.kills_text(4, 23)).is_equal("4 kills (23)")


func test_wave_report_mission_best_footer_shows_from_wave_two() -> void:
	# Arrange
	_place(1, "weap_arrow", "ranged")
	_report._on_wave_started(1, 5, 1.0)
	_report._on_tower_wave_summary(_summary(1, 40.0, 4, 0))
	# Act
	_report.show_report()
	# Assert: wave 1 would just repeat the top row.
	assert_bool(_report._best.visible).is_false()
	_report._on_wave_started(2, 5, 1.0)
	_report._on_tower_wave_summary(_summary(1, 60.0, 6, 0))
	_report.show_report()
	assert_bool(_report._best.visible).is_true()
	assert_str(_report._best.text).contains("Arrow").contains("100")

## The one-time tips of FirstMissionHints (2027-01-02). Handlers are called directly:
## real phase events reach every autoload.
extends GdUnitTestSuite

var _hints: FirstMissionHints


func before_test() -> void:
	FirstMissionHints.reset_completed()
	FirstMissionHints.mark_completed()
	_hints = _make()


func after_test() -> void:
	FirstMissionHints.reset_completed()


func _make() -> FirstMissionHints:
	var hints: FirstMissionHints = auto_free(FirstMissionHints.new())
	add_child(hints)
	return hints


func _phase(hints: FirstMissionHints, phase: String) -> void:
	hints._on_mission_phase_changed("", phase, 0.0)


func _offer(ids: Array[StringName]) -> void:
	_hints._on_boon_offer_changed(ids, ids.size())


func test_a_tip_shows_once_per_install() -> void:
	_phase(_hints, "WAVE_ACTIVE")
	_hints._on_tower_damaged(1, 5.0, 10.0, 20.0)
	assert_str(_hints.get_tip()).is_equal("REPAIR")
	var later: FirstMissionHints = _make()
	_phase(later, "WAVE_ACTIVE")
	later._on_tower_damaged(1, 5.0, 10.0, 20.0)
	assert_str(later.get_tip()).is_empty()


func test_tips_take_turns_and_the_hurt_hero_goes_first() -> void:
	_phase(_hints, "WAVE_ACTIVE")
	_hints._on_tower_placed(TowerPlacedEvent.new())
	_hints._on_wave_started(2, 8, 1.0)
	assert_str(_hints.get_tip()).is_equal("OVERCHARGE")
	_hints._on_tower_damaged(1, 5.0, 10.0, 20.0)
	_hints._on_hero_health_changed(200.0, 500.0)
	assert_str(_hints.get_tip()).is_equal("OVERCHARGE")
	_hints._animate_out()
	await get_tree().create_timer(FirstMissionHints.FADE_SECONDS + 0.2).timeout
	assert_str(_hints.get_tip()).is_equal("HERO_LOW")


func test_tips_leave_with_their_phase_and_unseen_ones_keep_for_later() -> void:
	_phase(_hints, "WAVE_ACTIVE")
	_hints._on_hero_health_changed(200.0, 500.0)
	_hints._on_tower_damaged(1, 5.0, 10.0, 20.0)
	_phase(_hints, "INTERMISSION")
	assert_str(_hints.get_tip()).is_empty()
	assert_array(_hints._waiting).is_empty()
	assert_bool(FirstMissionHints.is_tip_shown(&"HERO_LOW")).is_true()
	assert_bool(FirstMissionHints.is_tip_shown(&"REPAIR")).is_false()


func test_boon_tip_waits_for_the_break_and_goes_when_a_boon_is_picked() -> void:
	_phase(_hints, "WAVE_ACTIVE")
	_offer([&"a", &"b"])
	assert_str(_hints.get_tip()).is_empty()
	_phase(_hints, "INTERMISSION")
	assert_str(_hints.get_tip()).is_equal("BOON")
	_offer([])
	assert_str(_hints.get_tip()).is_empty()


func test_later_tips_wait_for_the_second_wave() -> void:
	_phase(_hints, "WAVE_ACTIVE")
	_hints._on_tower_placed(TowerPlacedEvent.new())
	_hints._on_wave_started(1, 8, 1.0)
	_hints._on_wave_completed(1, 0, false)
	assert_array(_hints._waiting).is_empty()
	_hints._on_wave_completed(2, 0, false)
	assert_array(_hints._waiting).contains_exactly([&"PACE"])


func test_the_text_follows_the_gamepad() -> void:
	_phase(_hints, "WAVE_ACTIVE")
	_hints._on_tower_damaged(1, 5.0, 10.0, 20.0)
	assert_str(_hints._body.text).is_equal(tr("TIP_REPAIR_BODY"))
	_hints._input(InputEventJoypadButton.new())
	assert_str(_hints._body.text).is_equal(tr("TIP_REPAIR_BODY_PAD"))
	_hints._input(InputEventKey.new())
	assert_str(_hints._body.text).is_equal(tr("TIP_REPAIR_BODY"))
	assert_str(FirstMissionHints.body_key(&"TIP_BOON_BODY", true)).is_equal("TIP_BOON_BODY")


func test_show_again_brings_tips_and_basics_back() -> void:
	FirstMissionHints.mark_tip_shown(&"REPAIR")
	_hints = _make()
	FirstMissionHints.show_again(get_tree())
	assert_bool(FirstMissionHints.is_completed()).is_false()
	_phase(_hints, "WAVE_ACTIVE")
	_hints._on_tower_damaged(1, 5.0, 10.0, 20.0)
	assert_str(_hints.get_tip()).is_equal("REPAIR")
	_phase(_hints, "SCOUT")
	assert_int(_hints.get_step()).is_equal(FirstMissionHints.Step.BUILD)


func test_the_card_stands_above_what_shares_its_place() -> void:
	var cards: Control = auto_free(Control.new())
	cards.position = Vector2(300.0, 400.0)
	cards.size = Vector2(600.0, 100.0)
	add_child(cards)
	_hints.neighbours = [cards]
	_phase(_hints, "WAVE_ACTIVE")
	_hints._on_tower_damaged(1, 5.0, 10.0, 20.0)
	_hints._slide = 0.0
	_hints._place()
	assert_float(_hints.get_rect().end.y).is_equal_approx(400.0 - FirstMissionHints.STACK_GAP, 1.0)
	var report: Control = auto_free(Control.new())
	report.position = Vector2(780.0, 200.0)
	add_child(report)
	_hints.right_neighbour = report
	_hints._place()
	assert_float(_hints.get_rect().end.x).is_equal_approx(780.0 - FirstMissionHints.STACK_GAP, 1.0)


func test_every_tip_has_its_texts() -> void:
	for tip: StringName in FirstMissionHints.TIPS:
		for key: StringName in FirstMissionHints.tip_keys(tip):
			assert_str(tr(key)).is_not_equal(String(key))

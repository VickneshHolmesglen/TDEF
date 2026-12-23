extends GdUnitTestSuite

## Overcharge (auto-improve 2026-12-12): during a wave a click on a tower
## spends gold for OVERCHARGE_DURATION seconds of double fire rate, then the
## tower cools down; refusals say why; wave end clears it. Plus the crown glow.

const Combat = preload("res://tests/unit/tower/tower_combat_test.gd")
const Spec = preload("res://tests/unit/tower/tower_specialization_test.gd")

var _ts: TowerSystem
var _tower_id: int = -1
var _denied: Array = []
var _overcharged: Array = []


func before_test() -> void:
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)
	_ts = TowerSystem.new()
	_ts._grid = Combat._StubGrid.new()
	_ts._pathfinding = Combat._StubPath.new()
	var spec: GdUnitTestSuite = Spec.new()
	var data: TowerBlueprintData = spec._make_data("physical", "weap_bulwark_t2", "BALLISTIC")
	spec.free()
	_ts._tower_table[data.tower_id] = data
	GEventBus.resources_changed.emit(1000, &"test_setup")
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	_ts.place_tower(data.tower_id, Vector2i(0, 0))
	_tower_id = _ts.placed_towers.keys()[0] as int
	_denied.clear()
	_overcharged.clear()
	GEventBus.tower_overcharge_denied.connect(_on_denied)
	GEventBus.tower_overcharged.connect(_on_overcharged)


func after_test() -> void:
	GEventBus.tower_overcharge_denied.disconnect(_on_denied)
	GEventBus.tower_overcharged.disconnect(_on_overcharged)
	_ts.free()
	_ts = null
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)


func _on_denied(tower_id: int, reason: StringName, _cooldown: float, _cost: int) -> void:
	_denied.append([tower_id, reason])


func _on_overcharged(tower_id: int, duration: float) -> void:
	_overcharged.append([tower_id, duration])


func _state() -> TowerMissionState:
	return _ts.placed_towers[_tower_id] as TowerMissionState


func test_overcharge_cost_is_quarter_of_price_with_floor() -> void:
	# 100-gold tower -> 25 gold.
	assert_int(_ts.overcharge_cost(_tower_id)).is_equal(25)
	_state().placement_cost = 4
	assert_int(_ts.overcharge_cost(_tower_id)).is_equal(TowerSystem.OVERCHARGE_MIN_COST)
	assert_int(_ts.overcharge_cost(999)).is_equal(0)


func test_overcharge_refused_between_waves() -> void:
	var result: StringName = _ts.overcharge_tower(_tower_id)
	assert_str(result).is_equal(TowerSystem.OVERCHARGE_NOT_IN_WAVE)
	assert_bool(_ts.is_overcharged(_tower_id)).is_false()
	assert_array(_denied).is_equal([[_tower_id, TowerSystem.OVERCHARGE_NOT_IN_WAVE]])


func test_overcharge_in_wave_charges_gold_and_starts_timers() -> void:
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	var before: int = GMissionEconomy.get_gold_balance()
	_state().attack_timer_remaining = 0.8
	var result: StringName = _ts.overcharge_tower(_tower_id)
	assert_str(result).is_equal(TowerSystem.OVERCHARGE_OK)
	assert_int(GMissionEconomy.get_gold_balance()).is_equal(before - 25)
	assert_bool(_ts.is_overcharged(_tower_id)).is_true()
	assert_float(_ts.overcharge_cooldown_remaining(_tower_id)).is_equal(TowerSystem.OVERCHARGE_COOLDOWN)
	assert_float(_state().attack_timer_remaining).is_equal_approx(0.4, 0.0001)
	assert_array(_overcharged).is_equal([[_tower_id, TowerSystem.OVERCHARGE_DURATION]])


func test_overcharge_cooldown_refuses_second_click() -> void:
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	_ts.overcharge_tower(_tower_id)
	var before: int = GMissionEconomy.get_gold_balance()
	assert_str(_ts.overcharge_tower(_tower_id)).is_equal(TowerSystem.OVERCHARGE_COOLING)
	assert_int(GMissionEconomy.get_gold_balance()).is_equal(before)


func test_overcharge_refused_without_gold() -> void:
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	GEventBus.resources_changed.emit(-GMissionEconomy.get_gold_balance() + 10, &"test_drain")
	assert_str(_ts.overcharge_tower(_tower_id)).is_equal(TowerSystem.OVERCHARGE_NO_GOLD)
	assert_bool(_ts.is_overcharged(_tower_id)).is_false()


func test_overcharge_doubles_attack_rate_then_expires() -> void:
	# attack_speed 1.0: while overcharged the next interval is 0.5 s.
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	_ts.overcharge_tower(_tower_id)
	_state().attack_timer_remaining = 0.0
	_ts._tick_combat(0.01)
	assert_float(_state().attack_timer_remaining).is_equal_approx(0.49, 0.0001)
	_ts._tick_combat(TowerSystem.OVERCHARGE_DURATION)
	assert_bool(_ts.is_overcharged(_tower_id)).is_false()
	_state().attack_timer_remaining = 0.0
	_ts._tick_combat(0.01)
	assert_float(_state().attack_timer_remaining).is_equal_approx(0.99, 0.0001)
	assert_float(_ts.overcharge_cooldown_remaining(_tower_id)) \
			.is_equal_approx(TowerSystem.OVERCHARGE_COOLDOWN - TowerSystem.OVERCHARGE_DURATION - 0.02, 0.0001)


func test_overcharge_cleared_at_wave_end() -> void:
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	_ts.overcharge_tower(_tower_id)
	_ts._on_wave_completed(1, 0, false)
	assert_bool(_ts.is_overcharged(_tower_id)).is_false()
	assert_float(_ts.overcharge_cooldown_remaining(_tower_id)).is_equal(0.0)


func test_overcharge_glow_pops_counts_down_and_frees() -> void:
	var glow := TowerOverchargeGlow.new()
	glow.setup(1.0)
	add_child(glow)
	assert_float(TowerOverchargeGlow.pop_scale(0.0, true)).is_equal_approx(0.4, 0.001)
	assert_float(TowerOverchargeGlow.pop_scale(TowerOverchargeGlow.POP_SECONDS * 0.6, true)) \
			.is_equal_approx(TowerOverchargeGlow.POP_PEAK, 0.001)
	assert_float(TowerOverchargeGlow.pop_scale(0.0, false)).is_equal(1.0)
	glow._process(0.5)
	assert_float(glow.remaining_fraction()).is_equal_approx(0.5, 0.001)
	glow._process(0.6)
	assert_bool(glow.is_queued_for_deletion()).is_true()


func test_overcharge_note_rises_and_frees_itself() -> void:
	var host := Node2D.new()
	add_child(host)
	var note: Label = TowerOverchargeGlow.spawn_note(host, Vector2(0, -60), "Ready in 12s")
	assert_str(note.text).is_equal("Ready in 12s")
	assert_object(note.get_parent()).is_same(host)
	host.queue_free()


func test_overcharge_cue_and_strings_exist() -> void:
	var cue_map: Resource = load("res://assets/data/audio/audio_cue_map.tres")
	var names: Array = []
	for entry: Resource in cue_map.get("entries"):
		names.append(entry.get("event_name"))
	assert_bool(names.has(&"tower_overcharged")).is_true()
	for key: String in ["OVERCHARGE_NOTE_ACTIVE", "OVERCHARGE_NOTE_COOLING", "OVERCHARGE_NOTE_NO_GOLD"]:
		assert_str(TranslationServer.translate(key)).is_not_equal(key)


## Hero skills (2026-12-23): Rally speeds up the towers in reach for its
## duration and leaves the ones out of reach alone.
func test_rally_speeds_up_towers_in_reach_then_expires() -> void:
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	var at: Vector2 = _ts._tower_center(_state())
	_ts.rally_towers(at + Vector2(500.0, 0.0), 100.0, 0.25, 0.4, 3.0)
	assert_float(_ts._rally_haste(_state())).is_equal(0.0)
	_ts.rally_towers(at + Vector2(50.0, 0.0), 100.0, 0.25, 0.4, 3.0)
	assert_float(_ts._rally_damage(_state())).is_equal_approx(0.4, 0.0001)
	_state().attack_timer_remaining = 0.0
	_ts._tick_combat(0.01)
	assert_float(_state().attack_timer_remaining).is_equal_approx(1.0 / 1.25 - 0.01, 0.0001)
	_ts._tick_combat(3.0)
	assert_float(_ts._rally_haste(_state())).is_equal(0.0)
	assert_float(_ts._rally_damage(_state())).is_equal(0.0)

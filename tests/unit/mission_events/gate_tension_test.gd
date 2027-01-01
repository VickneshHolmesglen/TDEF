extends GdUnitTestSuite
## GateTension (2027-01-02): warns once when a gate or the caravan is close to
## breaking, and tells the battle music how close.

const NORTH: Vector2i = Vector2i(9, 0)
const EAST: Vector2i = Vector2i(19, 5)

var _tension: GateTension
var _levels: Array[float] = []
var _gates: Array[Vector2i] = []
var _caravan: Array[bool] = []


func before_test() -> void:
	_levels.clear()
	_gates.clear()
	_caravan.clear()
	GEventBus.gate_tension_changed.connect(_on_tension)
	GEventBus.gate_failing.connect(_on_failing)
	GEventBus.caravan_failing.connect(_on_caravan_failing)
	_tension = auto_free(GateTension.new())
	add_child(_tension)


func after_test() -> void:
	GEventBus.gate_tension_changed.disconnect(_on_tension)
	GEventBus.gate_failing.disconnect(_on_failing)
	GEventBus.caravan_failing.disconnect(_on_caravan_failing)


func _on_tension(tension: float) -> void:
	_levels.append(tension)


func _on_failing(gate: Vector2i) -> void:
	_gates.append(gate)


func _on_caravan_failing() -> void:
	_caravan.append(true)


func test_the_one_gate_warns_once_and_tension_grows() -> void:
	_tension._on_endless_gate_changed(8, 25)
	assert_array(_gates).is_empty()
	assert_array(_levels).is_empty()
	_tension._on_endless_gate_changed(7, 25)
	_tension._on_endless_gate_changed(1, 25)
	assert_array(_gates).contains_exactly([TwoGates.NO_GATE])
	assert_int(_levels.size()).is_equal(2)
	assert_float(_levels[0]).is_between(0.5, 0.6)
	assert_float(_levels[1]).is_between(0.9, 1.0)


func test_with_two_gates_each_warns_and_the_weaker_one_counts() -> void:
	_tension._on_gate_strength_changed(NORTH, 1, 15, -3)
	_tension._on_gate_strength_changed(EAST, 4, 15, -3)
	assert_array(_gates).contains_exactly([NORTH, EAST])
	assert_int(_levels.size()).is_equal(1)
	# Mended past the line, struck again: no second warning.
	_tension._on_gate_strength_changed(EAST, 6, 15, 2)
	_tension._on_gate_strength_changed(EAST, 4, 15, -2)
	assert_int(_gates.size()).is_equal(2)
	_tension._on_gate_strength_changed(EAST, 15, 15, 11)
	_tension._on_gate_strength_changed(NORTH, 15, 15, 14)
	assert_float(_levels.back()).is_equal(0.0)


func test_a_gate_broken_in_one_blow_does_not_also_warn() -> void:
	_tension._on_endless_gate_changed(0, 25)
	assert_array(_gates).is_empty()
	assert_float(_levels.back()).is_equal(1.0)


func test_the_caravan_has_its_own_warning_and_a_new_mission_starts_over() -> void:
	_tension._on_caravan_strength_changed(12, 40, -1)
	assert_int(_caravan.size()).is_equal(1)
	assert_array(_gates).is_empty()
	_tension._on_mission_launched("the_gap", PackedStringArray(), 0)
	assert_float(_levels.back()).is_equal(0.0)
	_tension._on_endless_gate_changed(5, 25)
	assert_int(_gates.size()).is_equal(1)


func test_leaving_the_mission_takes_the_tension_off() -> void:
	_tension._on_endless_gate_changed(3, 25)
	remove_child(_tension)
	assert_float(_levels.back()).is_equal(0.0)


func test_the_warning_shows_a_banner_that_names_one_of_two_gates() -> void:
	var callout: WaveCallout = auto_free(WaveCallout.new())
	add_child(callout)
	_tension._on_endless_gate_changed(7, 25)
	assert_str(callout._title.text).is_equal(tr("HUD_CALLOUT_GATE_WEAK"))
	assert_str(callout._subtitle.text).is_equal(tr("HUD_CALLOUT_GATE_WEAK_SUBTITLE"))
	callout._clear()
	_tension._on_gate_strength_changed(NORTH, 2, 15, -3)
	assert_str(callout._subtitle.text).contains(tr("GATE_NORTH"))
	callout._clear()
	_tension._on_caravan_strength_changed(3, 40, -1)
	assert_str(callout._title.text).is_equal(tr("HUD_CALLOUT_CARAVAN_WEAK"))

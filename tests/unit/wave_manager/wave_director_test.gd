extends GdUnitTestSuite

const Director = preload("res://src/gameplay/wave_director.gd")


func test_classic_preserves_timing_and_economy() -> void:
	var policy: Director = Director.new()
	policy.finish_wave(false)
	assert_float(policy.delay(2.0, 5)).is_equal(2.0)
	assert_float(policy.early_multiplier(true)).is_equal(1.0)


func test_adaptive_pressure_and_clean_call_streak_are_bounded() -> void:
	var policy: Director = Director.new()
	policy.configure(["waves_adaptive"], [])
	for i: int in 8:
		policy.finish_wave(false)
		policy.early_multiplier(true)
	assert_float(policy.delay(1.0, 9)).is_equal_approx(0.88, 0.001)
	assert_float(policy.early_multiplier(true)).is_equal_approx(1.3, 0.001)
	policy.breaches = 5
	policy.finish_wave(false)
	assert_float(policy.delay(1.0, 10)).is_equal_approx(1.2, 0.001)
	assert_float(policy.early_multiplier(true)).is_equal(1.0)


func test_endless_cycles_authored_scripts_and_new_mission_resets() -> void:
	var policy: Director = Director.new()
	policy.configure([], ["--waves=endless"])
	assert_int(policy.script_number(11, 5)).is_equal(1)
	assert_float(policy.delay(1.0, 1000)).is_equal_approx(0.65, 0.001)
	policy.configure([], ["--waves=challenge"])
	assert_float(policy.delay(1.0, 1)).is_equal_approx(0.85, 0.001)
	policy.configure([], [])
	assert_int(policy.script_number(11, 5)).is_equal(11)

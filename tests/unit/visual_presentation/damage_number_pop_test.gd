extends GdUnitTestSuite

## DamageNumberPop: damage numbers pop in with a bounce, crits bigger
## (impact pass, slice 2).

var _host: Control


func before_test() -> void:
	_host = auto_free(Control.new())
	add_child(_host)


func after_test() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, null)


func test_crits_pop_and_rest_bigger_than_normal_hits() -> void:
	assert_float(DamageNumberPop.peak_scale(true)).is_greater(DamageNumberPop.peak_scale(false))
	assert_float(DamageNumberPop.rest_scale(true)).is_greater(DamageNumberPop.rest_scale(false))
	assert_float(DamageNumberPop.peak_scale(false)).is_greater(DamageNumberPop.rest_scale(false))
	assert_float(DamageNumberPop.peak_scale(true)).is_greater(DamageNumberPop.rest_scale(true))


func test_text_marks_crits() -> void:
	assert_str(DamageNumberPop.text_for(42, false)).is_equal("42")
	assert_str(DamageNumberPop.text_for(99, true)).is_equal("99!")


func test_spawn_starts_small_centred_and_outlined() -> void:
	var number: Label = DamageNumberPop.spawn(_host, Vector2(200.0, 300.0), 42, false)

	assert_object(number.get_parent()).is_same(_host)
	assert_float(number.scale.x).is_equal_approx(DamageNumberPop.START_SCALE, 0.001)
	assert_vector(number.pivot_offset).is_equal_approx(number.size * 0.5, Vector2(0.01, 0.01))
	assert_int(number.get_theme_constant("outline_size")).is_equal(DamageNumberPop.OUTLINE_SIZE)
	assert_float(number.position.y).is_equal_approx(300.0 + DamageNumberPop.SPAWN_OFFSET_Y, 0.01)
	assert_int(number.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_number_overshoots_then_settles_then_frees_itself() -> void:
	var number: Label = DamageNumberPop.spawn(_host, Vector2(200.0, 300.0), 99, true)

	# The highest scale on the way: one timer could fire just before the peak.
	var peak_seen: float = 0.0
	var pop_over: SceneTreeTimer = get_tree().create_timer(DamageNumberPop.POP_IN_DURATION + DamageNumberPop.SETTLE_DURATION)
	while pop_over.time_left > 0.0:
		await get_tree().process_frame
		peak_seen = maxf(peak_seen, number.scale.x)
	assert_float(peak_seen).is_greater(DamageNumberPop.CRIT_REST_SCALE)

	await get_tree().create_timer(0.1).timeout
	assert_float(number.scale.x).is_equal_approx(DamageNumberPop.CRIT_REST_SCALE, 0.05)
	assert_float(number.position.y).is_less(300.0 + DamageNumberPop.SPAWN_OFFSET_Y)

	await get_tree().create_timer(DamageNumberPop.LIFETIME).timeout
	await get_tree().process_frame
	assert_bool(is_instance_valid(number)).is_false()


func test_reduce_motion_skips_the_bounce() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	var number: Label = DamageNumberPop.spawn(_host, Vector2(200.0, 300.0), 99, true)

	assert_float(number.scale.x).is_equal_approx(DamageNumberPop.CRIT_REST_SCALE, 0.001)
	await get_tree().create_timer(DamageNumberPop.POP_IN_DURATION).timeout
	assert_float(number.scale.x).is_equal_approx(DamageNumberPop.CRIT_REST_SCALE, 0.001)

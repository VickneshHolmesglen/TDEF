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
	assert_float(DamageNumberPop.peak_scale(false)).is_greater(1.0)
	var normal: Label = DamageNumberPop.spawn(_host, Vector2.ZERO, 42, false)
	var crit: Label = DamageNumberPop.spawn(_host, Vector2.ZERO, 42, true)
	assert_int(crit.get_theme_font_size("font_size")).is_greater(normal.get_theme_font_size("font_size"))


func test_only_a_crit_has_the_burst_behind_it() -> void:
	assert_int(DamageNumberPop.spawn(_host, Vector2.ZERO, 42, false).get_child_count()).is_equal(0)
	var burst: Node = DamageNumberPop.spawn(_host, Vector2.ZERO, 42, true).get_child(0)
	assert_object(burst).is_instanceof(DamageNumberPop.CritBurst)
	assert_bool((burst as Node2D).show_behind_parent).is_true()


func test_every_damage_type_has_its_own_colour_and_crits_keep_it() -> void:
	var seen: Array[Color] = [DamageNumberPop.NORMAL_COLOR]
	for type: StringName in [&"fire", &"ice", &"poison", &"lightning", &"arcane", &"bleed"]:
		var color: Color = DamageNumberPop.color_for(type)
		assert_bool(seen.has(color)).override_failure_message("%s has no colour of its own" % type).is_false()
		seen.append(color)
		assert_that(DamageNumberPop.spawn(_host, Vector2.ZERO, 5, true, type).modulate).is_equal(color)
	assert_that(DamageNumberPop.color_for(&"frost")).is_equal(DamageNumberPop.color_for(&"ice"))


func test_physical_and_untyped_hits_stay_white() -> void:
	for type: StringName in [&"physical", &"", &"unknown"]:
		assert_that(DamageNumberPop.color_for(type)).is_equal(DamageNumberPop.NORMAL_COLOR)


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
	assert_float(peak_seen).is_greater(1.2)

	await get_tree().create_timer(0.1).timeout
	assert_float(number.scale.x).is_equal_approx(1.0, 0.05)
	assert_float(number.position.y).is_less(300.0 + DamageNumberPop.SPAWN_OFFSET_Y)

	await get_tree().create_timer(DamageNumberPop.LIFETIME).timeout
	await get_tree().process_frame
	assert_bool(is_instance_valid(number)).is_false()


func test_reduce_motion_skips_the_bounce() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	var number: Label = DamageNumberPop.spawn(_host, Vector2(200.0, 300.0), 99, true)

	assert_float(number.scale.x).is_equal_approx(1.0, 0.001)
	await get_tree().create_timer(DamageNumberPop.POP_IN_DURATION).timeout
	assert_float(number.scale.x).is_equal_approx(1.0, 0.001)
	assert_int(number.get_child_count()).is_equal(0)

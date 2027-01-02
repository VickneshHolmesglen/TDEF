extends GdUnitTestSuite

## Status pips (design/quick-specs/status-pips-2026-11-03.md): MonsterManager
## turns a monster's statuses into a bitmask each frame; MonsterInstance shows
## one glyph per status and redraws only when the set changes.


func test_status_bits_cover_every_status_kind() -> void:
	var entity := MonsterEntity.new()
	assert_int(MonsterManager.status_bits_for(entity)).is_equal(0)

	for kind: String in ["burn", "poison", "bleed"]:
		var effect := ActiveStatusEffect.new()
		effect.effect_type = kind
		entity.active_status_effects.append(effect)
	var zone_slow := ActiveSlowEffect.new()
	zone_slow.source = &"tar_pit"
	entity.active_slow_effects.append(zone_slow)
	entity.stun_remaining = 0.5
	entity.vulnerability_remaining = 2.0

	assert_int(MonsterManager.status_bits_for(entity)).is_equal(0b111111)
	entity.free()


func test_status_bits_frost_slow_shows_chill_not_trap_slow() -> void:
	# Arrange: a frost slow has no zone source
	var entity := MonsterEntity.new()
	entity.active_slow_effects.append(ActiveSlowEffect.new())

	# Act
	var ids: Array[StringName] = MonsterInstance.statuses_from_bits(MonsterManager.status_bits_for(entity))

	# Assert
	assert_array(ids).contains_exactly([&"chill"])
	entity.free()


func test_status_bits_frost_and_trap_slow_show_both() -> void:
	var entity := MonsterEntity.new()
	var zone_slow := ActiveSlowEffect.new()
	zone_slow.source = &"tar_pit"
	entity.active_slow_effects.append(zone_slow)
	entity.active_slow_effects.append(ActiveSlowEffect.new())

	var ids: Array[StringName] = MonsterInstance.statuses_from_bits(MonsterManager.status_bits_for(entity))

	assert_array(ids).contains_exactly([&"slow", &"chill"])
	entity.free()


func test_status_row_is_centred_over_the_head() -> void:
	var half := Vector2(20.0, 20.0)
	var step: float = MonsterInstance.STATUS_PIP_SIZE + MonsterInstance.STATUS_PIP_GAP

	var one: Vector2 = MonsterInstance.status_row_origin(1, half, false, false)
	var three: Vector2 = MonsterInstance.status_row_origin(3, half, false, false)

	assert_float(one.x).is_equal(0.0)
	assert_float(three.x).is_equal_approx(-step, 0.001)  # pips at -step, 0, +step
	assert_float(one.y).is_less(-half.y)  # above the head, not on the body


func test_status_row_lifts_for_flyers_and_healer_marks() -> void:
	var half := Vector2(20.0, 20.0)
	var ground: float = MonsterInstance.status_row_origin(2, half, false, false).y

	var flying: float = MonsterInstance.status_row_origin(2, half, true, false).y
	var healer: float = MonsterInstance.status_row_origin(2, half, false, true).y

	assert_float(flying).is_equal_approx(ground - MonsterInstance.FLY_HEIGHT_PX, 0.001)
	assert_float(healer).is_less(ground - MonsterInstance.HEAL_MARK_GAP)


func test_status_bits_map_to_ids_in_display_order() -> void:
	assert_array(MonsterInstance.statuses_from_bits(0b10001)).contains_exactly([&"burn", &"stun"])
	assert_array(MonsterInstance.statuses_from_bits(0)).is_empty()
	assert_int(MonsterInstance.STATUS_ORDER.size()).is_equal(MonsterInstance.STATUS_COLORS.size())


func test_set_statuses_stores_a_copy_and_ignores_repeats() -> void:
	var instance := MonsterInstance.new()
	var list: Array[StringName] = [&"slow"]
	instance.set_statuses(list)
	list.append(&"stun")  # caller's array changing later must not leak in
	assert_array(instance.get_statuses()).contains_exactly([&"slow"])
	instance.free()


func test_flyer_top_clears_the_far_wing() -> void:
	var z_stretch: float = 1.0 / sin(deg_to_rad(50.0))
	var narrow: float = MonsterInstance.flyer_top(AABB(Vector3(-10, 0, -2), Vector3(20, 20, 4)), z_stretch)
	var wide: float = MonsterInstance.flyer_top(AABB(Vector3(-10, 0, -40), Vector3(20, 20, 80)), z_stretch)

	assert_float(narrow).is_equal_approx(34.0 * cos(deg_to_rad(50.0)), 0.01)
	assert_float(wide).is_greater(narrow + 20.0)

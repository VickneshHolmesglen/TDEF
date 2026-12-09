## Tower build animation (2026-12-10): TowerInstance dust + thud per landed
## piece, the landing dust puff, and the sell coin burst.
extends GdUnitTestSuite

const TowerInstanceScene: PackedScene = preload("res://src/core/tower/TowerInstance.tscn")


func test_tower_build_fx_landing_spawns_dust_and_thud_event() -> void:
	# Arrange (2D fallback: no scenery)
	var tower: TowerInstance = auto_free(TowerInstanceScene.instantiate())
	add_child(tower)
	var landed: Array[int] = []
	var on_landed := func(i: int) -> void: landed.append(i)
	GEventBus.tower_piece_landed.connect(on_landed)
	# Act
	tower.play_build_animation()
	GEventBus.tower_piece_landed.disconnect(on_landed)
	# Assert
	assert_array(landed).contains_exactly([0])
	var dust: TowerBuildDust = tower.get_node_or_null("BuildDust_0") as TowerBuildDust
	assert_object(dust).is_not_null()
	assert_vector(dust.position).is_equal(Vector2.ZERO)


func test_tower_build_fx_dust_frees_itself_after_lifetime() -> void:
	var dust := TowerBuildDust.new()
	add_child(dust)
	dust.setup(1.0, 3)
	await get_tree().create_timer(TowerBuildDust.LIFETIME + 0.15).timeout
	assert_bool(is_instance_valid(dust)).is_false()


func test_tower_build_fx_coin_count_grows_with_refund_and_caps() -> void:
	assert_int(CoinBurst.coin_count_for(0)).is_equal(CoinBurst.MIN_COINS)
	assert_int(CoinBurst.coin_count_for(-5)).is_equal(CoinBurst.MIN_COINS)
	assert_int(CoinBurst.coin_count_for(36)).is_equal(CoinBurst.MIN_COINS + 3)
	assert_int(CoinBurst.coin_count_for(100000)).is_equal(CoinBurst.MAX_COINS)


func test_tower_build_fx_coins_arc_up_then_land_around_the_tower() -> void:
	# Arrange
	var fx := CoinBurst.new()
	add_child(fx)
	fx.setup(40, 40.0, 5)
	var start: Array[Vector2] = fx.coin_positions()
	# Act
	await get_tree().create_timer(0.12).timeout
	var rising: Array[Vector2] = fx.coin_positions()
	await get_tree().create_timer(0.75).timeout
	var landed: Array[Vector2] = fx.coin_positions()
	# Assert: up first (screen y smaller), then spread out near the ground
	assert_int(fx.coin_count()).is_equal(CoinBurst.coin_count_for(40))
	for i: int in start.size():
		assert_float(rising[i].y).is_less(start[i].y)
		assert_float(landed[i].length()).is_greater(10.0)
		assert_float(absf(landed[i].y)).is_less(CoinBurst.LAUNCH_OUT_MAX)
	await get_tree().create_timer(CoinBurst.LIFETIME).timeout
	assert_bool(is_instance_valid(fx)).is_false()

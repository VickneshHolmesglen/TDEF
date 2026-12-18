## 3D monster attack animations (2026-12-19, animation variety slice 2):
## a 3D body strikes in its family's style when it hits the Hero, slams a
## tower or reaches the gate; a leaking body strikes the gate and fades out.
extends GdUnitTestSuite

var _scenery: Hd2dScenery
var _host: Node2D
var _instance: MonsterInstance


func before_test() -> void:
	_scenery = Hd2dScenery.new()
	add_child(_scenery)
	_host = Node2D.new()
	add_child(_host)
	_instance = MonsterManager.MONSTER_INSTANCE_SCENE.instantiate() as MonsterInstance
	_host.add_child(_instance)


func after_test() -> void:
	if is_instance_valid(_instance):
		_instance.free()
	_host.free()
	_scenery.free()


func _rig() -> Node3D:
	return _instance.get_model_3d().get_node(^"Rig") as Node3D


func test_attack_style_matches_body_shape() -> void:
	assert_int(UnitModel3D.strike_style_for(&"goblin_brute", false)).is_equal(UnitModel3D.StrikeStyle.SWING)
	assert_int(UnitModel3D.strike_style_for(&"bog_slime", false)).is_equal(UnitModel3D.StrikeStyle.SLAM)
	assert_int(UnitModel3D.strike_style_for(&"rift_hound", false)).is_equal(UnitModel3D.StrikeStyle.POUNCE)
	# Flyers always dive, whatever their id.
	assert_int(UnitModel3D.strike_style_for(&"ashwing_moth", true)).is_equal(UnitModel3D.StrikeStyle.DIVE)


func test_every_attack_styled_model_exists() -> void:
	for model_id: StringName in UnitModel3D.STRIKE_STYLE_BY_MODEL:
		assert_bool(UnitModel3D.has_model(model_id)).override_failure_message(
				"no model for attack style key %s" % model_id).is_true()


func test_swing_leans_into_the_blow_then_settles() -> void:
	# Arrange
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var rig := _rig()
	# Act
	_instance.play_attack()
	await get_tree().create_timer(UnitModel3D.ATTACK_WINDUP_SECONDS
			+ UnitModel3D.ATTACK_STRIKE_SECONDS).timeout
	# Assert: leaning forward (negative Z turn) and stepped in along +X.
	assert_float(rig.rotation.z).is_less(0.0)
	assert_float(rig.position.x).is_greater(0.05)
	assert_bool(_instance.get_model_3d().is_attacking()).is_true()
	await get_tree().create_timer(UnitModel3D.attack_seconds()).timeout
	assert_float(rig.rotation.length()).is_less(0.01)
	assert_float(rig.position.length()).is_less(0.01)


func test_slam_flattens_on_impact() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"bog_slime_great")
	var rig := _rig()
	_instance.play_attack()
	await get_tree().create_timer(UnitModel3D.ATTACK_WINDUP_SECONDS
			+ UnitModel3D.ATTACK_STRIKE_SECONDS).timeout
	assert_float(rig.scale.y).is_less(0.8)


func test_flinch_waits_while_attacking() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var model: UnitModel3D = _instance.get_model_3d()
	model.play_attack(false)
	await get_tree().process_frame
	model.play_flinch()
	assert_bool(model.is_attacking()).is_true()


func test_hero_windup_and_siege_slam_play_the_attack() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var model: UnitModel3D = _instance.get_model_3d()
	_instance.play_windup_resolved(true)
	_instance.play_windup_resolved(false)
	_instance.play_siege_slam()
	assert_int(model.get_attack_count()).is_equal(3)


func test_breach_hands_body_off_and_frees_it_after_the_gate_strike() -> void:
	# Arrange
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var body: UnitModel3D = _instance.get_model_3d()
	# Act
	var played: bool = _instance.play_breach()
	_instance.free()
	# Assert: the body outlives the monster node, strikes, then frees itself.
	assert_bool(played).is_true()
	assert_bool(is_instance_valid(body)).is_true()
	assert_int(body.get_attack_count()).is_equal(1)
	assert_bool(body.is_dying()).is_true()
	await get_tree().create_timer(UnitModel3D.ATTACK_WINDUP_SECONDS
			+ UnitModel3D.ATTACK_STRIKE_SECONDS + UnitModel3D.GATE_FADE_SECONDS + 0.2).timeout
	assert_bool(is_instance_valid(body)).is_false()


func test_two_d_monster_has_no_body_to_strike() -> void:
	_instance.configure(&"goblin_runner")
	_instance.play_attack()
	assert_bool(_instance.play_breach()).is_false()

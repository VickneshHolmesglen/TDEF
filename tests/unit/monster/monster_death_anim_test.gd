## 3D monster death and hurt animations (2026-12-19, animation variety
## slice 1): every 3D body plays a death that fits its shape where it fell,
## outliving the freed monster node, and flinches when hit.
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


func test_death_style_matches_body_shape() -> void:
	assert_int(UnitModel3D.death_style_for(&"goblin_runner", false)).is_equal(UnitModel3D.DeathStyle.TOPPLE)
	assert_int(UnitModel3D.death_style_for(&"bog_slime", false)).is_equal(UnitModel3D.DeathStyle.SPLAT)
	assert_int(UnitModel3D.death_style_for(&"spore_skitterling", false)).is_equal(UnitModel3D.DeathStyle.FLIP)
	# Flyers always fall, whatever their id.
	assert_int(UnitModel3D.death_style_for(&"ashwing_moth", true)).is_equal(UnitModel3D.DeathStyle.FALL)


func test_every_styled_model_exists() -> void:
	for model_id: StringName in UnitModel3D.DEATH_STYLE_BY_MODEL:
		assert_bool(UnitModel3D.has_model(model_id)).override_failure_message(
				"no model for death style key %s" % model_id).is_true()


func test_play_death_hands_body_off_and_frees_it_after_the_animation() -> void:
	# Arrange
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var body: UnitModel3D = _instance.get_model_3d()
	# Act
	var played: bool = _instance.play_death()
	_instance.free()
	# Assert: the body outlives the monster node and is dying.
	assert_bool(played).is_true()
	assert_bool(is_instance_valid(body)).is_true()
	assert_bool(body.is_dying()).is_true()
	await get_tree().create_timer(UnitModel3D.death_seconds(false) + 0.2).timeout
	assert_bool(is_instance_valid(body)).is_false()


func test_topple_tips_the_body_onto_its_side() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var body: UnitModel3D = _instance.get_model_3d()
	var rig := body.get_node(^"Rig") as Node3D
	_instance.play_death()
	await get_tree().create_timer(UnitModel3D.death_seconds(false) * 0.55).timeout
	assert_float(rad_to_deg(rig.rotation.x)).is_greater(60.0)


func test_splat_squashes_the_body_flat() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"bog_slime_great")
	var rig := _instance.get_model_3d().get_node(^"Rig") as Node3D
	_instance.play_death()
	await get_tree().create_timer(UnitModel3D.death_seconds(false) * 0.5).timeout
	assert_float(rig.scale.y).is_less(0.3)
	assert_float(rig.scale.x).is_greater(1.2)


func test_dying_body_ignores_advance() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var body: UnitModel3D = _instance.get_model_3d()
	body.advance(Vector3(1, 0, 1), Vector2.RIGHT, 0.016, 1.0)
	_instance.play_death()
	body.advance(Vector3(50, 0, 50), Vector2.RIGHT, 0.016, 1.0)
	assert_vector(body.position).is_equal(Vector3(1, 0, 1))


func test_two_d_monster_has_no_body_to_play() -> void:
	_instance.configure(&"goblin_runner")
	assert_bool(_instance.play_death()).is_false()


func test_hit_flinches_and_springs_back() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var rig := _instance.get_model_3d().get_node(^"Rig") as Node3D
	_instance.play_hit_flash()
	assert_float(rig.scale.y).is_less(0.95)
	await get_tree().create_timer(UnitModel3D.FLINCH_SECONDS + 0.1).timeout
	assert_float(rig.scale.y).is_equal_approx(1.0, 0.01)
	assert_float(rig.rotation.z).is_equal_approx(0.0, 0.01)


func test_death_vfx_skips_the_2d_ghost_for_a_3d_body() -> void:
	var vfx := (load("res://src/scenes/MonsterDeathVFX.tscn") as PackedScene).instantiate() as MonsterDeathVFX
	add_child(vfx)
	vfx.configure(&"goblin_runner", 0, false, false)
	assert_object((vfx.get_node(^"DissolveSprite") as Sprite2D).texture).is_null()
	vfx.free()
	var vfx_2d := (load("res://src/scenes/MonsterDeathVFX.tscn") as PackedScene).instantiate() as MonsterDeathVFX
	add_child(vfx_2d)
	vfx_2d.configure(&"goblin_runner", 0)
	assert_object((vfx_2d.get_node(^"DissolveSprite") as Sprite2D).texture).is_not_null()
	vfx_2d.free()

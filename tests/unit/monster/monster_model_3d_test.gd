## MonsterInstance's 3D creature path (ADR-0045 creatures amendment): with a
## scenery and a model file the monster renders as MonsterModel3D in the
## scenery's dynamic root, and the model lives exactly as long as the instance.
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


func test_goblin_runner_has_a_model() -> void:
	assert_bool(MonsterModel3D.has_model(&"goblin_runner")).is_true()
	assert_bool(MonsterModel3D.has_model(&"no_such_monster")).is_false()


func test_every_monster_has_a_model() -> void:
	for monster_id: StringName in MonsterInstance.MONSTER_TEXTURES:
		assert_bool(MonsterModel3D.has_model(monster_id)).override_failure_message(
				"no 3D model for %s" % monster_id).is_true()


func test_with_scenery_builds_model_and_hides_sprite() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var model: MonsterModel3D = _instance.get_model_3d()
	assert_object(model).is_not_null()
	assert_object(model.get_parent()).is_same(_scenery.get_dynamic_root())
	assert_bool((_instance.get_node("Sprite2D") as Sprite2D).visible).is_false()


func test_without_scenery_stays_2d() -> void:
	_instance.configure(&"goblin_runner")
	assert_object(_instance.get_model_3d()).is_null()
	assert_bool((_instance.get_node("Sprite2D") as Sprite2D).visible).is_true()


func test_monster_without_model_stays_2d_in_scenery() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"no_such_monster")
	assert_object(_instance.get_model_3d()).is_null()


func test_reparent_keeps_model() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	var model: MonsterModel3D = _instance.get_model_3d()
	var other := Node2D.new()
	add_child(other)
	_instance.reparent(other)
	assert_object(_instance.get_model_3d()).is_same(model)
	assert_bool(model.is_queued_for_deletion()).is_false()
	_instance.free()
	other.free()
	assert_bool(model.is_queued_for_deletion()).is_true()


func test_advance_places_model_and_faces_travel() -> void:
	_instance.set_scenery(_scenery)
	_instance.configure(&"goblin_runner")
	_instance.global_position = Vector2(100, 200)
	_instance.advance_animation(0.016)
	_instance.global_position = Vector2(110, 200)
	_instance.advance_animation(0.016)
	var model: MonsterModel3D = _instance.get_model_3d()
	assert_bool(model.visible).is_true()
	assert_vector(model.position).is_equal(_scenery.to_world(Vector2(110, 200)))
	assert_float(model.rotation.y).is_equal_approx(0.0, 0.001)  # moving +x: models face +X

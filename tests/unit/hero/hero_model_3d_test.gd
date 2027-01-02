## Hero's 3D look (ADR-0045 creatures amendment): with a scenery the hero
## renders as its rigged UnitModel3D in the scenery's dynamic root, the 2D
## sprite hides, and the model follows the hero and lives as long as it.
extends GdUnitTestSuite

const HERO_SCENE: PackedScene = preload("res://src/core/hero/Hero.tscn")

var _scenery: Hd2dScenery
var _hero: Hero


func before_test() -> void:
	GInventory.reset_to_defaults()
	_scenery = Hd2dScenery.new()
	add_child(_scenery)
	_hero = HERO_SCENE.instantiate() as Hero
	add_child(_hero)


func after_test() -> void:
	if is_instance_valid(_hero):
		_hero.free()
	_scenery.free()
	GInventory.reset_to_defaults()


func test_hero_model_file_exists() -> void:
	assert_bool(UnitModel3D.has_model(Hero.MODEL_ID)).is_true()


func test_hero_set_scenery_builds_model_and_hides_sprite() -> void:
	_hero.set_scenery(_scenery)
	var model: UnitModel3D = _hero.get_model_3d()
	assert_object(model).is_not_null()
	assert_object(model.get_parent()).is_same(_scenery.get_dynamic_root())
	assert_bool((_hero.get_node("Sprite2D") as Sprite2D).visible).is_false()


func test_hero_without_scenery_stays_2d() -> void:
	_hero.set_scenery(_scenery)
	var model: UnitModel3D = _hero.get_model_3d()
	_hero.set_scenery(null)
	assert_object(_hero.get_model_3d()).is_null()
	assert_bool(model.is_queued_for_deletion()).is_true()
	assert_bool((_hero.get_node("Sprite2D") as Sprite2D).visible).is_true()


func test_hero_model_follows_and_faces_travel() -> void:
	_hero.global_position = Vector2(100, 200)
	_hero.set_scenery(_scenery)
	_hero.global_position = Vector2(100, 230)
	_hero._advance_model(0.016)
	var model: UnitModel3D = _hero.get_model_3d()
	assert_bool(model.visible).is_true()
	assert_vector(model.position).is_equal(_scenery.to_world(Vector2(100, 230)))
	# moving +y (down the screen, toward the camera): models face +X, so yaw -90 degrees
	assert_float(model.rotation.y).is_equal_approx(-PI / 2.0, 0.001)


func test_hero_free_frees_model() -> void:
	_hero.set_scenery(_scenery)
	var model: UnitModel3D = _hero.get_model_3d()
	_hero.free()
	assert_bool(model.is_queued_for_deletion()).is_true()


func test_hero_model_carries_default_hammer_unarmed() -> void:
	_hero.set_scenery(_scenery)
	assert_array(_hero.get_model_3d().get_attachments()).contains_exactly([Hero.MODEL_DEFAULT_WEAPON])


func test_equipped_gear_shows_on_model_skeleton() -> void:
	_hero.set_scenery(_scenery)
	GInventory.equip_item("helmet", GGameDataRegistry.get_item_definition(&"iron_helm"))
	GInventory.equip_item("main_hand", GGameDataRegistry.get_item_definition(&"iron_sword"))
	var model: UnitModel3D = _hero.get_model_3d()
	assert_array(model.get_attachments()).contains_exactly_in_any_order([&"iron_helm", &"iron_sword"])
	var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	assert_int(skeletons.size()).is_equal(1)
	var gear_meshes: int = 0
	for child: Node in skeletons[0].get_children():
		var mesh := child as MeshInstance3D
		if mesh != null and not mesh.is_queued_for_deletion() and mesh.name.begins_with("gear_"):
			gear_meshes += 1
			assert_object(mesh.get_node(mesh.skeleton)).is_same(skeletons[0])
	assert_int(gear_meshes).is_equal(2)


func test_unequip_removes_gear_from_model() -> void:
	_hero.set_scenery(_scenery)
	GInventory.equip_item("helmet", GGameDataRegistry.get_item_definition(&"iron_helm"))
	GInventory.unequip_item("helmet")
	assert_array(_hero.get_model_3d().get_attachments()).contains_exactly([Hero.MODEL_DEFAULT_WEAPON])


func test_model_gear_ids_swaps_the_hammer_for_an_equipped_weapon() -> void:
	assert_array(Hero.model_gear_ids()).contains_exactly([Hero.MODEL_DEFAULT_WEAPON])
	GInventory.equip_item("main_hand", GGameDataRegistry.get_item_definition(&"iron_sword"))
	GInventory.equip_item("boots", GGameDataRegistry.get_item_definition(&"traveler_boots"))
	assert_array(Hero.model_gear_ids()).contains_exactly_in_any_order([&"iron_sword", &"traveler_boots"])


func test_every_worn_overlay_item_has_a_gear_model() -> void:
	var missing: Array[String] = []
	for file: String in DirAccess.get_files_at("res://assets/art/characters/gear/"):
		if file.ends_with("_worn.png"):
			var item_id: String = file.trim_suffix("_worn.png")
			if not UnitModel3D.has_attachment(StringName(item_id)):
				missing.append(item_id)
	assert_array(missing).is_empty()


func test_a_fallen_hero_lies_down_and_stands_up_with_new_health() -> void:
	_hero.set_scenery(_scenery)
	var model: UnitModel3D = _hero.get_model_3d()
	_hero._current_hp = 0.0
	_hero._advance_model(0.016)
	await get_tree().create_timer(UnitModel3D.DOWNED_SECONDS + 0.2).timeout
	assert_float(model._rig.rotation.x).is_equal_approx(deg_to_rad(UnitModel3D.TOPPLE_DEGREES), 0.01)
	_hero._current_hp = 100.0
	_hero._advance_model(0.016)
	assert_float(model._rig.rotation.x).is_equal(0.0)

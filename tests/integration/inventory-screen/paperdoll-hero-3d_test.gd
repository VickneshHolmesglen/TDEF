extends GdUnitTestSuite

## The Inventory paperdoll shows the hero's rigged 3D model (HeroViewport3D,
## 2026-12-01) dressed in the equipped gear, replacing the 2D portrait.

var _runner: GdUnitSceneRunner
var _screen: Control


func before_test() -> void:
	GInventory.reset_to_defaults()
	_runner = scene_runner("res://src/gameplay/ui/inventory_screen/InventoryScreen.tscn")
	_screen = _runner.scene() as Control


func after_test() -> void:
	GInventory.reset_to_defaults()


func _paperdoll() -> Control:
	return _screen.get_node("MainLayout/LeftPanel/EquipmentRow/EquipmentPaperdoll") as Control


func _view() -> HeroViewport3D:
	return _paperdoll().get_node("HeroPortrait3D/HeroViewport3D") as HeroViewport3D


func test_paperdoll_shows_the_3d_hero_instead_of_the_2d_portrait() -> void:
	assert_object(_view()).is_not_null()
	assert_object(_view().model).is_not_null()
	assert_object(_paperdoll().get_node_or_null("HeroPortrait")).is_null()


func test_unarmed_hero_carries_the_default_hammer() -> void:
	assert_array(_view().model.get_attachments()).contains_exactly([Hero.MODEL_DEFAULT_WEAPON])


func test_equipping_redresses_the_3d_hero() -> void:
	GInventory.equip_item("helmet", GGameDataRegistry.get_item_definition(&"iron_helm"))
	GInventory.equip_item("main_hand", GGameDataRegistry.get_item_definition(&"iron_sword"))
	assert_array(_view().model.get_attachments()).contains_exactly_in_any_order([&"iron_helm", &"iron_sword"])


func test_camera_frames_the_whole_figure() -> void:
	var view: HeroViewport3D = _view()
	var box: AABB = view.model.bounds()
	assert_float(view.camera.size).is_greater_equal(box.size.y)
	assert_float(box.size.y).is_greater(0.0)

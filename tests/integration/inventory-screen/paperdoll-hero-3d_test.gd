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
	assert_array(_view().model.get_attachments()).contains_exactly_in_any_order(_outfit())


func test_equipping_redresses_the_3d_hero() -> void:
	GInventory.equip_item("helmet", GGameDataRegistry.get_item_definition(&"iron_helm"))
	GInventory.equip_item("main_hand", GGameDataRegistry.get_item_definition(&"iron_sword"))
	assert_array(_view().model.get_attachments()).contains_exactly_in_any_order(_outfit([&"iron_helm", &"iron_sword"], ["helmet", "main_hand"]))


func test_camera_frames_the_whole_figure() -> void:
	var view: HeroViewport3D = _view()
	var box: AABB = view.model.bounds()
	assert_float(view.camera.size).is_greater_equal(box.size.y)
	assert_float(box.size.y).is_greater(0.0)


func test_paperdoll_drag_turns_the_hero_and_pauses_the_spin() -> void:
	# Arrange
	var view: HeroViewport3D = _view()
	var container := _paperdoll().get_node("HeroPortrait3D") as SubViewportContainer
	var before: float = view.turntable.rotation.y
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(50.0, 0.0)
	# Act
	container.gui_input.emit(drag)
	# Assert
	var turned: float = angle_difference(before, view.turntable.rotation.y)
	assert_float(rad_to_deg(turned)).is_equal_approx(50.0 * 0.6, 0.01)
	assert_bool(view.is_spin_held()).is_true()


func test_paperdoll_hover_without_button_does_not_turn_the_hero() -> void:
	var view: HeroViewport3D = _view()
	var container := _paperdoll().get_node("HeroPortrait3D") as SubViewportContainer
	var before: float = view.turntable.rotation.y
	var hover := InputEventMouseMotion.new()
	hover.relative = Vector2(50.0, 0.0)
	container.gui_input.emit(hover)
	assert_float(view.turntable.rotation.y).is_equal(before)
	assert_bool(view.is_spin_held()).is_false()


func test_turntable_resumes_after_the_player_lets_go() -> void:
	# Arrange
	var view: HeroViewport3D = _view()
	view.turn_by(10.0)
	var held: float = view.turntable.rotation.y
	# Act: just short of the delay the figure stays put
	view._process(UnitViewport3D.RESUME_SPIN_DELAY_SEC - 0.1)
	assert_float(view.turntable.rotation.y).is_equal(held)
	# Act: past the delay the slow spin returns
	view._process(0.2)
	view._process(0.5)
	# Assert
	assert_bool(view.is_spin_held()).is_false()
	assert_float(absf(angle_difference(held, view.turntable.rotation.y))).is_greater(0.0)


## The smith's own outfit without the pieces of `slots`, plus `worn`.
func _outfit(worn: Array[StringName] = [], slots: Array[String] = []) -> Array[StringName]:
	var ids: Array[StringName] = worn.duplicate()
	for slot: String in Hero.MODEL_DEFAULT_GEAR:
		if not slots.has(slot):
			ids.append(Hero.MODEL_DEFAULT_GEAR[slot])
	return ids

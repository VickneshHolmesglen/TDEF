## Selected-tower highlight (2026-12-09): TowerInstance.set_selected shows a
## TowerSelectionRing at the tower's foot and clears it again; the ring
## springs in and settles at full size.
extends GdUnitTestSuite

var _instance: TowerInstance


func before_test() -> void:
	var scene: PackedScene = load("res://src/core/tower/TowerInstance.tscn")
	_instance = scene.instantiate() as TowerInstance
	add_child(_instance)
	_instance.configure("physical")


func after_test() -> void:
	remove_child(_instance)
	_instance.free()


func test_set_selected_adds_ring_behind_the_sprites_and_clears_it() -> void:
	assert_bool(_instance.is_selected()).is_false()
	_instance.set_selected(true)
	assert_bool(_instance.is_selected()).is_true()
	var ring: Node = _instance.get_node_or_null(^"SelectionRing")
	assert_object(ring).is_instanceof(TowerSelectionRing)
	assert_int(ring.get_index()).is_equal(0)
	_instance.set_selected(false)
	assert_bool(_instance.is_selected()).is_false()


func test_set_selected_twice_keeps_a_single_ring() -> void:
	_instance.set_selected(true)
	_instance.set_selected(true)
	var rings: int = 0
	for child: Node in _instance.get_children():
		if child is TowerSelectionRing:
			rings += 1
	assert_int(rings).is_equal(1)


func test_remove_animation_clears_the_selection() -> void:
	_instance.set_selected(true)
	_instance.play_remove_animation()
	assert_bool(_instance.is_selected()).is_false()


func test_ring_springs_in_and_settles_at_full_size() -> void:
	assert_float(TowerSelectionRing.spring_scale(0.0)).is_equal_approx(TowerSelectionRing.SPRING_FROM, 0.001)
	assert_float(TowerSelectionRing.spring_scale(TowerSelectionRing.SPRING_SECONDS)).is_equal_approx(1.0, 0.001)
	assert_float(TowerSelectionRing.spring_scale(5.0)).is_equal_approx(1.0, 0.001)
	assert_float(TowerSelectionRing.spring_scale(TowerSelectionRing.SPRING_SECONDS * 0.8)).is_greater(1.0)

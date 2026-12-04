extends GdUnitTestSuite
## IdSort.by_name: ids sort by their text, not by StringName pointer order.


func test_by_name_sorts_string_names_alphabetically() -> void:
	# Arrange: interned in reverse order, so pointer order would differ from text
	var ids: Array = [&"id_sort_zeta", &"id_sort_omega", &"id_sort_beta", &"id_sort_alpha"]

	# Act
	IdSort.by_name(ids)

	# Assert
	assert_array(ids).is_equal([&"id_sort_alpha", &"id_sort_beta", &"id_sort_omega", &"id_sort_zeta"])


func test_by_name_sorts_typed_string_name_arrays() -> void:
	var ids: Array[StringName] = [&"tower_c", &"tower_a", &"tower_b"]

	IdSort.by_name(ids)

	assert_array(ids).is_equal([&"tower_a", &"tower_b", &"tower_c"])


func test_by_name_handles_empty_and_single() -> void:
	var empty: Array = []
	var single: Array = [&"only"]

	IdSort.by_name(empty)
	IdSort.by_name(single)

	assert_array(empty).is_empty()
	assert_array(single).is_equal([&"only"])

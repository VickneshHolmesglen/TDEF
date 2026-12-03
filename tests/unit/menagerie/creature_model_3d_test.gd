## Menagerie creatures as 3D models (backlog: Menagerie creatures in 3D).
## Each modelled species loads through UnitModel3D like a monster: a glb in
## assets/art/units3d/ with a skeleton and a "<id>_walk" animation.
extends GdUnitTestSuite

## Species modelled so far by tools/asset-pipeline/blender/menagerie_model.py.
const MODELLED: Array[StringName] = [&"aurora_stag", &"duskfang_fox", &"glimmer_hare",
		&"mossback_toad", &"emberwing_moth"]


func test_modelled_species_have_a_model_file() -> void:
	for species_id: StringName in MODELLED:
		assert_bool(UnitModel3D.has_model(species_id)).override_failure_message(
				"no 3D model for %s" % species_id).is_true()


func test_aurora_stag_builds_with_skeleton_and_walk() -> void:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(&"aurora_stag")
	assert_object(model._skeleton).is_not_null()
	assert_str(String(model._walk)).ends_with("walk")
	var box: AABB = model.bounds()
	assert_float(box.size.y).is_greater(0.0)


func test_duskfang_fox_builds_with_skeleton_and_walk() -> void:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(&"duskfang_fox")
	assert_object(model._skeleton).is_not_null()
	assert_str(String(model._walk)).ends_with("walk")
	assert_float(model.bounds().size.y).is_greater(0.0)


func test_glimmer_hare_builds_with_skeleton_and_walk() -> void:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(&"glimmer_hare")
	assert_object(model._skeleton).is_not_null()
	assert_str(String(model._walk)).ends_with("walk")
	assert_float(model.bounds().size.y).is_greater(0.0)


func test_mossback_toad_builds_with_skeleton_and_walk() -> void:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(&"mossback_toad")
	assert_object(model._skeleton).is_not_null()
	assert_str(String(model._walk)).ends_with("walk")
	assert_float(model.bounds().size.y).is_greater(0.0)


func test_emberwing_moth_builds_with_skeleton_and_walk() -> void:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(&"emberwing_moth")
	assert_object(model._skeleton).is_not_null()
	assert_str(String(model._walk)).ends_with("walk")
	assert_float(model.bounds().size.y).is_greater(0.0)

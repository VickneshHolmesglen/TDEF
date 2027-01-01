extends GdUnitTestSuite

## Unit tests for the painted Effekseer effects (PaintedVfx). The look itself needs
## a renderer; these guard the files, the ids in code and the drawn fallback.

const SCENES_DIR: String = "res://src/scenes/"


func test_every_effect_id_named_in_code_has_an_effect_file() -> void:
	var ids: Array[StringName] = []
	ids.append_array(PaintedVfx.ELEMENT_EFFECTS.values())
	ids.append_array(AttackBurstVfx.PAINTED_IMPACTS.values())
	var call_id := RegEx.create_from_string("PaintedVfx\\.play\\([^&]*&\"(\\w+)\"")
	for file: String in DirAccess.get_files_at(SCENES_DIR):
		if file.ends_with(".gd"):
			for found: RegExMatch in call_id.search_all(FileAccess.get_file_as_string(SCENES_DIR + file)):
				ids.append(StringName(found.get_string(1)))
	assert_int(ids.size()).is_greater(25)
	for id: StringName in ids:
		assert_object(load(PaintedVfx.PATH % id)).override_failure_message("no effect file for %s" % id).is_instanceof(EffekseerEffect)


func test_every_element_and_projectile_style_has_a_painted_impact() -> void:
	for element: String in ["fire", "frost", "ice", "poison", "lightning"]:
		assert_bool(PaintedVfx.ELEMENT_EFFECTS.has(element)).override_failure_message(element).is_true()
	for style: StringName in AttackStyle.PARAMS:
		if style == AttackStyle.MAGIC or (AttackStyle.params(style)["impact"] as float) <= 0.0:
			continue  # by element / no impact
		assert_bool(AttackBurstVfx.PAINTED_IMPACTS.has(style)).override_failure_message(str(style)).is_true()


## Reduce Motion rather than "headless": CI runs these tests with a display.
func test_play_returns_null_with_reduce_motion_so_callers_draw_their_own_look() -> void:
	var host: Node2D = auto_free(Node2D.new())
	add_child(host)
	ReduceMotion.set_enabled(true)
	assert_object(PaintedVfx.play(host, &"Spark", Vector2.ZERO, 20.0)).is_null()
	assert_object(PaintedVfx.play_element(host, "fire", Vector2.ZERO, 20.0, Color.RED)).is_null()
	assert_int(host.get_child_count()).is_equal(0)
	ReduceMotion.set_enabled(false)


func test_area_bursts_are_painted_smaller_than_their_reach_and_capped() -> void:
	assert_float(PaintedVfx.area_radius(64.0)).is_equal_approx(48.0, 0.001)
	assert_float(PaintedVfx.area_radius(256.0)).is_equal(PaintedVfx.AREA_MAX_PX)

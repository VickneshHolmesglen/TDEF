## 3D monster walk gaits (2026-12-19, animation variety slice 3): on top of
## the rigged walk cycle each family moves its own way on the "Gait" pivot (Rig/Curl/Gait).
## A quarter of the model's own stride is the peak of a step.
extends GdUnitTestSuite

var _model: UnitModel3D


func after_test() -> void:
	if is_instance_valid(_model):
		_model.free()
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)


func _build(model_id: StringName) -> Node3D:
	_model = UnitModel3D.new()
	add_child(_model)
	_model.build(model_id)
	return _model.get_node(^"Rig/Curl/Gait") as Node3D


func _quarter_stride() -> Vector2:
	return Vector2(_model.get_stride_px() / 4.0, 0.0)


func test_gait_style_matches_body_shape() -> void:
	assert_int(UnitModel3D.gait_style_for(&"goblin_runner", false)).is_equal(UnitModel3D.GaitStyle.MARCH)
	assert_int(UnitModel3D.gait_style_for(&"armored_brute", false)).is_equal(UnitModel3D.GaitStyle.STOMP)
	assert_int(UnitModel3D.gait_style_for(&"bog_slime", false)).is_equal(UnitModel3D.GaitStyle.HOP)
	assert_int(UnitModel3D.gait_style_for(&"rift_hound", false)).is_equal(UnitModel3D.GaitStyle.SCURRY)
	assert_int(UnitModel3D.gait_style_for(&"hero_warden", false)).is_equal(UnitModel3D.GaitStyle.STRIDE)
	# Flyers always flutter, whatever their id.
	assert_int(UnitModel3D.gait_style_for(&"goblin_runner", true)).is_equal(UnitModel3D.GaitStyle.FLUTTER)


func test_every_gait_styled_model_exists() -> void:
	for model_id: StringName in UnitModel3D.GAIT_STYLE_BY_MODEL:
		assert_bool(UnitModel3D.has_model(model_id)).override_failure_message(
				"no model for gait style key %s" % model_id).is_true()


func test_march_bobs_while_walking_and_settles_when_standing() -> void:
	# Arrange
	var gait := _build(&"goblin_runner")
	# Act: a quarter stride is mid-step.
	_model.advance(Vector3.ZERO, _quarter_stride(), 0.2, 1.0)
	# Assert
	assert_float(gait.position.y).is_equal_approx(UnitModel3D.MARCH_BOB_M, 0.001)
	assert_float(gait.rotation.x).is_greater(0.0)
	# Standing still blends back to the rest pose.
	_model.advance(Vector3.ZERO, Vector2.ZERO, 0.2, 1.0)
	assert_float(gait.position.length()).is_less(0.001)
	assert_float(gait.rotation.length()).is_less(0.001)


func test_stomp_dips_on_the_footfall() -> void:
	var gait := _build(&"armored_brute")
	# Two quarter strides land on a footfall (phase 0.5).
	_model.advance(Vector3.ZERO, _quarter_stride(), 0.2, 1.0)
	_model.advance(Vector3.ZERO, _quarter_stride(), 0.2, 1.0)
	assert_float(gait.position.y).is_equal_approx(-UnitModel3D.STOMP_DIP_M, 0.001)


func test_hop_stretches_in_the_air_and_squashes_on_landing() -> void:
	var gait := _build(&"bog_slime")
	_model.advance(Vector3.ZERO, _quarter_stride() * 2.0, 0.2, 1.0)  # mid-hop
	assert_float(gait.position.y).is_equal_approx(UnitModel3D.HOP_HEIGHT_M, 0.001)
	assert_float(gait.scale.y).is_greater(1.1)
	_model.advance(Vector3.ZERO, _quarter_stride() * 2.0, 0.2, 1.0)  # landing
	assert_float(gait.scale.y).is_less(0.9)
	assert_float(gait.scale.x).is_greater(1.0)


func test_flyer_flutters_while_hovering() -> void:
	var gait := _build(&"ashwing_moth")
	_model.set_flying(true)
	_model.advance(Vector3.ZERO, Vector2.ZERO, 0.15, 1.0)
	assert_float(absf(gait.position.y)).is_greater(0.01)


func test_hero_rises_a_little_on_each_step() -> void:
	var gait := _build(&"hero_warden")
	_model.advance(Vector3.ZERO, _quarter_stride(), 0.2, 1.0)
	assert_float(gait.position.y).is_equal_approx(UnitModel3D.STRIDE_BOB_M, 0.001)


func test_reduce_motion_skips_the_gait() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	var gait := _build(&"goblin_runner")
	_model.advance(Vector3.ZERO, _quarter_stride(), 0.2, 1.0)
	assert_float(gait.position.length()).is_less(0.0001)


func test_monster_instance_passes_flying_to_its_body() -> void:
	var scenery := Hd2dScenery.new()
	add_child(scenery)
	var instance := MonsterManager.MONSTER_INSTANCE_SCENE.instantiate() as MonsterInstance
	add_child(instance)
	instance.set_scenery(scenery)
	instance.configure(&"ashwing_moth")
	instance.set_flying(true)
	assert_int(instance.get_model_3d().get_gait_style()).is_equal(UnitModel3D.GaitStyle.FLUTTER)
	instance.free()
	scenery.free()


## Many model files also carry the walks of other models built in the same Blender
## session; the hero used to crawl along on the skitterling's (2026-12-27).
func test_every_model_plays_its_own_walk() -> void:
	var checked: int = 0
	for file: String in ResourceLoader.list_directory(UnitModel3D.MODEL_DIR):
		if not file.ends_with(".glb"):
			continue
		var id := StringName(file.get_basename())
		var model: UnitModel3D = auto_free(UnitModel3D.new())
		add_child(model)
		model.build(id)
		if model.get_walk_name() == &"":
			continue
		checked += 1
		assert_str(String(model.get_walk_name())).is_equal("%s_walk" % id)
	assert_int(checked).is_greater(30)


# --- Smoothed walk and weight (WalkCycle, 2026-12-31) ---------------------------

func _bone(name: String) -> Quaternion:
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	return skeleton.get_bone_pose_rotation(skeleton.find_bone(name))


func test_walk_moves_evenly_without_jerks() -> void:
	_build(&"goblin_runner")
	for _i: int in 3:
		_model.advance(Vector3.ZERO, _quarter_stride(), 0.2, 1.0)
	var turns: Array[float] = []
	var last: Quaternion = _bone("thigh.L")
	for _i: int in 40:
		_model.advance(Vector3.ZERO, _quarter_stride() * 0.1, 0.016, 1.0)
		turns.append(last.angle_to(_bone("thigh.L")))
		last = _bone("thigh.L")
	# The leg swings like a pendulum: its speed changes gently from frame to frame.
	for i: int in range(1, turns.size()):
		assert_float(absf(turns[i] - turns[i - 1])).is_less(turns.max() * 0.35)


func test_stopping_eases_into_the_standing_pose() -> void:
	_build(&"goblin_runner")
	_model.advance(Vector3.ZERO, Vector2.ZERO, 0.2, 1.0)
	var standing: Quaternion = _bone("thigh.L")
	_model.advance(Vector3.ZERO, _quarter_stride(), 0.2, 1.0)
	var stride: float = standing.angle_to(_bone("thigh.L"))
	_model.advance(Vector3.ZERO, Vector2.ZERO, 0.05, 1.0)
	assert_float(standing.angle_to(_bone("thigh.L"))).is_between(stride * 0.2, stride * 0.95)
	_model.advance(Vector3.ZERO, Vector2.ZERO, 0.2, 1.0)
	assert_float(standing.angle_to(_bone("thigh.L"))).is_less(0.01)


func test_bigger_bodies_take_longer_strides() -> void:
	_build(&"goblin_runner")
	var small: float = _model.get_stride_px()
	_model.free()
	_build(&"gloamhart_boss")
	assert_float(_model.get_stride_px()).is_greater(small)


func test_body_banks_into_a_turn_then_settles() -> void:
	var sway := _build(&"rift_hound").get_node(^"Sway") as Node3D
	for _i: int in 60:
		_model.advance(Vector3.ZERO, Vector2(2.0, 0.0), 0.016, 1.0)
	assert_float(sway.rotation.length()).is_less(0.01)
	for _i: int in 6:
		_model.advance(Vector3.ZERO, Vector2(0.0, -2.0), 0.016, 1.0)  # up the map: a left turn
	assert_float(sway.rotation.x).is_less(-0.03)
	for _i: int in 90:
		_model.advance(Vector3.ZERO, Vector2(0.0, -2.0), 0.016, 1.0)
	assert_float(sway.rotation.length()).is_less(0.01)


func test_flyer_beats_its_wings_while_hovering() -> void:
	_build(&"ashwing_moth")
	_model.set_flying(true)
	_model.advance(Vector3.ZERO, Vector2.ZERO, 0.2, 1.0)
	var before: Quaternion = _bone("wing_f.L")
	_model.advance(Vector3.ZERO, Vector2.ZERO, 0.1, 1.0)
	assert_float(before.angle_to(_bone("wing_f.L"))).is_greater(0.1)


func test_reduce_motion_keeps_the_body_upright() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	var sway := _build(&"rift_hound").get_node(^"Sway") as Node3D
	_model.advance(Vector3.ZERO, Vector2(2.0, 0.0), 0.016, 1.0)
	_model.advance(Vector3.ZERO, Vector2(0.0, -2.0), 0.016, 1.0)
	assert_float(sway.rotation.length()).is_equal(0.0)

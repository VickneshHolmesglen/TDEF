## 3D monster idle shuffle (2026-12-19, animation variety slice 4): a body
## held or blocked in place shuffles on the "Gait" pivot after a short delay,
## in its family's way, and stops as soon as it walks again.
extends GdUnitTestSuite

const STEP := 0.1

var _models: Array[UnitModel3D] = []


func after_test() -> void:
	for model: UnitModel3D in _models:
		if is_instance_valid(model):
			model.free()
	_models.clear()
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)


func _build(model_id: StringName) -> UnitModel3D:
	var model := UnitModel3D.new()
	add_child(model)
	model.build(model_id)
	_models.append(model)
	return model


func _gait(model: UnitModel3D) -> Node3D:
	return model.get_node(^"Rig/Curl/Gait") as Node3D


func _stand(model: UnitModel3D, seconds: float) -> void:
	var t: float = 0.0
	while t < seconds - 0.0001:
		model.advance(Vector3.ZERO, Vector2.ZERO, STEP, 1.0)
		t += STEP


## How far the pivot is from its rest pose (rotation plus stretch).
func _offset(model: UnitModel3D) -> float:
	var gait := _gait(model)
	return gait.rotation.length() + absf(gait.scale.y - 1.0)


func test_idle_brief_stop_stays_still() -> void:
	# Arrange
	var model := _build(&"goblin_runner")
	# Act: shorter than the idle delay.
	_stand(model, UnitModel3D.IDLE_DELAY_SECONDS - STEP)
	# Assert
	assert_float(model.get_idle_amount()).is_equal(0.0)
	assert_float(_offset(model)).is_less(0.0001)


func test_idle_held_body_shuffles_in_each_family_style() -> void:
	for model_id: StringName in [&"goblin_runner", &"armored_brute", &"bog_slime", &"rift_hound"]:
		# Arrange
		var model := _build(model_id)
		# Act: past the delay plus the full fade-in.
		_stand(model, UnitModel3D.IDLE_DELAY_SECONDS + 1.0 / UnitModel3D.IDLE_BLEND_SPEED + 0.3)
		# Assert
		assert_float(model.get_idle_amount()).override_failure_message(
				"%s never idles" % model_id).is_equal(1.0)
		assert_float(_offset(model)).override_failure_message(
				"%s idles without moving" % model_id).is_greater(0.001)


func test_idle_slime_only_wobbles_never_tilts() -> void:
	var model := _build(&"bog_slime")
	_stand(model, 2.0)
	assert_float(_gait(model).rotation.length()).is_less(0.0001)


func test_idle_fades_out_when_walking_again() -> void:
	# Arrange
	var model := _build(&"goblin_runner")
	_stand(model, 2.0)
	# Act: walk for longer than the fade-out.
	for i: int in 5:
		model.advance(Vector3.ZERO, Vector2(4.0, 0.0), STEP, 1.0)
	# Assert
	assert_float(model.get_idle_amount()).is_equal(0.0)


func test_idle_skipped_for_flyers_hero_and_reduce_motion() -> void:
	var moth := _build(&"goblin_runner")
	moth.set_flying(true)
	var hero := _build(&"hero_warden")
	_stand(moth, 2.0)
	_stand(hero, 2.0)
	assert_float(moth.get_idle_amount()).is_equal(0.0)
	assert_float(hero.get_idle_amount()).is_equal(0.0)
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	var calm := _build(&"goblin_runner")
	_stand(calm, 2.0)
	assert_float(calm.get_idle_amount()).is_equal(0.0)
	assert_float(_offset(calm)).is_less(0.0001)


func test_idle_bodies_shuffle_out_of_step() -> void:
	var first := _build(&"goblin_runner")
	var second := _build(&"goblin_runner")
	_stand(first, 2.0)
	_stand(second, 2.0)
	assert_vector(_gait(first).rotation).is_not_equal(_gait(second).rotation)
